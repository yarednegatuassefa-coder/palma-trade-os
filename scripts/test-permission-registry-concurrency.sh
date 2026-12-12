#!/usr/bin/env bash
set -euo pipefail

# Two independent PostgreSQL sessions race to apply the same approved proposal.
# The test-only trigger widens the critical section so the second session must wait.
out_a="$(mktemp)"
out_b="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_delay_policy_update ON public.palma_company_policy_versions; DROP FUNCTION IF EXISTS public.palma_test_delay_policy_update();" >/dev/null
  rm -f "$out_a" "$out_b"
}
trap cleanup EXIT

psql -v ON_ERROR_STOP=1 -f tests/postgres/permission-registry-concurrency-fixture.sql

call_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('cccccccc-cccc-4ccc-8ccc-cccccccccccc','20000000-0000-4000-8000-000000000002');"

psql -X -v ON_ERROR_STOP=1 -At -c "$call_sql" >"$out_a" &
pid_a=$!
psql -X -v ON_ERROR_STOP=1 -At -c "$call_sql" >"$out_b" &
pid_b=$!

wait "$pid_a"
wait "$pid_b"

result_a="$(tail -n 1 "$out_a" | tr -d '[:space:]')"
result_b="$(tail -n 1 "$out_b" | tr -d '[:space:]')"
if [[ "$result_a" != "5" || "$result_b" != "5" ]]; then
  echo "Concurrent apply returned unexpected versions: A=$result_a B=$result_b" >&2
  exit 1
fi

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE applications integer; grants integer; policy_version integer;
BEGIN
  SELECT count(*) INTO applications FROM public.palma_permission_change_applications
  WHERE proposal_id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  SELECT count(*) INTO grants FROM public.palma_permission_grants
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND permission_id = 'finance.journal.approve';
  SELECT v.policy_version INTO policy_version FROM public.palma_company_policy_versions v
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF applications <> 1 OR grants <> 1 OR policy_version <> 5 THEN
    RAISE EXCEPTION 'Concurrent apply invariant failed: applications %, grants %, policy version %',
      applications, grants, policy_version;
  END IF;
END $$;
SQL

echo "Concurrent apply race passed: both sessions returned policy version 5; one application, one grant, one version increment."
