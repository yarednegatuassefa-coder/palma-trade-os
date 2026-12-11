-- Atomic supplier-invoice intake. The invoice header and every line either
-- commit together or roll back together; source evidence remains optional.
CREATE OR REPLACE FUNCTION public.create_supplier_invoice_with_lines(
  p_company_id uuid,
  p_supplier_id uuid,
  p_purchase_order_id uuid,
  p_invoice_number text,
  p_invoice_date date,
  p_due_date date,
  p_tax_minor bigint,
  p_freight_minor bigint,
  p_lines jsonb,
  p_source_document_ref text DEFAULT NULL,
  p_source_document_sha256 text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_company uuid;
  v_role text;
  v_po public.purchase_orders%ROWTYPE;
  v_supplier_status text;
  v_item jsonb;
  v_product_id uuid;
  v_description text;
  v_qty bigint;
  v_price bigint;
  v_subtotal bigint:=0;
  v_total bigint;
  v_invoice_id uuid;
  v_line_number integer:=0;
  v_seen_products uuid[]:='{}';
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Supplier invoice creation requires an authenticated user'; END IF;
  SELECT m.company_id,m.role INTO v_company,v_role
  FROM public.company_memberships m
  WHERE m.company_id=p_company_id AND m.user_id=auth.uid() AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations') LIMIT 1;
  IF v_company IS NULL THEN RAISE EXCEPTION 'No active authorised membership for the selected company'; END IF;
  IF p_tax_minor<0 OR p_freight_minor<0 OR p_tax_minor>1000000000000 OR p_freight_minor>1000000000000
    THEN RAISE EXCEPTION 'Tax and freight must be non-negative bounded ETB minor-unit amounts'; END IF;
  IF p_invoice_date IS NULL OR p_due_date IS NULL OR p_due_date<p_invoice_date
    THEN RAISE EXCEPTION 'Supplier invoice dates are invalid'; END IF;
  IF length(trim(coalesce(p_invoice_number,''))) NOT BETWEEN 1 AND 100
    THEN RAISE EXCEPTION 'Supplier invoice number must contain 1 to 100 characters'; END IF;
  IF jsonb_typeof(p_lines) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lines)=0 OR jsonb_array_length(p_lines)>200
    THEN RAISE EXCEPTION 'Supplier invoice requires between one and 200 lines'; END IF;
  IF p_source_document_sha256 IS NOT NULL AND lower(p_source_document_sha256) !~ '^[0-9a-f]{64}$'
    THEN RAISE EXCEPTION 'Source document SHA-256 must be 64 hexadecimal characters'; END IF;

  SELECT * INTO v_po FROM public.purchase_orders
  WHERE id=p_purchase_order_id AND company_id=v_company FOR SHARE;
  IF NOT FOUND OR v_po.status NOT IN('part_received','received')
    THEN RAISE EXCEPTION 'Supplier invoice requires a received same-company purchase order'; END IF;
  IF v_po.supplier_id<>p_supplier_id THEN RAISE EXCEPTION 'Supplier must match the purchase order'; END IF;
  SELECT s.status INTO v_supplier_status FROM public.suppliers s
  WHERE s.id=p_supplier_id AND s.company_id=v_company;
  IF v_supplier_status IS DISTINCT FROM 'active' THEN RAISE EXCEPTION 'Supplier must be active'; END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    BEGIN
      v_product_id:=(v_item->>'product_id')::uuid;
      v_qty:=(v_item->>'invoiced_quantity_milli')::bigint;
      v_price:=(v_item->>'unit_price_minor')::bigint;
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'Supplier invoice line % has invalid product, quantity or price',v_line_number;
    END;
    v_description:=trim(coalesce(v_item->>'description',''));
    IF v_qty<=0 OR v_price<=0 OR v_qty>1000000000000 OR v_price>1000000000000
      OR length(v_description)<1 OR length(v_description)>500
      THEN RAISE EXCEPTION 'Supplier invoice line % has invalid bounded quantity, price or description',v_line_number; END IF;
    IF v_product_id=ANY(v_seen_products) THEN
      RAISE EXCEPTION 'Each product may appear only once per supplier invoice; combine duplicate product lines';
    END IF;
    v_seen_products:=array_append(v_seen_products,v_product_id);
    IF NOT EXISTS(
      SELECT 1 FROM public.purchase_order_lines pol
      WHERE pol.company_id=v_company AND pol.purchase_order_id=v_po.id AND pol.product_id=v_product_id
    ) THEN RAISE EXCEPTION 'Supplier invoice line % product is not on the purchase order',v_line_number; END IF;
    v_subtotal:=v_subtotal+round(v_qty::numeric*v_price::numeric/1000)::bigint;
  END LOOP;
  IF v_subtotal<=0 OR v_subtotal>1000000000000000 THEN RAISE EXCEPTION 'Supplier invoice subtotal is invalid'; END IF;
  v_total:=v_subtotal+p_tax_minor+p_freight_minor;

  INSERT INTO public.supplier_invoices(
    company_id,supplier_id,purchase_order_id,invoice_number,invoice_date,due_date,
    currency,subtotal_minor,tax_minor,freight_minor,total_minor,status,
    source_document_ref,source_document_sha256,created_by
  ) VALUES (
    v_company,p_supplier_id,v_po.id,upper(trim(p_invoice_number)),p_invoice_date,p_due_date,
    'ETB',v_subtotal,p_tax_minor,p_freight_minor,v_total,'draft',
    nullif(trim(coalesce(p_source_document_ref,'')),''),lower(p_source_document_sha256),auth.uid()
  ) RETURNING id INTO v_invoice_id;

  v_line_number:=0;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    INSERT INTO public.supplier_invoice_lines(
      company_id,supplier_invoice_id,line_number,product_id,description,
      invoiced_quantity_milli,unit_price_minor
    ) VALUES (
      v_company,v_invoice_id,v_line_number,(v_item->>'product_id')::uuid,
      trim(v_item->>'description'),(v_item->>'invoiced_quantity_milli')::bigint,
      (v_item->>'unit_price_minor')::bigint
    );
  END LOOP;
  RETURN v_invoice_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_supplier_invoice_with_lines(uuid,uuid,uuid,text,date,date,bigint,bigint,jsonb,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_supplier_invoice_with_lines(uuid,uuid,uuid,text,date,date,bigint,bigint,jsonb,text,text) TO authenticated;
