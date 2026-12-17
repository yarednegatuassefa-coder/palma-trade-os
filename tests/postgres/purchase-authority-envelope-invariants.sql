\set ON_ERROR_STOP on
-- Test-only fixture helper: every valid Palma purchase-order header gets a
-- persisted line so the production approval guard is exercised on final schema.
CREATE OR REPLACE FUNCTION public.ci_add_purchase_order_line()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $ci$
BEGIN
  IF NEW.company_id='22222222-2222-4222-8222-222222222222' AND NEW.subtotal>0 THEN
    INSERT INTO public.purchase_order_lines(company_id,purchase_order_id,line_number,product_id,ordered_quantity,unit_price)
    VALUES(NEW.company_id,NEW.id,1,'44444444-4444-4444-8444-444444444444',1,NEW.subtotal);
  END IF;
  RETURN NEW;
END;
$ci$;
DROP TRIGGER IF EXISTS ci_purchase_order_line_helper ON public.purchase_orders;
CREATE TRIGGER ci_purchase_order_line_helper
AFTER INSERT ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.ci_add_purchase_order_line();

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

-- Only Founder A can create an initiative envelope; its key is unique within Palma.
INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget,created_by)
VALUES
 ('22222222-2222-4222-8222-222222222222','warehouse-stock','Warehouse stock replenishment','Initial replenishment of the main warehouse inventory.',10000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','founder-a-large','Founder A large purchase','A larger strategic purchase approved directly by Founder A.',5000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-1','Monthly initiative 1','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-2','Monthly initiative 2','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-3','Monthly initiative 3','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-4','Monthly initiative 4','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-5','Monthly initiative 5','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-6','Monthly initiative 6','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111');

DO $audit_envelopes$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.audit_events
  WHERE entity_type='purchase_authority_envelopes' AND action='insert';
  IF n<>8 THEN RAISE EXCEPTION 'Expected eight audit events for eight Founder A envelopes; got %',n; END IF;
END $audit_envelopes$;

-- Founder A defines related-transaction groups separately from broad initiatives.
INSERT INTO public.purchase_commitment_groups(company_id,authority_envelope_id,group_key,purpose,approved_budget)
SELECT e.company_id,e.id,g.group_key,g.purpose,g.approved_budget
FROM public.purchase_authority_envelopes e
JOIN (VALUES
 ('warehouse-related','Initial warehouse replenishment package',2000::numeric),
 ('warehouse-independent','Unrelated warehouse maintenance purchase',2000::numeric),
 ('monthly-1','Monthly cap test purchase group one',2000::numeric),
 ('monthly-2','Monthly cap test purchase group two',2000::numeric),
 ('monthly-3','Monthly cap test purchase group three',2000::numeric),
 ('monthly-4','Monthly cap test purchase group four',2000::numeric),
 ('monthly-5','Monthly cap test purchase group five',2000::numeric),
 ('monthly-6','Monthly cap test purchase group six',2000::numeric)
) AS g(group_key,purpose,approved_budget) ON
  (e.initiative_key='warehouse-stock' AND g.group_key LIKE 'warehouse-%')
  OR (e.initiative_key=g.group_key)
WHERE e.company_id='22222222-2222-4222-8222-222222222222';

DO $duplicate_key$
BEGIN
  BEGIN
    INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget,created_by)
    VALUES ('22222222-2222-4222-8222-222222222222','warehouse-stock','Duplicate','Duplicate initiative key must fail.',1000,'11111111-1111-4111-8111-111111111111');
    RAISE EXCEPTION 'TEST FAILURE: duplicate initiative key was accepted';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END $duplicate_key$;

-- Two-company RLS isolation: each Founder A sees only their own company's envelopes.
SELECT set_config('request.jwt.claim.sub', '44444444-4444-4444-8444-444444444444', false);
INSERT INTO public.purchase_authority_envelopes(id,company_id,initiative_key,initiative_name,scope_description,approved_budget)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','55555555-5555-4555-8555-555555555555',
        'other-company','Other company initiative','RLS isolation fixture for a separate legal company.',1000);
INSERT INTO public.suppliers(id,company_id,supplier_code,legal_name)
VALUES ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','55555555-5555-4555-8555-555555555555','CI-SUP-2','Other Company Supplier');
UPDATE public.suppliers SET status='active' WHERE id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
INSERT INTO public.purchase_commitment_groups(company_id,authority_envelope_id,group_key,purpose,approved_budget)
VALUES ('55555555-5555-4555-8555-555555555555','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        'other-company-group','Separate legal company related purchase group.',500);
DO $other_company_scope$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_authority_envelopes;
  IF n<>1 THEN RAISE EXCEPTION 'Other company Founder A should see exactly one own-company envelope; saw %',n; END IF;
END $other_company_scope$;

SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
DO $palma_scope$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_authority_envelopes;
  IF n<>8 THEN RAISE EXCEPTION 'Palma Founder A should see only eight Palma envelopes; saw %',n; END IF;
END $palma_scope$;
DO $cross_company_write$
BEGIN
  BEGIN
    INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget)
    VALUES ('55555555-5555-4555-8555-555555555555','cross-company-write','Cross company attempt',
            'A user cannot create an envelope for another legal company.',1000);
    RAISE EXCEPTION 'TEST FAILURE: Founder A created an envelope in another company';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder A created an envelope in another company' THEN RAISE; END IF;
  END;
