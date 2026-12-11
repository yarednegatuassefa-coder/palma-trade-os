-- Atomic, server-authorised creation of a purchase-order header and its lines.
-- Prevents orphan headers when line validation fails.
CREATE OR REPLACE FUNCTION public.create_purchase_order_with_lines(
  p_request_id uuid,
  p_supplier_id uuid,
  p_order_number text,
  p_order_date date,
  p_expected_date date,
  p_delivery_cost numeric,
  p_tax_amount numeric,
  p_lines jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_request public.purchase_requests%ROWTYPE;
  v_role text;
  v_supplier_status text;
  v_item jsonb;
  v_product_id uuid;
  v_quantity numeric(18,3);
  v_unit_price numeric(18,2);
  v_subtotal numeric(18,2):=0;
  v_total numeric(18,2);
  v_order_id uuid;
  v_line_number integer:=0;
  v_product_active boolean;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Purchase order creation requires an authenticated user'; END IF;
  SELECT * INTO v_request FROM public.purchase_requests
  WHERE id=p_request_id FOR UPDATE;
  IF NOT FOUND OR v_request.status IS DISTINCT FROM 'approved' THEN
    RAISE EXCEPTION 'A purchase order requires an approved purchase request';
  END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=v_request.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','founder_b','finance','operations') THEN
    RAISE EXCEPTION 'User is not authorised to create purchase orders';
  END IF;
  SELECT s.status INTO v_supplier_status FROM public.suppliers s
  WHERE s.id=p_supplier_id AND s.company_id=v_request.company_id;
  IF v_supplier_status IS DISTINCT FROM 'active' THEN
    RAISE EXCEPTION 'Purchase order requires an active supplier in the same company';
  END IF;
  IF length(trim(coalesce(p_order_number,'')))<3 OR length(trim(p_order_number))>80
    THEN RAISE EXCEPTION 'Purchase order number must contain 3 to 80 characters'; END IF;
  IF p_order_date IS NULL OR (p_expected_date IS NOT NULL AND p_expected_date<p_order_date)
    THEN RAISE EXCEPTION 'Purchase order dates are invalid'; END IF;
  IF coalesce(p_delivery_cost,-1)<0 OR coalesce(p_tax_amount,-1)<0
    THEN RAISE EXCEPTION 'Delivery and tax amounts must be non-negative'; END IF;
  IF jsonb_typeof(p_lines) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lines)=0 OR jsonb_array_length(p_lines)>200
    THEN RAISE EXCEPTION 'A purchase order requires between one and 200 lines'; END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    BEGIN
      v_product_id:=(v_item->>'product_id')::uuid;
      v_quantity:=(v_item->>'ordered_quantity')::numeric;
      v_unit_price:=(v_item->>'unit_price')::numeric;
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'Purchase-order line % has invalid product, quantity or price',v_line_number;
    END;
    IF v_quantity<=0 OR v_unit_price<=0 OR v_quantity>1000000000 OR v_unit_price>1000000000
      THEN RAISE EXCEPTION 'Purchase-order line % quantity and price must be positive and within limits',v_line_number; END IF;
    SELECT p.active INTO v_product_active FROM public.products p
    WHERE p.id=v_product_id AND p.company_id=v_request.company_id;
    IF v_product_active IS DISTINCT FROM true
      THEN RAISE EXCEPTION 'Purchase-order line % requires an active same-company product',v_line_number; END IF;
    v_subtotal:=v_subtotal+round(v_quantity*v_unit_price,2);
  END LOOP;
  v_total:=v_subtotal+p_delivery_cost+p_tax_amount;
  IF v_total<=0 OR v_total>v_request.estimated_total
    THEN RAISE EXCEPTION 'Purchase order total exceeds the approved request estimate'; END IF;

  INSERT INTO public.purchase_orders(
    company_id,supplier_id,request_id,order_number,order_date,expected_date,
    subtotal,delivery_cost,tax_amount,total,currency,status,authority_envelope_id,commitment_group_id
  ) VALUES (
    v_request.company_id,p_supplier_id,v_request.id,upper(trim(p_order_number)),p_order_date,p_expected_date,
    v_subtotal,p_delivery_cost,p_tax_amount,v_total,v_request.currency,'draft',v_request.authority_envelope_id,v_request.commitment_group_id
  ) RETURNING id INTO v_order_id;

  v_line_number:=0;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    INSERT INTO public.purchase_order_lines(
      company_id,purchase_order_id,line_number,product_id,ordered_quantity,unit_price
    ) VALUES (
      v_request.company_id,v_order_id,v_line_number,(v_item->>'product_id')::uuid,
      (v_item->>'ordered_quantity')::numeric,(v_item->>'unit_price')::numeric
    );
  END LOOP;
  RETURN v_order_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_purchase_order_with_lines(uuid,uuid,text,date,date,numeric,numeric,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_purchase_order_with_lines(uuid,uuid,text,date,date,numeric,numeric,jsonb) TO authenticated;
