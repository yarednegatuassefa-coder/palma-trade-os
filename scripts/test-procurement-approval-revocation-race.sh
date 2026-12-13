#!/usr/bin/env bash
set -euo pipefail
out_command="$(mktemp)"
err_command="$(mktemp)"
out_revoke="$(mktemp)"
err_revoke="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_delay_purchase_request_decision ON public.purchase_requests; DROP FUNCTION IF EXISTS public.palma_test_delay_purchase_request_decision();" >/dev/null
  rm -f "$out_command" "$err_command" "$out_revoke" "$err_revoke"
}
trap cleanup EXIT

request_id="$(psql -X -At -c "SELECT resource_id FROM public.palma_domain_command_receipts WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' AND command_id='procurement.request.create' AND idempotency_key='cccccccc-8888-4888-8888-888888888888'")"
if [[ -z "$request_id" ]]; then
  echo "The preceding procurement create/revocation race did not leave its request receipt." >&2
  exit 1
fi

# The request was created before create-permission revocation; its original
# requester can still submit it under the separate update permission.
psql -X -v ON_ERROR_STOP=1 -At -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false); SELECT public.palma_submit_purchase_request_authenticated('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','10000000-0000-4000-8000-000000000001','$request_id','abababab-8888-4888-8888-888888888881');" >/dev/null

psql -v ON_ERROR_STOP=1 -f tests/postgres/procurement-approval-revocation-race-fixture.sql

command_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',false); SELECT public.palma_decide_purchase_request_authenticated('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','30000000-0000-4000-8000-000000000003','$request_id','approved','Approved while approval permission revocation is waiting.','abababab-8888-4888-8888-888888888882');"
revoke_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('abababab-abab-4bab-8bab-abababababab','20000000-0000-4000-8000-000000000002');"

psql -X -v ON_ERROR_STOP=1 -At -c "$command_sql" >"$out_command" 2>"$err_command" &
command_pid=$!

seen=0
for _ in $(seq 1 80); do
  active="$(psql -X -At -c "SELECT count(*) FROM pg_stat_activity WHERE pid <> pg_backend_pid() AND state='active' AND wait_event='PgSleep' AND query LIKE '%palma_decide_purchase_request_authenticated%'")"
  if [[ "$active" -gt 0 ]]; then seen=1; break; fi
  sleep 0.1
done
if [[ "$seen" -ne 1 ]]; then
  echo "Approval command did not reach the controlled update barrier." >&2
  cat "$err_command" >&2
  exit 1
fi

psql -X -v ON_ERROR_STOP=1 -At -c "$revoke_sql" >"$out_revoke" 2>"$err_revoke" &
revoke_pid=$!

wait "$command_pid"
wait "$revoke_pid"

result_id="$(tail -n 1 "$out_command" | tr -d '[:space:]')"
new_version="$(tail -n 1 "$out_revoke" | tr -d '[:space:]')"
if [[ "$result_id" != "$request_id" || "$new_version" != "8" ]]; then
  echo "Unexpected approval/revocation result: request=$result_id version=$new_version" >&2
  cat "$err_command" "$err_revoke" >&2
  exit 1
fi

psql -v ON_ERROR_STOP=1 <<SQL
DO \$\$
DECLARE
  status_value text;
  approved_actor uuid;
  receipt_count integer;
  revocation_count integer;
  version_value integer;
BEGIN
  SELECT status, approved_by INTO status_value, approved_actor
  FROM public.purchase_requests WHERE id = '$request_id';
  SELECT count(*) INTO receipt_count FROM public.palma_domain_command_receipts
  WHERE command_id = 'procurement.request.approve'
    AND idempotency_key = 'abababab-8888-4888-8888-888888888882'
    AND policy_version = 7;
  SELECT count(*) INTO revocation_count FROM public.palma_permission_revocations
  WHERE proposal_id = 'abababab-abab-4bab-8bab-abababababab';
  SELECT policy_version INTO version_value FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF status_value <> 'approved'
     OR approved_actor <> '30000000-0000-4000-8000-000000000003'
     OR receipt_count <> 1 OR revocation_count <> 1 OR version_value <> 8 THEN
    RAISE EXCEPTION 'Approval/revocation serialization failed: status %, actor %, receipts %, revocations %, version %',
      status_value, approved_actor, receipt_count, revocation_count, version_value;
  END IF;
END \$\$;
SQL

post_revoke_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',false); DO \\\$\\\$ BEGIN PERFORM public.palma_decide_purchase_request_authenticated('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','30000000-0000-4000-8000-000000000003','$request_id','approved','Must be denied after permission revocation.','abababab-8888-4888-8888-888888888883'); RAISE EXCEPTION 'POST_REVOCATION_APPROVAL_DID_NOT_FAIL'; EXCEPTION WHEN OTHERS THEN IF SQLERRM = 'POST_REVOCATION_APPROVAL_DID_NOT_FAIL' THEN RAISE; END IF; IF SQLERRM <> 'No active explicit permission grant for purchase-request approval' THEN RAISE; END IF; END \\\$\\\$;"
psql -X -v ON_ERROR_STOP=1 -c "$post_revoke_sql"

echo "Approval/revocation race passed: the in-flight decision committed under policy version 7, revocation advanced to 8, and a subsequent decision was denied."