END $cross_company_write$;

-- Seed Palma's supplier master before any purchase orders are created.
INSERT INTO public.suppliers(id,company_id,supplier_code,legal_name)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','22222222-2222-4222-8222-222222222222','CI-SUP-1','CI Supplier One');
UPDATE public.suppliers SET status='active' WHERE id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

-- Seed the second legal company across the core operational and finance tables.
SELECT set_config('request.jwt.claim.sub', '44444444-4444-4444-8444-444444444444', false);
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
VALUES ('55555555-5555-4555-8555-555555555555','44444444-4444-4444-8444-444444444444',
        'Other company request',250,'ETB','draft','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
UPDATE public.purchase_requests SET status='approved' WHERE purpose='Other company request';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,'cccccccc-cccc-4ccc-8ccc-cccccccccccc',r.id,'CI-OTHER-CO-PO',200,200,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Other company request';
INSERT INTO public.accounting_periods(company_id,period_name,starts_on,ends_on,status)
VALUES ('55555555-5555-4555-8555-555555555555','RLS test period','2026-12-01','2026-12-31','open');
INSERT INTO public.chart_of_accounts(company_id,code,account_name,account_type,normal_balance)
VALUES
 ('55555555-5555-4555-8555-555555555555','1000','Other company cash','asset','debit'),
 ('55555555-5555-4555-8555-555555555555','2000','Other company payables','liability','credit');
INSERT INTO public.journal_entries(company_id,entry_number,entry_date,description,source_module,status)
VALUES ('55555555-5555-4555-8555-555555555555','CI-RLS-JE-1','2026-12-11','Other company RLS fixture','manual','draft');
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit,credit,memo)
SELECT je.company_id,je.id,1,coa.id,1000,0,'RLS fixture debit'
FROM public.journal_entries je JOIN public.chart_of_accounts coa ON coa.company_id=je.company_id AND coa.code='1000'
WHERE je.entry_number='CI-RLS-JE-1';
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit,credit,memo)
SELECT je.company_id,je.id,2,coa.id,0,1000,'RLS fixture credit'
FROM public.journal_entries je JOIN public.chart_of_accounts coa ON coa.company_id=je.company_id AND coa.code='2000'
WHERE je.entry_number='CI-RLS-JE-1';
INSERT INTO public.inventory_movements(company_id,product_id,location_id,movement_type,quantity_delta,unit_cost,reason,recorded_by)
VALUES ('55555555-5555-4555-8555-555555555555',gen_random_uuid(),gen_random_uuid(),'receipt',1,100,'Other company RLS fixture','44444444-4444-4444-8444-444444444444');

-- Palma's Founder A must not see the second company's records in any tested module.
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
DO $palma_tenant_isolation$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_authority_envelopes WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company authority-envelope read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.suppliers WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company supplier read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.purchase_commitment_groups WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company commitment-group read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.purchase_requests WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company purchase-request read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.purchase_orders WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company purchase-order read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.accounting_periods WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company accounting-period read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.chart_of_accounts WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company chart-of-accounts read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.journal_entries WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company journal-entry read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.journal_lines WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company journal-line read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.inventory_movements WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company inventory-movement read leaked % rows',n; END IF;
END $palma_tenant_isolation$;

-- The second company's Founder A can see its own corresponding records.
SELECT set_config('request.jwt.claim.sub', '44444444-4444-4444-8444-444444444444', false);
DO $other_company_visibility$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_authority_envelopes WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company authority-envelope visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.suppliers WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company supplier visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.purchase_commitment_groups WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company commitment-group visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.purchase_requests WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company purchase-request visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.purchase_orders WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company purchase-order visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.accounting_periods WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company accounting-period visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.chart_of_accounts WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>2 THEN RAISE EXCEPTION 'Other company chart-of-accounts visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.journal_entries WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company journal-entry visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.journal_lines WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>2 THEN RAISE EXCEPTION 'Other company journal-line visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.inventory_movements WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company inventory-movement visibility failed'; END IF;
END $other_company_visibility$;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111',
       CASE WHEN e.initiative_key='warehouse-stock' THEN 'Warehouse request '||n ELSE 'Monthly request '||substring(e.initiative_key from '[0-9]+') END,
       CASE WHEN e.initiative_key='warehouse-stock' THEN CASE WHEN n=1 THEN 1200 ELSE 900 END ELSE 2000 END,
       'ETB','draft',e.id
