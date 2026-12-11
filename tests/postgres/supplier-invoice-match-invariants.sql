\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);

-- The receiving test must replace one rejected unit with an accepted delivery before invoice matching.
DO $receipt_precondition$
DECLARE v_status text; v_accepted numeric; v_rejected numeric;
BEGIN
  SELECT status INTO v_status FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO';
  SELECT sum(grl.accepted_quantity),sum(grl.rejected_quantity)
  INTO v_accepted,v_rejected
  FROM public.goods_receipt_lines grl
  JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id
  WHERE gr.receipt_number IN('CI-GRN-1','CI-GRN-2') AND gr.status='posted';
  IF v_status<>'received' OR v_accepted<>10 OR v_rejected<>1 THEN
    RAISE EXCEPTION 'Supplier invoice test requires a received PO with ten accepted units, including one replacement, and one rejected unit';
  END IF;
END $receipt_precondition$;

-- Exact three-way match: invoice quantity is limited to accepted stock, not rejected units.
INSERT INTO public.supplier_invoices(
  company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
  currency,subtotal_minor,tax_minor,freight_minor,total_minor,source_document_ref,source_document_sha256
)
SELECT po.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',po.id,'SUP-INV-001',
       '2026-12-11','2027-01-10','ETB',90000,0,500,90500,
       'ci://supplier-invoice/001',repeat('a',64)
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';

INSERT INTO public.supplier_invoice_lines(
  company_id,supplier_invoice_id,line_number,product_id,description,invoiced_quantity_milli,unit_price_minor
)
SELECT i.company_id,i.id,1,'44444444-4444-4444-8444-444444444444',
       'Received stock, accepted quantity only',9000,10000
FROM public.supplier_invoices i WHERE i.invoice_number='SUP-INV-001';

UPDATE public.supplier_invoices SET status='submitted'
WHERE invoice_number='SUP-INV-001';

SELECT id AS matched_invoice_id FROM public.supplier_invoices
WHERE invoice_number='SUP-INV-001' \gset
SELECT public.match_supplier_invoice(:'matched_invoice_id'::uuid,'invoice-match-ci-001') AS matched_run_id \gset

DO $matched_result$
DECLARE v_status text; v_run_status text; v_ap bigint; v_freight bigint; v_base bigint; v_total bigint; v_qty bigint; v_invoice_id uuid; v_run_id uuid;
BEGIN
  SELECT id,status INTO v_invoice_id,v_status FROM public.supplier_invoices WHERE invoice_number='SUP-INV-001';
  SELECT id,status INTO v_run_id,v_run_status FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  SELECT amount_minor INTO v_ap FROM public.accounts_payable_proposals WHERE supplier_invoice_id=v_invoice_id;
  SELECT sum(freight_allocated_minor),sum(base_value_minor),sum(total_value_minor)
  INTO v_freight,v_base,v_total FROM public.inventory_valuation_proposal_lines l
  JOIN public.inventory_valuation_proposals p ON p.id=l.proposal_id
  WHERE p.supplier_invoice_id=v_invoice_id;
  SELECT accepted_quantity_milli INTO v_qty FROM public.supplier_invoice_match_lines WHERE match_run_id=v_run_id;
  IF v_status IS DISTINCT FROM 'matched' OR v_run_status IS DISTINCT FROM 'matched' OR v_ap IS DISTINCT FROM 90500
    OR v_freight IS DISTINCT FROM 500 OR v_base IS DISTINCT FROM 90000
    OR v_total IS DISTINCT FROM 90500 OR v_qty IS DISTINCT FROM 10000 THEN
    RAISE EXCEPTION 'Three-way match/AP/valuation proposal invariant failed: invoice %, match %, AP %, freight %, base %, total %, qty %',
      v_status,v_run_status,v_ap,v_freight,v_base,v_total,v_qty;
  END IF;
END $matched_result$;

-- Repeating the same idempotency key returns the same match run and creates no duplicate proposals.
DO $idempotency$
DECLARE v_again uuid; v_count integer; v_invoice_id uuid; v_run_id uuid;
BEGIN
  SELECT id INTO v_invoice_id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-001';
  SELECT id INTO v_run_id FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  v_again:=public.match_supplier_invoice(v_invoice_id,'invoice-match-ci-001');
  IF v_again<>v_run_id THEN RAISE EXCEPTION 'Match idempotency returned a different run'; END IF;
  SELECT count(*) INTO v_count FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  IF v_count<>1 THEN RAISE EXCEPTION 'Duplicate match run was created'; END IF;
END $idempotency$;

