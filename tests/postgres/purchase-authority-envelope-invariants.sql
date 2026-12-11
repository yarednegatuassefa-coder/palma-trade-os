\set ON_ERROR_STOP on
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

UPDATE public.purchase_requests SET status='approved'
WHERE purpose LIKE 'Warehouse request %' OR purpose LIKE 'Monthly request %';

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
SELECT r.company_id,gen_random_uuid(),r.id,'CI-FOUNDER-A-LARGE',3500,3500,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Founder A strategic purchase';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-FOUNDER-A-LARGE';

-- Founder B cannot manufacture a second envelope to split the same initiative.
SELECT set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', false);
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

-- One initiative may not be split into multiple supplier POs below the ETB 2,000 limit.
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-INIT-1',1200,1200,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Warehouse request 1';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-INIT-1';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-INIT-2',900,900,'ETB','draft',r.authority_envelope_id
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
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder A deleted an approved purchase order' THEN RAISE; END IF;
  END;
END $delete_committed_po$;
DO $delete_committed_request$
BEGIN
  BEGIN
    DELETE FROM public.purchase_requests WHERE purpose='Warehouse request 1';
    RAISE EXCEPTION 'TEST FAILURE: Founder A deleted an approved purchase request';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder A deleted an approved purchase request' THEN RAISE; END IF;
  END;
END $delete_committed_request$;

-- Cancellation does not restore the related-transaction ceiling.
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

-- The first initiative already consumes ETB 1,200. Five further ETB 1,600
-- approvals bring the month to ETB 9,200; the sixth exceeds ETB 10,000.
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-1',1600,1600,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 1';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-1';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-2',1600,1600,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 2';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-2';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-3',1600,1600,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 3';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-3';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-4',1600,1600,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 4';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-4';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-5',1600,1600,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 5';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-5';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-6',1600,1600,'ETB','draft',r.authority_envelope_id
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

RESET ROLE;
