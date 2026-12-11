\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);

-- A PO header without persisted lines must not be approvable.
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT '22222222-2222-4222-8222-222222222222',
       '11111111-1111-4111-8111-111111111111',
       'CI No-line request',500,'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='warehouse-stock';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='CI No-line request';
INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-PO-NO-LINES',500,500,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='CI No-line request';
DO $no_lines$
BEGIN
  BEGIN
    UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-PO-NO-LINES';
    RAISE EXCEPTION 'TEST FAILURE: PO without line items was approved';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: PO without line items was approved' THEN RAISE; END IF;
  END;
END $no_lines$;

-- Create an approved request and draft PO tied to the same initiative envelope.
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT '22222222-2222-4222-8222-222222222222',
       '11111111-1111-4111-8111-111111111111',
       'CI Receiving request',1200,'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='warehouse-stock';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='CI Receiving request';

INSERT INTO public.purchase_orders(company_id,supplier_id,request_id,order_number,subtotal,total,currency,status,authority_envelope_id)
SELECT r.company_id,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',r.id,'CI-RECEIVE-PO',1000,1000,'ETB','draft',r.authority_envelope_id
FROM public.purchase_requests r WHERE r.purpose='CI Receiving request';

INSERT INTO public.purchase_order_lines(company_id,purchase_order_id,line_number,product_id,ordered_quantity,unit_price)
SELECT po.company_id,po.id,1,'44444444-4444-4444-8444-444444444444',10,100
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';

DO $$
DECLARE v_total numeric; v_subtotal numeric;
BEGIN
  SELECT total,subtotal INTO v_total,v_subtotal FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO';
  IF v_total<>1000 OR v_subtotal<>1000 THEN
    RAISE EXCEPTION 'PO totals were not recalculated from persisted lines: subtotal %, total %',v_subtotal,v_total;
  END IF;
END $$;

UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-RECEIVE-PO';

-- First partial receipt: six accepted units enter stock; one rejected unit is evidence only.
INSERT INTO public.goods_receipts(company_id,purchase_order_id,receipt_number,received_by,status)
SELECT po.company_id,po.id,'CI-GRN-1','11111111-1111-4111-8111-111111111111','draft'
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
INSERT INTO public.goods_receipt_lines(company_id,goods_receipt_id,purchase_order_id,purchase_order_line_id,product_id,location_id,accepted_quantity,rejected_quantity,unit_cost,rejection_note)
SELECT gr.company_id,gr.id,gr.purchase_order_id,pol.id,pol.product_id,
       '55555555-5555-4555-8555-555555555555',6,1,1,'One unit damaged'
FROM public.goods_receipts gr
JOIN public.purchase_order_lines pol ON pol.purchase_order_id=gr.purchase_order_id
WHERE gr.receipt_number='CI-GRN-1';
UPDATE public.goods_receipts SET status='posted' WHERE receipt_number='CI-GRN-1';

DO $receipt_movement_type$
DECLARE v_status text; v_qty numeric; v_type_count integer;
BEGIN
  SELECT status INTO v_status FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO';
  SELECT coalesce(sum(quantity_delta),0),count(*) FILTER(WHERE movement_type='purchase_receipt')
  INTO v_qty,v_type_count FROM public.inventory_movements
  WHERE reference_type='goods_receipt' AND reference_id=(SELECT id FROM public.goods_receipts WHERE receipt_number='CI-GRN-1');
  IF v_status<>'part_received' OR v_qty<>6 OR v_type_count<>1 THEN
    RAISE EXCEPTION 'Partial receipt should set part_received and post six units with purchase_receipt movement type; status %, quantity %, correct movement rows %',v_status,v_qty,v_type_count;
  END IF;
END $receipt_movement_type$;

-- Rejected units do not fulfil the order; a second receipt cannot exceed the remaining accepted quantity.
INSERT INTO public.goods_receipts(company_id,purchase_order_id,receipt_number,received_by,status)
SELECT po.company_id,po.id,'CI-GRN-OVER','11111111-1111-4111-8111-111111111111','draft'
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
DO $over_receipt$
BEGIN
  BEGIN
    INSERT INTO public.goods_receipt_lines(company_id,goods_receipt_id,purchase_order_id,purchase_order_line_id,product_id,location_id,accepted_quantity,rejected_quantity,unit_cost,rejection_note)
    SELECT gr.company_id,gr.id,gr.purchase_order_id,pol.id,pol.product_id,
           '55555555-5555-4555-8555-555555555555',5,0,1,NULL
    FROM public.goods_receipts gr JOIN public.purchase_order_lines pol ON pol.purchase_order_id=gr.purchase_order_id
    WHERE gr.receipt_number='CI-GRN-OVER';
    RAISE EXCEPTION 'TEST FAILURE: over-receipt was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: over-receipt was accepted' THEN RAISE; END IF;
  END;