-- Accepted quantities already consumed by a prior matched invoice cannot be billed again.
INSERT INTO public.supplier_invoices(
  company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
  currency,subtotal_minor,tax_minor,freight_minor,total_minor
)
SELECT po.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',po.id,'SUP-INV-DUP-QTY',
       '2026-12-11','2027-01-10','ETB',20000,0,0,20000
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
INSERT INTO public.supplier_invoice_lines(company_id,supplier_invoice_id,line_number,product_id,description,invoiced_quantity_milli,unit_price_minor)
SELECT i.company_id,i.id,1,'44444444-4444-4444-8444-444444444444','Duplicate billing against previously invoiced receipt',2000,10000
FROM public.supplier_invoices i WHERE i.invoice_number='SUP-INV-DUP-QTY';
UPDATE public.supplier_invoices SET status='submitted' WHERE invoice_number='SUP-INV-DUP-QTY';
SELECT id AS duplicate_quantity_invoice_id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-DUP-QTY' \\gset
SELECT public.match_supplier_invoice(:'duplicate_quantity_invoice_id'::uuid,'invoice-match-ci-duplicate-qty') AS duplicate_quantity_run_id \\gset
DO $duplicate_quantity_invoice$
DECLARE v_status text; v_code boolean; v_ap integer; v_invoice_id uuid;
BEGIN
  SELECT id,status INTO v_invoice_id,v_status FROM public.supplier_invoices WHERE invoice_number='SUP-INV-DUP-QTY';
  SELECT 'INVOICE_QUANTITY_EXCEEDS_ACCEPTED_RECEIPT'=ANY(exception_codes)
    INTO v_code FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  SELECT count(*) INTO v_ap FROM public.accounts_payable_proposals WHERE supplier_invoice_id=v_invoice_id;
  IF v_status<>'exception' OR NOT v_code OR v_ap<>0 THEN
    RAISE EXCEPTION 'Previously invoiced accepted quantities were billed again';
  END IF;
END $duplicate_quantity_invoice$;

-- Rejected goods are not billable: invoicing eleven units when only ten were accepted must create an exception.
INSERT INTO public.supplier_invoices(
  company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
  currency,subtotal_minor,tax_minor,freight_minor,total_minor
)
SELECT po.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',po.id,'SUP-INV-OVER',
       '2026-12-11','2027-01-10','ETB',110000,0,0,110000
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
INSERT INTO public.supplier_invoice_lines(company_id,supplier_invoice_id,line_number,product_id,description,invoiced_quantity_milli,unit_price_minor)
SELECT i.company_id,i.id,1,'44444444-4444-4444-8444-444444444444','Overbilled quantity beyond accepted PO units',11000,10000
FROM public.supplier_invoices i WHERE i.invoice_number='SUP-INV-OVER';
UPDATE public.supplier_invoices SET status='submitted' WHERE invoice_number='SUP-INV-OVER';
SELECT id AS over_invoice_id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-OVER' \gset
SELECT public.match_supplier_invoice(:'over_invoice_id'::uuid,'invoice-match-ci-over') AS over_run_id \gset
DO $over_invoice$
DECLARE v_status text; v_code boolean; v_ap integer; v_invoice_id uuid; v_run_id uuid;
BEGIN
  SELECT id,status INTO v_invoice_id,v_status FROM public.supplier_invoices WHERE invoice_number='SUP-INV-OVER';
  SELECT id,'INVOICE_QUANTITY_EXCEEDS_ACCEPTED_RECEIPT'=ANY(exception_codes)
    INTO v_run_id,v_code FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  SELECT count(*) INTO v_ap FROM public.accounts_payable_proposals WHERE supplier_invoice_id=v_invoice_id;
  IF v_status IS DISTINCT FROM 'exception' OR v_code IS DISTINCT FROM true OR v_ap<>0 THEN
    RAISE EXCEPTION 'Overbilled rejected quantity was not held as an exception';
  END IF;
END $over_invoice$;

-- A unit-price mismatch is an exception, not an automatic payable.
INSERT INTO public.supplier_invoices(
  company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
  currency,subtotal_minor,tax_minor,freight_minor,total_minor
)
SELECT po.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',po.id,'SUP-INV-PRICE',
       '2026-12-11','2027-01-10','ETB',99000,0,0,99000
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
INSERT INTO public.supplier_invoice_lines(company_id,supplier_invoice_id,line_number,product_id,description,invoiced_quantity_milli,unit_price_minor)
SELECT i.company_id,i.id,1,'44444444-4444-4444-8444-444444444444','Price variance fixture',9000,11000
FROM public.supplier_invoices i WHERE i.invoice_number='SUP-INV-PRICE';
UPDATE public.supplier_invoices SET status='submitted' WHERE invoice_number='SUP-INV-PRICE';
SELECT id AS price_invoice_id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-PRICE' \gset
SELECT public.match_supplier_invoice(:'price_invoice_id'::uuid,'invoice-match-ci-price') AS price_run_id \gset
DO $price_exception$
DECLARE v_status text; v_code boolean; v_ap integer; v_invoice_id uuid;
BEGIN
  SELECT id,status INTO v_invoice_id,v_status FROM public.supplier_invoices WHERE invoice_number='SUP-INV-PRICE';
  SELECT 'UNIT_PRICE_MISMATCH'=ANY(exception_codes)
    INTO v_code FROM public.supplier_invoice_match_runs WHERE supplier_invoice_id=v_invoice_id;
  SELECT count(*) INTO v_ap FROM public.accounts_payable_proposals WHERE supplier_invoice_id=v_invoice_id;
  IF v_status<>'exception' OR NOT v_code OR v_ap<>0 THEN
    RAISE EXCEPTION 'Price variance was not held as an exception';
  END IF;
