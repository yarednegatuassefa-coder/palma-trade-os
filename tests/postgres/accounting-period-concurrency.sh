#!/usr/bin/env bash
set -euo pipefail

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# Two simultaneous period inserts must serialize on the company row. The second
# insert must observe the first committed window and fail the overlap check.
psql -v ON_ERROR_STOP=1 >"$workdir/period-a.log" 2>&1 <<'SQL' &
BEGIN;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
INSERT INTO public.accounting_periods(company_id,period_name,starts_on,ends_on)
VALUES ('22222222-2222-4222-8222-222222222222','CI period 2027','2027-01-01','2027-12-31');
SELECT pg_sleep(2);
COMMIT;
SQL
period_a=$!
sleep 0.25
set +e
psql -v ON_ERROR_STOP=1 >"$workdir/period-b.log" 2>&1 <<'SQL'
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.accounting_periods(company_id,period_name,starts_on,ends_on)
VALUES ('22222222-2222-4222-8222-222222222222','CI overlapping 2027','2027-06-01','2027-07-31');
SQL
period_b_status=$?
wait "$period_a"
period_a_status=$?
set -e
if [[ "$period_a_status" -ne 0 || "$period_b_status" -eq 0 ]] || ! grep -qi "cannot overlap" "$workdir/period-b.log"; then
  cat "$workdir/period-a.log" "$workdir/period-b.log"
  echo "Concurrent accounting-period overlap protection failed."
  exit 1
fi

# A journal draft must hold its covering period until commit. A concurrent close
# waits, then sees the committed draft and is rejected rather than closing around it.
psql -v ON_ERROR_STOP=1 >"$workdir/journal-a.log" 2>&1 <<'SQL' &
BEGIN;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
SELECT public.create_journal_draft(
  '22222222-2222-4222-8222-222222222222','CI-PERIOD-LOCK-JE','2027-06-01',
  'Period close concurrency test','manual','ci-period-lock',
  jsonb_build_array(
    jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='4000'),'debit',25.00,'credit',0),
    jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='5000'),'debit',0,'credit',25.00)
  )
);
SELECT pg_sleep(2);
COMMIT;
SQL
journal_a=$!
sleep 0.25
set +e
psql -v ON_ERROR_STOP=1 >"$workdir/close-b.log" 2>&1 <<'SQL'
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
UPDATE public.accounting_periods SET status='closed'
WHERE company_id='22222222-2222-4222-8222-222222222222' AND period_name='CI period 2027';
SQL
close_b_status=$?
wait "$journal_a"
journal_a_status=$?
set -e
if [[ "$journal_a_status" -ne 0 || "$close_b_status" -eq 0 ]] || ! grep -qi "draft or approved journals remain" "$workdir/close-b.log"; then
  cat "$workdir/journal-a.log" "$workdir/close-b.log"
  echo "Concurrent journal creation and accounting-period close protection failed."
  exit 1
fi

echo "Accounting-period concurrency invariants passed: no overlapping windows and no close racing a new draft journal."
