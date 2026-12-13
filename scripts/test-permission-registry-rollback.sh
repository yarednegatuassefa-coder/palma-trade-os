#!/usr/bin/env bash
set -euo pipefail
out="$(mktemp)"
err="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_fail_registry_application ON public.palma_permission_change_applications; DROP FUNCTION IF EXISTS public.palma_test_fail_registry_application();" >/dev/null
  rm -f "$out" "$err"
}
trap cleanup EXIT
psql -v ON_ERROR_STOP=1 -f tests/postgres/permission-registry-rollback-fixture.sql
call_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('77777777-7777-4777-8777-777777777777','20000000-0000-4000-8000-000000000002');"
set +e
psql -X -v ON_ERROR_STOP=1 -At -c "$call_sql" >"$out" 2>"$err"
status=$?
set -e
if [[ "$status" -eq 0 ]] || ! grep -q "PALMA_TEST_FORCED_APPLICATION_FAILURE" "$err"; then
  echo "Expected injected failure at application-record insertion; status=$status" >&2
  cat "$err" >&2
  exit 1
fi
psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE applications integer; grants integer; version integer;
BEGIN
  SELECT count(*) INTO applications FROM public.palma_permission_change_applications
  WHERE proposal_id = '77777777-7777-4777-8777-777777777777';
  SELECT count(*) INTO grants FROM public.palma_permission_grants
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND subject_type = 'role' AND subject_role = 'finance'
    AND permission_id = 'procurement.request.create';
  SELECT policy_version INTO version FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF applications <> 0 OR grants <> 0 OR version <> 6 THEN
    RAISE EXCEPTION 'Rollback atomicity failed: applications %, grants %, policy version %',
      applications, grants, version;
  END IF;
END $$;
SQL
echo "Rollback atomicity passed: injected failure rolled back grant insertion, policy-version increment and application record."