END $price_exception$;

-- A supplier invoice number is unique per supplier and company.
DO $duplicate_invoice$
BEGIN
  BEGIN
    INSERT INTO public.supplier_invoices(
      company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
      currency,subtotal_minor,tax_minor,freight_minor,total_minor
    )
    SELECT po.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',po.id,'SUP-INV-001',
           '2026-12-11','2027-01-10','ETB',100,0,0,100
    FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
    RAISE EXCEPTION 'TEST FAILURE: duplicate supplier invoice number accepted';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END $duplicate_invoice$;

-- A matched invoice is immutable; exceptions require a reasoned revision.
DO $matched_lock$
BEGIN
  BEGIN
    UPDATE public.supplier_invoices SET status='draft' WHERE invoice_number='SUP-INV-001';
    RAISE EXCEPTION 'TEST FAILURE: matched supplier invoice was reopened without a revision workflow';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: matched supplier invoice was reopened without a revision workflow' THEN RAISE; END IF;
  END;
END $matched_lock$;

-- Reusing an idempotency key for another invoice is rejected.
DO $key_reuse$
DECLARE v_invoice_id uuid;
BEGIN
  SELECT id INTO v_invoice_id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-OVER';
  BEGIN
    PERFORM public.match_supplier_invoice(v_invoice_id,'invoice-match-ci-001');
    RAISE EXCEPTION 'TEST FAILURE: match idempotency key was reused for another invoice';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: match idempotency key was reused for another invoice' THEN RAISE; END IF;
  END;
END $key_reuse$;

-- The second company's invoice is visible only to its own membership.
SELECT set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
INSERT INTO public.supplier_invoices(
  company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
  currency,subtotal_minor,tax_minor,freight_minor,total_minor
)
SELECT po.company_id,'cccccccc-cccc-4ccc-8ccc-cccccccccccc',po.id,'OTHER-INV-001',
       '2026-12-11','2027-01-10','ETB',20000,0,0,20000
FROM public.purchase_orders po WHERE po.order_number='CI-OTHER-CO-PO';
DO $other_invoice_visibility$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.supplier_invoices WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>1 THEN RAISE EXCEPTION 'Other company invoice visibility failed'; END IF;
  SELECT count(*) INTO n FROM public.accounts_payable_proposals WHERE company_id='22222222-2222-4222-8222-222222222222';
  IF n<>0 THEN RAISE EXCEPTION 'Other company can read Palma AP proposals'; END IF;
END $other_invoice_visibility$;

SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $palma_invoice_isolation$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.supplier_invoices WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company supplier invoice read leaked % rows',n; END IF;
  SELECT count(*) INTO n FROM public.accounts_payable_proposals WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company AP proposal read leaked % rows',n; END IF;
END $palma_invoice_isolation$;

-- Atomic multi-line intake RPC saves header and all lines together.
SELECT public.create_supplier_invoice_with_lines(
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (SELECT id FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO'),
  'SUP-INV-ATOMIC','2026-12-11','2027-01-10',0,0,
  '[{"product_id":"44444444-4444-4444-8444-444444444444","description":"Atomic invoice fixture","invoiced_quantity_milli":9000,"unit_price_minor":10000}]'::jsonb
);
DO $atomic_invoice$
DECLARE v_subtotal bigint; v_total bigint; v_lines integer;
BEGIN
  SELECT subtotal_minor,total_minor INTO v_subtotal,v_total FROM public.supplier_invoices WHERE invoice_number='SUP-INV-ATOMIC';
  SELECT count(*) INTO v_lines FROM public.supplier_invoice_lines
  WHERE supplier_invoice_id=(SELECT id FROM public.supplier_invoices WHERE invoice_number='SUP-INV-ATOMIC');
  IF v_subtotal<>90000 OR v_total<>90000 OR v_lines<>1
    THEN RAISE EXCEPTION 'Atomic supplier invoice creation did not reconcile header and line'; END IF;
END $atomic_invoice$;

-- Invalid PO product causes the entire header-and-lines transaction to roll back.
DO $atomic_invoice_rollback$
DECLARE v_failed boolean:=false;
BEGIN
  BEGIN
    PERFORM public.create_supplier_invoice_with_lines(
      '22222222-2222-4222-8222-222222222222',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      (SELECT id FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO'),
      'SUP-INV-ATOMIC-FAIL','2026-12-11','2027-01-10',0,0,
      '[{"product_id":"99999999-9999-4999-8999-999999999999","description":"Invalid product","invoiced_quantity_milli":1000,"unit_price_minor":10000}]'::jsonb
    );
    RAISE EXCEPTION 'TEST FAILURE: invalid invoice line unexpectedly created an invoice';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: invalid invoice line unexpectedly created an invoice' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Atomic invoice failure was not raised'; END IF;
  IF EXISTS(SELECT 1 FROM public.supplier_invoices WHERE invoice_number='SUP-INV-ATOMIC-FAIL')
    THEN RAISE EXCEPTION 'Failed atomic invoice creation left an orphan header'; END IF;
END $atomic_invoice_rollback$;

RESET ROLE;
