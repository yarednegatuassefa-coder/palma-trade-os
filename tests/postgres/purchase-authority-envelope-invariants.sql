\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

-- Only Founder A can create an initiative envelope; its key is unique within Palma.
INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget,created_by)
VALUES
 ('22222222-2222-4222-8222-222222222222','warehouse-stock','Warehouse stock replenishment','Initial replenishment of the main warehouse inventory.',10000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-1','Monthly initiative 1','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-2','Monthly initiative 2','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-3','Monthly initiative 3','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-4','Monthly initiative 4','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-5','Monthly initiative 5','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222','monthly-6','Monthly initiative 6','Approved purchasing initiative for CI monthly cap test.',2000,'11111111-1111-4111-8111-111111111111');

DO $$
BEGIN
  BEGIN
    INSERT INTO public.purchase_authority_envelopes(company_id,initiative_key,initiative_name,scope_description,approved_budget,created_by)
    VALUES ('22222222-2222-4222-8222-222222222222','warehouse-stock','Duplicate','Duplicate initiative key must fail.',1000,'11111111-1111-4111-8111-111111111111');
    RAISE EXCEPTION 'TEST FAILURE: duplicate initiative key was accepted';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END $$;

INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT e.company_id,'11111111-1111-4111-8111-111111111111',
       CASE WHEN e.initiative_key='warehouse-stock' THEN 'Warehouse request '||n ELSE 'Monthly request '||substring(e.initiative_key from '[0-9]+') END,
       CASE WHEN e.initiative_key='warehouse-stock' THEN CASE WHEN n=1 THEN 1200 ELSE 900 END ELSE 2000 END,
       'ETB','draft',e.id
FROM public.purchase_authority_envelopes e
CROSS JOIN generate_series(1,2) n
WHERE e.company_id='22222222-2222-4222-8222-222222222222'
  AND (e.initiative_key='warehouse-stock' OR n=1);

UPDATE public.purchase_requests SET status='approved'
WHERE purpose LIKE 'Warehouse request %' OR purpose LIKE 'Monthly request %';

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

-- Five unrelated initiatives may use up to ETB 9,000 in the month; the sixth
-- approval would take Founder B above the cumulative ETB 10,000 monthly ceiling.
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-1',1800,1800,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 1';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-1';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-2',1800,1800,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 2';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-2';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-3',1800,1800,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 3';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-3';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-4',1800,1800,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 4';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-4';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-5',1800,1800,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='Monthly request 5';
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-MONTH-5';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,gen_random_uuid(),r.id,'CI-MONTH-6',1800,1800,'ETB','draft',r.authority_envelope_id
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