END $over_receipt$;

-- The supplier replaces the rejected unit: four further accepted units complete the order.
INSERT INTO public.goods_receipts(company_id,purchase_order_id,receipt_number,received_by,status)
SELECT po.company_id,po.id,'CI-GRN-2','11111111-1111-4111-8111-111111111111','draft'
FROM public.purchase_orders po WHERE po.order_number='CI-RECEIVE-PO';
INSERT INTO public.goods_receipt_lines(company_id,goods_receipt_id,purchase_order_id,purchase_order_line_id,product_id,location_id,accepted_quantity,rejected_quantity,unit_cost)
SELECT gr.company_id,gr.id,gr.purchase_order_id,pol.id,pol.product_id,
       '55555555-5555-4555-8555-555555555555',4,0,1
FROM public.goods_receipts gr JOIN public.purchase_order_lines pol ON pol.purchase_order_id=gr.purchase_order_id
WHERE gr.receipt_number='CI-GRN-2';
UPDATE public.goods_receipts SET status='posted' WHERE receipt_number='CI-GRN-2';

DO $$
DECLARE v_status text; v_qty numeric; v_receipt_count integer;
BEGIN
  SELECT status INTO v_status FROM public.purchase_orders WHERE order_number='CI-RECEIVE-PO';
  SELECT coalesce(sum(quantity_delta),0) INTO v_qty FROM public.inventory_movements
  WHERE reference_type='goods_receipt' AND reference_id IN(
    SELECT id FROM public.goods_receipts WHERE receipt_number IN('CI-GRN-1','CI-GRN-2')
  );
  SELECT count(*) INTO v_receipt_count FROM public.inventory_movements
  WHERE reference_type='goods_receipt' AND reference_id IN(
    SELECT id FROM public.goods_receipts WHERE receipt_number IN('CI-GRN-1','CI-GRN-2')
  );
  IF v_status<>'received' OR v_qty<>10 OR v_receipt_count<>2 THEN
    RAISE EXCEPTION 'PO should close only after ten accepted replacement-inclusive units are posted; status %, quantity %, rows %',v_status,v_qty,v_receipt_count;
  END IF;
END $$;

-- Posted receipt evidence and inventory movements cannot be rewritten.
DO $immutability$
DECLARE v_id uuid;
BEGIN
  UPDATE public.goods_receipts SET notes='tampered'
  WHERE receipt_number='CI-GRN-1' RETURNING id INTO v_id;
  IF FOUND THEN RAISE EXCEPTION 'TEST FAILURE: posted receipt was editable'; END IF;
  BEGIN
    UPDATE public.inventory_movements SET quantity_delta=999
    WHERE reference_type='goods_receipt';
    RAISE EXCEPTION 'TEST FAILURE: receipt movement was editable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: receipt movement was editable' THEN RAISE; END IF;
  END;
END $immutability$;

DO $audit$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.audit_events WHERE entity_type='purchase_order_lines' AND action='insert')
    THEN RAISE EXCEPTION 'Purchase-order line audit event missing'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.audit_events WHERE entity_type='goods_receipts' AND action='update')
    THEN RAISE EXCEPTION 'Goods-receipt posting audit event missing'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.audit_events WHERE entity_type='goods_receipt_lines' AND action='insert')
    THEN RAISE EXCEPTION 'Goods-receipt line audit event missing'; END IF;
END $audit$;

-- Atomic RPC creates a reconciled header and all requested lines in one transaction.
INSERT INTO public.purchase_requests(company_id,requested_by,purpose,estimated_total,currency,status,authority_envelope_id)
SELECT '22222222-2222-4222-8222-222222222222',
       '11111111-1111-4111-8111-111111111111',
       'CI Atomic PO request',700,'ETB','draft',e.id
FROM public.purchase_authority_envelopes e WHERE e.initiative_key='warehouse-stock';
UPDATE public.purchase_requests SET status='approved' WHERE purpose='CI Atomic PO request';
SELECT public.create_purchase_order_with_lines(
  (SELECT id FROM public.purchase_requests WHERE purpose='CI Atomic PO request'),
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','CI-ATOMIC-PO-1',current_date,current_date+7,
  10,5,
  '[{"product_id":"44444444-4444-4444-8444-444444444444","ordered_quantity":2,"unit_price":100},
    {"product_id":"44444444-4444-4444-8444-444444444444","ordered_quantity":3,"unit_price":100}]'::jsonb
);
DO $atomic_po$
DECLARE v_id uuid; v_subtotal numeric; v_total numeric; v_lines integer; v_status text;
BEGIN
  SELECT id,subtotal,total,status INTO v_id,v_subtotal,v_total,v_status
  FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-1';
  SELECT count(*) INTO v_lines FROM public.purchase_order_lines WHERE purchase_order_id=v_id;
  IF v_id IS NULL OR v_subtotal<>500 OR v_total<>515 OR v_lines<>2 OR v_status<>'draft' THEN
    RAISE EXCEPTION 'Atomic PO creation invariant failed: subtotal %, total %, lines %, status %',v_subtotal,v_total,v_lines,v_status;
  END IF;
