#!/usr/bin/env bash
set -euo pipefail

out_a="$(mktemp)"
out_b="$(mktemp)"
err_a="$(mktemp)"
err_b="$(mktemp)"
cleanup() {
  psql -v ON_ERROR_STOP=1 -c "DROP TRIGGER IF EXISTS palma_test_delay_approval_insert ON public.palma_permission_change_approvals; DROP FUNCTION IF EXISTS public.palma_test_delay_approval_insert();" >/dev/null
  rm -f "$out_a" "$out_b" "$err_a" "$err_b"
}
trap cleanup EXIT

psql -v ON_ERROR_STOP=1 -f tests/postgres/permission-registry-approval-race-fixture.sql

call_a="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false); SELECT public.palma_record_permission_approval_authenticated('dddddddd-dddd-4ddd-8ddd-dddddddddddd','20000000-0000-4000-8000-000000000002','approved','Concurrent approver A'); SELECT 'APPROVED';"
call_b="SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000004',false); SELECT public.palma_record_permission_approval_authenticated('dddddddd-dddd-4ddd-8ddd-dddddddddddd','40000000-0000-4000-8000-000000000004','approved','Concurrent approver B'); SELECT 'APPROVED';"

psql -X -v ON_ERROR_STOP=1 -At -c "$call_a" >"$out_a" 2>"$err_a" &
pid_a=$!
psql -X -v ON_ERROR_STOP=1 -At -c "$call_b" >"$out_b" 2>"$err_b" &
pid_b=$!

set +e
wait "$pid_a"; status_a=$?
wait "$pid_b"; status_b=$?
set -e

if ! { [[ "$status_a" -eq 0 && "$status_b" -ne 0 ]] || [[ "$status_b" -eq 0 && "$status_a" -ne 0 ]]; }; then
  echo "Expected exactly one concurrent approval to succeed; statuses A=$status_a B=$status_b" >&2
  cat "$err_a" "$err_b" >&2
  exit 1
fi

failed_err="$err_a"
[[ "$status_a" -ne 0 ]] || failed_err="$err_b"
if ! grep -qi "duplicate key value violates unique constraint" "$failed_err"; then
  echo "Losing approval session failed for an unexpected reason:" >&2
  cat "$failed_err" >&2
  exit 1
fi

psql -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE approvals integer;
BEGIN
  SELECT count(*) INTO approvals FROM public.palma_permission_change_approvals
  WHERE proposal_id = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
  IF approvals <> 1 THEN
    RAISE EXCEPTION 'Concurrent approval invariant failed: expected one terminal decision, found %', approvals;
  END IF;
END $$;
SQL

echo "Concurrent approval race passed: exactly one approver recorded the terminal decision."