FROM public.purchase_authority_envelopes e
CROSS JOIN generate_series(1,2) n
WHERE e.company_id='22222222-2222-4222-8222-222222222222'
  AND e.initiative_key<>'founder-a-large'
  AND (e.initiative_key='warehouse-stock' OR n=1);

UPDATE public.purchase_requests r
SET commitment_group_id=g.id
FROM public.purchase_commitment_groups g
WHERE r.company_id=g.company_id AND (
  (r.purpose LIKE 'Warehouse request %' AND g.group_key='warehouse-related')
  OR (r.purpose LIKE 'Monthly request %' AND g.group_key=lower(replace(r.purpose,'Monthly request ','monthly-')))
);
UPDATE public.purchase_requests SET status='approved'
WHERE purpose LIKE 'Warehouse request %' OR purpose LIKE 'Monthly request %';

-- Inactive suppliers cannot be used for new purchase orders.
UPDATE public.suppliers SET status='blocked'
WHERE id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
DO $blocked_supplier$
BEGIN
  BEGIN
    INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
    SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-BLOCKED-SUPPLIER',100,100,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
    FROM public.purchase_requests r WHERE r.purpose='Warehouse request 1';
    RAISE EXCEPTION 'TEST FAILURE: blocked supplier was used for a new PO';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: blocked supplier was used for a new PO' THEN RAISE; END IF;
  END;
END $blocked_supplier$;
UPDATE public.suppliers SET status='active'
WHERE id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

-- A company cannot bind a purchase order to another company's supplier.
DO $cross_company_supplier$
BEGIN
  BEGIN
    INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
    SELECT r.company_id,'cccccccc-cccc-4ccc-8ccc-cccccccccccc',r.id,'CI-CROSS-COMPANY-SUPPLIER',100,100,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
    FROM public.purchase_requests r WHERE r.purpose='Warehouse request 1';
    RAISE EXCEPTION 'TEST FAILURE: cross-company supplier was accepted';
  EXCEPTION WHEN raise_exception OR foreign_key_violation THEN
    IF SQLERRM='TEST FAILURE: cross-company supplier was accepted' THEN RAISE; END IF;
  END;
END $cross_company_supplier$;

-- The approved envelope's scope and ceiling cannot be silently rewritten.
DO $immutability$
BEGIN
  BEGIN
    UPDATE public.purchase_authority_envelopes SET approved_budget=20000
    WHERE initiative_key='warehouse-stock';
    RAISE EXCEPTION 'TEST FAILURE: approved initiative budget was mutable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: approved initiative budget was mutable' THEN RAISE; END IF;
  END;
END $immutability$;

-- Founder A may approve a larger purchase within the approved initiative budget.
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111','Founder A strategic purchase',4000,'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='founder-a-large';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='Founder A strategic purchase';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-FOUNDER-A-LARGE',3500,3500,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Founder A strategic purchase';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-FOUNDER-A-LARGE';

-- A request without Founder A's related-transaction assignment cannot be approved by Founder B.
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111','Founder B no-group request',1000,'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='founder-a-large';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='Founder B no-group request';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-FOUNDER-B-NO-GROUP',1000,1000,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Founder B no-group request';

-- Founder B cannot manufacture a second envelope to split the same initiative.
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', false);
DO $founder_b_no_group$
BEGIN
  BEGIN
    UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-FOUNDER-B-NO-GROUP';
    RAISE EXCEPTION 'TEST FAILURE: Founder B approved an ungrouped purchase';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B approved an ungrouped purchase' THEN RAISE; END IF;
  END;
END $founder_b_no_group$;
DO $founder_b$
BEGIN
  BEGIN
    INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget,created_by)
    VALUES ('22222222-2222-4222-8222-222222222222','founder-b-created','Unauthorized','Founder B must not create authority envelopes.',1000,'33333333-3333-4333-8333-333333333333');
    RAISE EXCEPTION 'TEST FAILURE: Founder B created an authority envelope';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B created an authority envelope' THEN RAISE; END IF;
  END;
END $founder_b$;
DO $founder_b_group$
BEGIN
  BEGIN
    INSERT INTO public.purchase_commitment_groups(company_id,authority_envelope_id,group_key,purpose,approved_budget)
    SELECT e.company_id,e.id,'founder-b-group','Founder B must not create related transaction groups.',1000
    FROM public.purchase_authority_envelopes e WHERE e.initiative_key='warehouse-stock';
    RAISE EXCEPTION 'TEST FAILURE: Founder B created a commitment group';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B created a commitment group' THEN RAISE; END IF;
  END;
END $founder_b_group$;

