#!/usr/bin/env bash
set -euo pipefail
out_command="$(mktemp)"
err_command="$(mktemp)"
out_revoke="$(mktemp)"
err_revoke="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_delay_purchase_request_insert ON public.purchase_requests; DROP FUNCTION IF EXISTS public.palma_test_delay_purchase_request_insert();" >/dev/null
  rm -f "$out_command" "$err_command" "$out_revoke" "$err_revoke"
}
trap cleanup EXIT

psql -v ON_ERROR_STOP=1 -f tests/postgres/procurement-request-revocation-race-fixture.sql

command_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false); SELECT public.palma_create_purchase_request_authenticated('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','10000000-0000-4000-8000-000000000001','Policy lock race request: procurement supplies',75.00,'ETB','cccccccc-8888-4888-8888-888888888888');"
revoke_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_apply_permission_change_authenticated('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','20000000-0000-4000-8000-000000000002');"

psql -X -v ON_ERROR_STOP=1 -At -c "$command_sql" >"$out_command" 2>"$err_command" &
command_pid=$!

# Wait until the request insert trigger is sleeping. At this point the command
# has already locked the company policy row and checked the active grant.
seen=0
for _ in $(seq 1 80); do
  active="$(psql -X -At -c "SELECT count(*) FROM pg_stat_activity WHERE pid <> pg_backend_pid() AND state='active' AND wait_event='PgSleep' AND query LIKE '%palma_create_purchase_request_authenticated%'")"
  if [[ "$active" -gt 0 ]]; then seen=1; break; fi
  sleep 0.1
done
if [[ "$seen" -ne 1 ]]; then
  echo "Command did not reach the controlled insert barrier." >&2
  cat "$err_command" >&2
  exit 1
fi

psql -X -v ON_ERROR_STOP=1 -At -c "$revoke_sql" >"$out_revoke" 2>"$err_revoke" &
revoke_pid=$!

wait "$command_pid"
wait "$revoke_pid"

request_id="$(tail -n 1 "$out_command" | tr -d '[:space:]')"
new_version="$(tail -n 1 "$out_revoke" | tr -d '[:space:]')"
if [[ -z "$request_id" || "$new_version" != "7" ]]; then
  echo "Unexpected command/revocation result: request=$request_id version=$new_version" >&2
  cat "$err_command" "$err_revoke" >&2
  exit 1
fi

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  request_count integer;
  receipt_count integer;
  revocation_count integer;
  version integer;
BEGIN
  SELECT count(*) INTO request_count FROM public.purchase_requests
  WHERE id = (SELECT resource_id FROM public.palma_domain_command_receipts
    WHERE idempotency_key = 'cccccccc-8888-4888-8888-888888888888');
  SELECT count(*) INTO receipt_count FROM public.palma_domain_command_receipts
  WHERE idempotency_key = 'cccccccc-8888-4888-8888-888888888888'
    AND policy_version = 6;
  SELECT count(*) INTO revocation_count FROM public.palma_permission_revocations
  WHERE proposal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  SELECT policy_version INTO version FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF request_count <> 1 OR receipt_count <> 1 OR revocation_count <> 1 OR version <> 7 THEN
    RAISE EXCEPTION 'Command/revocation serialization failed: requests %, receipts %, revocations %, version %',
      request_count, receipt_count, revocation_count, version;
  END IF;
END $$;
SQL

# After revocation commits, a fresh request must observe the missing active grant.
post_revoke_sql="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false); DO \$\$ BEGIN PERFORM public.palma_create_purchase_request_authenticated('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','10000000-0000-4000-8000-000000000001','Request after permission revocation',20.00,'ETB','dddddddd-8888-4888-8888-888888888888'); RAISE EXCEPTION 'POST_REVOCATION_COMMAND_DID_NOT_FAIL'; EXCEPTION WHEN OTHERS THEN IF SQLERRM = 'POST_REVOCATION_COMMAND_DID_NOT_FAIL' THEN RAISE; END IF; IF SQLERRM <> 'No active explicit permission grant for purchase-request creation' THEN RAISE; END IF; END \$\$;"
psql -X -v ON_ERROR_STOP=1 -c "$post_revoke_sql"

echo "Procurement revocation race passed: in-flight request committed under policy version 6; revocation then advanced to 7; subsequent request was denied."
