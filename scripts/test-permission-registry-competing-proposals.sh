#!/usr/bin/env bash
set -euo pipefail

out_a="$(mktemp)"
out_b="$(mktemp)"
err_a="$(mktemp)"
err_b="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_delay_policy_increment ON public.palma_company_policy_versions; DROP FUNCTION IF EXISTS public.palma_test_delay_policy_increment();" >/dev/null
  rm -f "$out_a" "$out_b" "$err_a" "$err_b"
}
trap cleanup EXIT

psql -v ON_ERROR_STOP=1 -f tests/postgres/permission-registry-competing-proposals-fixture.sql

call_a="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','20000000-0000-4000-8000-000000000002');"
call_b="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('ffffffff-ffff-4fff-8fff-ffffffffffff','20000000-0000-4000-8000-000000000002');"

psql -X -v ON_ERROR_STOP=1 -At -c "$call_a" >"$out_a" 2>"$err_a" &
pid_a=$!
psql -X -v ON_ERROR_STOP=1 -At -c "$call_b" >"$out_b" 2>"$err_b" &
pid_b=$!

set +e
wait "$pid_a"; status_a=$?
wait "$pid_b"; status_b=$?
set -e

if ! { [[ "$status_a" -eq 0 && "$status_b" -ne 0 ]] || [[ "$status_b" -eq 0 && "$status_a" -ne 0 ]]; }; then
  echo "Expected exactly one competing proposal to apply; statuses A=$status_a B=$status_b" >&2
  cat "$err_a" "$err_b" >&2
  exit 1
fi

loser_err="$err_a"
[[ "$status_a" -ne 0 ]] || loser_err="$err_b"
if ! grep -qi "Permission proposal is stale" "$loser_err"; then
  echo "Losing proposal failed for a reason other than stale policy version:" >&2
  cat "$loser_err" >&2
  exit 1
fi

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE applications integer; version integer;
BEGIN
  SELECT count(*) INTO applications FROM public.palma_permission_change_applications
  WHERE proposal_id IN (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    'ffffffff-ffff-4fff-8fff-ffffffffffff'
  );
  SELECT policy_version INTO version FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF applications <> 1 OR version <> 6 THEN
    RAISE EXCEPTION 'Competing proposal invariant failed: applications %, policy version %', applications, version;
  END IF;
END $$;
SQL

echo "Competing proposal race passed: one proposal applied; the other rejected as stale; one version increment."