-- One related-transaction group may not be split into multiple supplier POs below ETB 2,000.
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-INIT-1',1200,1200,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Warehouse request 1';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-1';

-- An unrelated transaction in the same initiative may use its own Founder A group.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id,commitment_group_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111','Warehouse independent request',900,'ETB','draft',e.id,g.id
FROM public.purchase_authority_envelopes e JOIN public.purchase_commitment_groups g
 ON g.company_id=e.company_id AND g.authority_envelope_id=e.id AND g.group_key='warehouse-independent'
WHERE e.initiative_key='warehouse-stock';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='Warehouse independent request';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-UNRELATED-1',900,900,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Warehouse independent request';
SELECT set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-UNRELATED-1';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-INIT-2',900,900,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Warehouse request 2';
DO $$
BEGIN
  BEGIN
    UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-2';
    RAISE EXCEPTION 'TEST FAILURE: related purchases split across suppliers bypassed ETB 2,000 authority';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: related purchases split across suppliers bypassed ETB 2,000 authority' THEN RAISE; END IF;
  END;
END $$;

-- Founder A cannot delete an approved request or purchase order.
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
DO $delete_committed_po$
BEGIN
  BEGIN
    DELETE FROM public.purchase_orders WHERE order_number='CI-INIT-1';
    RAISE EXCEPTION 'TEST FAILURE: Founder A deleted an approved purchase order';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder A deleted an approved purchase order' THEN RAISE; END IF;
  END;
END $delete_committed_po$;
DO $delete_committed_request$
BEGIN
  BEGIN
    DELETE FROM public.purchase_requests WHERE purpose='Warehouse request 1';
    RAISE EXCEPTION 'TEST FAILURE: Founder A deleted an approved purchase request';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder A deleted an approved purchase request' THEN RAISE; END IF;
  END;
END $delete_committed_request$;

-- Cancellation does not restore the related-transaction group ceiling.
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', false);
UPDATE public.purchase_orders SET status='cancelled' WHERE order_number='CI-INIT-1';
DO $cancelled_commitment$
BEGIN
  BEGIN
    UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-2';
    RAISE EXCEPTION 'TEST FAILURE: cancellation erased the ETB 1,200 commitment';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: cancellation erased the ETB 1,200 commitment' THEN RAISE; END IF;
  END;
END $cancelled_commitment$;

-- Founder B has approved ETB 1,200 + ETB 900 in two distinct related groups
-- within one initiative. Five further ETB 1,400 orders bring the month to ETB 9,100;
-- the sixth exceeds the ETB 10,000 monthly cap.
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-1',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 1';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-1';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-2',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 2';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-2';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-3',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 3';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-3';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-4',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 4';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-4';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-5',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 5';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-5';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id,commitment_group_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-MONTH-6',1400,1400,'ETB','draft',r.authority_envelope_id,r.commitment_group_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 6';
DO $$
BEGIN
  BEGIN
    UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-6';
    RAISE EXCEPTION 'TEST FAILURE: Founder B exceeded ETB 10,000 monthly cap';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B exceeded ETB 10,000 monthly cap' THEN RAISE; END IF;
  END;
END $$;

-- New operational suppliers are quarantined until Founder A or Finance approves them.
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', false);
INSERT INTO public.suppliers(company_id,supplier_code,legal_name)
VALUES ('22222222-2222-4222-8222-222222222222','CI-PENDING-1','Pending Supplier Review');
DO $supplier_pending$
DECLARE v_status text;
BEGIN
  SELECT status INTO v_status FROM public.suppliers WHERE supplier_code='CI-PENDING-1';
  IF v_status IS DISTINCT FROM 'pending_review' THEN
    RAISE EXCEPTION 'New supplier must start pending review; got %',v_status;
  END IF;
  BEGIN
    UPDATE public.suppliers SET status='active' WHERE supplier_code='CI-PENDING-1';
    RAISE EXCEPTION 'TEST FAILURE: Founder B approved a supplier';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B approved a supplier' THEN RAISE; END IF;
  END;
  SELECT status INTO v_status FROM public.suppliers WHERE supplier_code='CI-PENDING-1';
  IF v_status IS DISTINCT FROM 'pending_review' THEN
    RAISE EXCEPTION 'Rejected supplier approval unexpectedly changed status';
  END IF;
END $supplier_pending$;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);
UPDATE public.suppliers SET status='active' WHERE supplier_code='CI-PENDING-1';
DO $supplier_approved$
DECLARE v_status text;
BEGIN
  SELECT status INTO v_status FROM public.suppliers WHERE supplier_code='CI-PENDING-1';
  IF v_status IS DISTINCT FROM 'active' THEN
    RAISE EXCEPTION 'Founder A supplier approval did not activate supplier';
  END IF;
END $supplier_approved$;

RESET ROLE;