END $atomic_po$;

-- Invalid line data rolls the entire header-and-lines operation back.
DO $atomic_rollback$
DECLARE v_request uuid;
BEGIN
  SELECT id INTO v_request FROM public.purchase_requests WHERE purpose='CI Atomic PO request';
  BEGIN
    PERFORM public.create_purchase_order_with_lines(
      v_request,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','CI-ATOMIC-PO-FAIL',current_date,NULL,0,0,
      '[{"product_id":"99999999-9999-4999-8999-999999999999","ordered_quantity":1,"unit_price":100}]'::jsonb
    );
    RAISE EXCEPTION 'TEST FAILURE: invalid PO line unexpectedly created an order';
  EXCEPTION WHEN raise_exception OR foreign_key_violation THEN
    IF SQLERRM='TEST FAILURE: invalid PO line unexpectedly created an order' THEN RAISE; END IF;
  END;
  IF EXISTS(SELECT 1 FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-FAIL')
    THEN RAISE EXCEPTION 'Failed atomic PO creation left an orphan header'; END IF;
END $atomic_rollback$;

-- Atomic goods receipt creation validates PO lines and posts accepted stock exactly once.
UPDATE public.purchase_orders SET status='approved' WHERE order_number='CI-ATOMIC-PO-1';
SELECT public.create_goods_receipt_with_lines(
  (SELECT id FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-1'),
  'CI-ATOMIC-GRN',current_date,'Atomic receipt workflow fixture',
  (SELECT jsonb_agg(jsonb_build_object(
    'purchase_order_line_id',l.id,'location_id','55555555-5555-4555-8555-555555555555',
    'accepted_quantity',1,'rejected_quantity',0,'rejection_note',NULL
  )) FROM (
    SELECT id FROM public.purchase_order_lines
    WHERE purchase_order_id=(SELECT id FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-1')
    ORDER BY line_number LIMIT 1
  ) l)
);
DO $atomic_grn_draft$
DECLARE v_status text; v_count integer;
BEGIN
  SELECT status INTO v_status FROM public.goods_receipts WHERE receipt_number='CI-ATOMIC-GRN';
  SELECT count(*) INTO v_count FROM public.goods_receipt_lines
  WHERE goods_receipt_id=(SELECT id FROM public.goods_receipts WHERE receipt_number='CI-ATOMIC-GRN');
  IF v_status<>'draft' OR v_count<>1 THEN
    RAISE EXCEPTION 'Atomic goods receipt did not persist a complete draft';
  END IF;
END $atomic_grn_draft$;
UPDATE public.goods_receipts SET status='posted' WHERE receipt_number='CI-ATOMIC-GRN';
DO $atomic_grn_post$
DECLARE v_qty numeric; v_status text;
BEGIN
  SELECT coalesce(sum(quantity_delta),0) INTO v_qty FROM public.inventory_movements
  WHERE reference_type='goods_receipt'
    AND reference_id=(SELECT id FROM public.goods_receipts WHERE receipt_number='CI-ATOMIC-GRN');
  SELECT status INTO v_status FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-1';
  IF v_qty<>1 OR v_status<>'part_received' THEN
    RAISE EXCEPTION 'Atomic goods receipt posting failed: accepted quantity %, PO status %',v_qty,v_status;
  END IF;
END $atomic_grn_post$;

-- A second receipt cannot exceed the remaining ordered quantity.
DO $over_receipt$
DECLARE v_po uuid; v_line uuid; v_failed boolean:=false;
BEGIN
  SELECT id INTO v_po FROM public.purchase_orders WHERE order_number='CI-ATOMIC-PO-1';
  SELECT id INTO v_line FROM public.purchase_order_lines WHERE purchase_order_id=v_po ORDER BY line_number LIMIT 1;
  BEGIN
    PERFORM public.create_goods_receipt_with_lines(
      v_po,'CI-OVER-RECEIPT',current_date,'Over-receipt rejection fixture',
      jsonb_build_array(jsonb_build_object(
        'purchase_order_line_id',v_line,'location_id','55555555-5555-4555-8555-555555555555',
        'accepted_quantity',2,'rejected_quantity',0
      ))
    );
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE '%exceed%' OR SQLERRM LIKE '%remaining%' THEN v_failed:=true; ELSE RAISE; END IF;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'TEST FAILURE: over-receipt was accepted'; END IF;
  IF EXISTS(SELECT 1 FROM public.goods_receipts WHERE receipt_number='CI-OVER-RECEIPT')
    THEN RAISE EXCEPTION 'Rejected over-receipt left an orphan header'; END IF;
END $over_receipt$;

RESET ROLE;
