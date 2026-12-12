-- Atomic goods-receipt draft creation with server-validated PO-line and warehouse links.
CREATE OR REPLACE FUNCTION public.create_goods_receipt_with_lines(
  p_purchase_order_id uuid,
  p_receipt_number text,
  p_received_on date,
  p_notes text,
  p_lines jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_po public.purchase_orders%ROWTYPE;
  v_role text;
  v_item jsonb;
  v_po_line public.purchase_order_lines%ROWTYPE;
  v_location_id uuid;
  v_accepted numeric(18,3);
  v_rejected numeric(18,3);
  v_rejection_note text;
  v_receipt_id uuid;
  v_line_count integer:=0;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Goods receipt creation requires an authenticated user'; END IF;
  SELECT * INTO v_po FROM public.purchase_orders
  WHERE id=p_purchase_order_id FOR SHARE;
  IF NOT FOUND OR v_po.status NOT IN('approved','sent','part_received') THEN
    RAISE EXCEPTION 'Goods may only be received against an approved, dispatched or partially received order';
  END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=v_po.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','operations') THEN
    RAISE EXCEPTION 'Only Founder A or Operations may create goods receipts';
  END IF;
  IF length(trim(coalesce(p_receipt_number,'')))<3 OR length(trim(p_receipt_number))>80
    THEN RAISE EXCEPTION 'Goods receipt number must contain 3 to 80 characters'; END IF;
  IF p_received_on IS NULL OR p_received_on>current_date+interval '1 day'
    THEN RAISE EXCEPTION 'Goods receipt date is invalid'; END IF;
  IF jsonb_typeof(p_lines) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lines)=0 OR jsonb_array_length(p_lines)>200
    THEN RAISE EXCEPTION 'A goods receipt requires between one and 200 lines'; END IF;

  INSERT INTO public.goods_receipts(
    company_id,purchase_order_id,receipt_number,received_on,status,received_by,notes
  ) VALUES (
    v_po.company_id,v_po.id,upper(trim(p_receipt_number)),p_received_on,'draft',auth.uid(),nullif(trim(coalesce(p_notes,'')),'')
  ) RETURNING id INTO v_receipt_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_count:=v_line_count+1;
    BEGIN
      v_location_id:=(v_item->>'location_id')::uuid;
      v_accepted:=coalesce((v_item->>'accepted_quantity')::numeric,0);
      v_rejected:=coalesce((v_item->>'rejected_quantity')::numeric,0);
      v_rejection_note:=nullif(trim(coalesce(v_item->>'rejection_note','')),'');
      SELECT * INTO v_po_line FROM public.purchase_order_lines pol
      WHERE pol.id=(v_item->>'purchase_order_line_id')::uuid
        AND pol.company_id=v_po.company_id AND pol.purchase_order_id=v_po.id;
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'Goods receipt line % has invalid references or quantities',v_line_count;
    END;
    IF NOT FOUND THEN RAISE EXCEPTION 'Goods receipt line % does not belong to the selected purchase order',v_line_count; END IF;
    IF v_accepted<0 OR v_rejected<0 OR v_accepted+v_rejected<=0
      THEN RAISE EXCEPTION 'Goods receipt line % must have positive accepted or rejected quantity',v_line_count; END IF;
    IF v_rejected>0 AND length(coalesce(v_rejection_note,''))<5
      THEN RAISE EXCEPTION 'Rejected quantity on line % requires a documented reason',v_line_count; END IF;
    INSERT INTO public.goods_receipt_lines(
      company_id,goods_receipt_id,purchase_order_id,purchase_order_line_id,product_id,location_id,
      accepted_quantity,rejected_quantity,unit_cost,rejection_note
    ) VALUES (
      v_po.company_id,v_receipt_id,v_po.id,v_po_line.id,v_po_line.product_id,v_location_id,
      v_accepted,v_rejected,v_po_line.unit_price,v_rejection_note
    );
  END LOOP;
  RETURN v_receipt_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_goods_receipt_with_lines(uuid,text,date,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_goods_receipt_with_lines(uuid,text,date,text,jsonb) TO authenticated;
