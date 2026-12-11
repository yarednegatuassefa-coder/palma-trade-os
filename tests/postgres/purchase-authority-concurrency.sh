#!/usr/bin/env bash
set -euo pipefail

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# Create two additional Founder B identities in the disposable company fixture.
psql -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO auth.users(id) VALUES
 ('66666666-6666-4666-8666-666666666666'),
 ('77777777-7777-4777-8777-777777777777');
INSERT INTO public.company_memberships(company_id,user_id,active,role) VALUES
 ('22222222-2222-4222-8222-222222222222','66666666-6666-4666-8666-666666666666',true,'founder_b'),
 ('22222222-2222-4222-8222-222222222222','77777777-7777-4777-8777-777777777777',true,'founder_b');
SQL

# Prepare a related-transaction race: two ETB 1,200 orders in one Founder A-defined group.
# Only one may pass the ETB 2,000 group ceiling, even when requests differ.
psql -v ON_ERROR_STOP=1 <<'SQL'
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget)
VALUES ('22222222-2222-4222-8222-222222222222','concurrent-initiative','Concurrent initiative','Two concurrent purchase orders for one related need.',5000);
INSERT INTO public.purchase_commitment_groups(company_id,authority_envelope_id,group_key,purpose,approved_budget)
SELECT e.company_id,e.id,'concurrent-related','Two concurrent orders for the same related purchase requirement.',2000
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='concurrent-initiative';
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id,commitment_group_id)
SELECT '22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',
       'Concurrent initiative request '||n,1200,'ETB','draft',e.id,g.id
FROM public.purchase_authority_envelopes e
JOIN public.purchase_commitment_groups g ON g.company_id=e.company_id AND g.authority_envelope_id=e.id AND g.group_key='concurrent-related'
CROSS JOIN generate_series(1,2) n
WHERE e.initiative_key='concurrent-initiative';
UPDATE public.purchase_requests SET status='approved' WHERE purpose LIKE 'Concurrent initiative request %';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-INIT-RACE-'||row_number() OVER(ORDER BY r.id),1200,1200,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose LIKE 'Concurrent initiative request %';
SQL

set +e
psql -v ON_ERROR_STOP=1 -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','66666666-6666-4666-8666-666666666666',false); UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-RACE-1';" >"$workdir/init-a.log" 2>&1 &
init_a=$!
psql -v ON_ERROR_STOP=1 -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','66666666-6666-4666-8666-666666666666',false); UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-RACE-2';" >"$workdir/init-b.log" 2>&1 &
init_b=$!
wait "$init_a"; init_a_status=$?
wait "$init_b"; init_b_status=$?
set -e

if [[ "$init_a_status" -eq "$init_b_status" ]]; then
  cat "$workdir/init-a.log" "$workdir/init-b.log"
  echo "Expected exactly one concurrent initiative approval to succeed."
  exit 1
fi
initiative_approved="$(psql -At -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM public.purchase_orders WHERE order_number IN ('CI-INIT-RACE-1','CI-INIT-RACE-2') AND status='approved';")"
initiative_draft="$(psql -At -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM public.purchase_orders WHERE order_number IN ('CI-INIT-RACE-1','CI-INIT-RACE-2') AND status='draft';")"
if [[ "$initiative_approved" != "1" || "$initiative_draft" != "1" ]]; then
  cat "$workdir/init-a.log" "$workdir/init-b.log"
  echo "Concurrent initiative approval did not preserve the single-approval invariant."
  exit 1
fi

# Prepare an independent monthly-cap race. Six approved ETB 1,500 orders consume
# ETB 9,000. Two further ETB 600 orders on different initiatives race for the
# remaining ETB 1,000; exactly one may be approved.
psql -v ON_ERROR_STOP=1 <<'SQL'
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget)
SELECT '22222222-2222-4222-8222-222222222222','monthly-race-'||n,'Monthly race initiative '||n,
       'Independent approved initiative for monthly cap concurrency test.',2000
FROM generate_series(1,8) n;
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111',
       'Monthly race request '||substring(e.initiative_key from '[0-9]+'),
       CASE WHEN substring(e.initiative_key from '[0-9]+')::int<=6 THEN 1500 ELSE 600 END,
       'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key LIKE 'monthly-race-%';
INSERT INTO public.purchase_commitment_groups(company_id,authority_envelope_id,group_key,purpose,approved_budget)
SELECT e.company_id,e.id,'monthly-race-'||substring(e.initiative_key from '[0-9]+'),
       'Independent monthly cap race purchase group '||substring(e.initiative_key from '[0-9]+'),2000
FROM public.purchase_authority_envelopes e WHERE e.initiative_key LIKE 'monthly-race-%';
UPDATE public.purchase_requests r SET commitment_group_id=g.id
FROM public.purchase_commitment_groups g
WHERE r.company_id=g.company_id AND g.group_key='monthly-race-'||substring(r.purpose from '[0-9]+')
  AND r.purpose LIKE 'Monthly race request %';
UPDATE public.purchase_requests SET status='approved' WHERE purpose LIKE 'Monthly race request %';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,
       'CI-MONTH-RACE-'||substring(r.purpose from '[0-9]+'),
       r.estimated_total,r.estimated_total,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose LIKE 'Monthly race request %';
SQL

for n in 1 2 3 4 5 6; do
  psql -v ON_ERROR_STOP=1 -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false); UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-RACE-$n';" >/dev/null
done

set +e
psql -v ON_ERROR_STOP=1 -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false); UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-RACE-7';" >"$workdir/month-a.log" 2>&1 &
month_a=$!
psql -v ON_ERROR_STOP=1 -c "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','77777777-7777-4777-8777-777777777777',false); UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-RACE-8';" >"$workdir/month-b.log" 2>&1 &
month_b=$!
wait "$month_a"; month_a_status=$?
wait "$month_b"; month_b_status=$?
set -e

if [[ "$month_a_status" -eq "$month_b_status" ]]; then
  cat "$workdir/month-a.log" "$workdir/month-b.log"
  echo "Expected exactly one concurrent monthly-cap approval to succeed."
  exit 1
fi
monthly_approved="$(psql -At -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM public.purchase_orders WHERE order_number LIKE 'CI-MONTH-RACE-%' AND status='approved';")"
monthly_draft="$(psql -At -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM public.purchase_orders WHERE order_number IN ('CI-MONTH-RACE-7','CI-MONTH-RACE-8') AND status='draft';")"
if [[ "$monthly_approved" != "7" || "$monthly_draft" != "1" ]]; then
  cat "$workdir/month-a.log" "$workdir/month-b.log"
  echo "Concurrent monthly cap approval did not preserve the ETB 10,000 limit."
  exit 1
fi

echo "Concurrency invariants passed: related-group ETB 2,000 and monthly ETB 10,000."
