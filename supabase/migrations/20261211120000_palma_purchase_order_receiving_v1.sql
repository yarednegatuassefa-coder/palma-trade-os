-- Persist purchase-order lines and goods receipts; post accepted stock only once.
-- Depends on append-only audit/inventory controls and initiative authority envelopes.

CREATE UNIQUE INDEX IF NOT EXISTS purchase_orders_id_company_uidx
  ON public.purchase_orders(id,company_id);
CREATE UNIQUE INDEX IF NOT EXISTS products_id_company_uidx
  ON public.products(id,company_id);
CREATE UNIQUE INDEX IF NOT EXISTS locations_id_company_uidx
  ON public.locations(id,company_id);

CREATE TABLE public.purchase_order_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  purchase_order_id uuid NOT NULL,
  line_number integer NOT NULL CHECK(line_number>0),
  product_id uuid NOT NULL,
  ordered_quantity numeric(18,3) NOT NULL CHECK(ordered_quantity>0),
  unit_price numeric(18,2) NOT NULL CHECK(unit_price>0),
  line_total numeric(18,2) GENERATED ALWAYS AS (round(ordered_quantity*unit_price,2)) STORED,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT purchase_order_lines_po_company_fk FOREIGN KEY(purchase_order_id,company_id)
    REFERENCES public.purchase_orders(id,company_id),
  CONSTRAINT purchase_order_lines_product_company_fk FOREIGN KEY(product_id,company_id)
    REFERENCES public.products(id,company_id),
  CONSTRAINT purchase_order_lines_id_company_po_unique UNIQUE(id,company_id,purchase_order_id),
  CONSTRAINT purchase_order_lines_number_unique UNIQUE(purchase_order_id,line_number)
);

CREATE INDEX purchase_order_lines_company_po_idx
  ON public.purchase_order_lines(company_id,purchase_order_id);

ALTER TABLE public.purchase_order_lines ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.purchase_order_lines FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.purchase_order_lines TO authenticated;

CREATE POLICY "members read purchase order lines" ON public.purchase_order_lines
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_order_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY "procurement roles insert purchase order lines" ON public.purchase_order_lines
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.purchase_orders po ON po.id=purchase_order_lines.purchase_order_id AND po.company_id=purchase_order_lines.company_id
  WHERE m.company_id=purchase_order_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations') AND po.status IN('draft','pending_approval')
));
CREATE POLICY "procurement roles update purchase order lines" ON public.purchase_order_lines
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.purchase_orders po ON po.id=purchase_order_lines.purchase_order_id AND po.company_id=purchase_order_lines.company_id
  WHERE m.company_id=purchase_order_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations') AND po.status IN('draft','pending_approval')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.purchase_orders po ON po.id=purchase_order_lines.purchase_order_id AND po.company_id=purchase_order_lines.company_id
  WHERE m.company_id=purchase_order_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations') AND po.status IN('draft','pending_approval')
));

CREATE OR REPLACE FUNCTION public.guard_purchase_order_line()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE po_status text; po_company uuid; product_active boolean; actor_role text;
BEGIN
  SELECT m.role INTO actor_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR actor_role IS NULL OR actor_role NOT IN('founder_a','founder_b','finance','operations')
    THEN RAISE EXCEPTION 'User is not authorised to manage purchase-order lines'; END IF;
  SELECT po.status,po.company_id INTO po_status,po_company
  FROM public.purchase_orders po WHERE po.id=NEW.purchase_order_id;
  IF po_company IS DISTINCT FROM NEW.company_id OR po_status NOT IN('draft','pending_approval')
    THEN RAISE EXCEPTION 'Purchase-order lines can only be changed on a same-company draft order'; END IF;
  SELECT p.active INTO product_active FROM public.products p
  WHERE p.id=NEW.product_id AND p.company_id=NEW.company_id;
  IF product_active IS DISTINCT FROM true THEN RAISE EXCEPTION 'Purchase-order product must be active in the same company'; END IF;
  IF NEW.ordered_quantity<=0 OR NEW.unit_price<=0 THEN RAISE EXCEPTION 'Ordered quantity and unit price must be positive'; END IF;
  IF TG_OP='UPDATE' AND (NEW.company_id,NEW.purchase_order_id,NEW.line_number) IS DISTINCT FROM
    (OLD.company_id,OLD.purchase_order_id,OLD.line_number)
    THEN RAISE EXCEPTION 'Purchase-order line identity cannot be changed'; END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER purchase_order_line_guard BEFORE INSERT OR UPDATE ON public.purchase_order_lines
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_line();

CREATE OR REPLACE FUNCTION public.recalculate_purchase_order_totals()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE v_po uuid; v_company uuid; v_subtotal numeric(18,2);
BEGIN
  v_po:=COALESCE(NEW.purchase_order_id,OLD.purchase_order_id);
  v_company:=COALESCE(NEW.company_id,OLD.company_id);
  SELECT coalesce(sum(pol.line_total),0) INTO v_subtotal
  FROM public.purchase_order_lines pol
  WHERE pol.purchase_order_id=v_po AND pol.company_id=v_company;
  UPDATE public.purchase_orders
  SET subtotal=v_subtotal,total=v_subtotal+delivery_cost+tax_amount
  WHERE id=v_po AND company_id=v_company;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER purchase_order_line_totals AFTER INSERT OR UPDATE OR DELETE ON public.purchase_order_lines
FOR EACH ROW EXECUTE FUNCTION public.recalculate_purchase_order_totals();

CREATE OR REPLACE FUNCTION public.require_purchase_order_lines_before_approval()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $po_approval$
DECLARE v_line_count integer; v_subtotal numeric(18,2);
BEGIN
  IF NEW.status='approved' AND OLD.status IS DISTINCT FROM 'approved' THEN
    SELECT count(*),coalesce(sum(pol.line_total),0)
    INTO v_line_count,v_subtotal
    FROM public.purchase_order_lines pol
    WHERE pol.purchase_order_id=NEW.id AND pol.company_id=NEW.company_id;
    IF v_line_count=0 THEN RAISE EXCEPTION 'A purchase order cannot be approved without persisted line items'; END IF;
    IF v_subtotal IS DISTINCT FROM NEW.subtotal OR NEW.total IS DISTINCT FROM NEW.subtotal+NEW.delivery_cost+NEW.tax_amount
      THEN RAISE EXCEPTION 'Purchase-order header totals must reconcile to persisted line items before approval'; END IF;
  END IF;
  RETURN NEW;
END; $po_approval$;

CREATE TRIGGER purchase_order_line_approval_guard
BEFORE UPDATE OF status ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.require_purchase_order_lines_before_approval();

CREATE TABLE public.goods_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  purchase_order_id uuid NOT NULL,
  receipt_number text NOT NULL,
  received_on date NOT NULL DEFAULT (now() AT TIME ZONE 'Africa/Addis_Ababa')::date,
  status text NOT NULL DEFAULT 'draft' CHECK(status IN('draft','posted')),
  received_by uuid NOT NULL,
  posted_by uuid,
  posted_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT goods_receipts_po_company_fk FOREIGN KEY(purchase_order_id,company_id)
    REFERENCES public.purchase_orders(id,company_id),
  CONSTRAINT goods_receipts_number_unique UNIQUE(company_id,receipt_number),
  CONSTRAINT goods_receipts_id_company_po_unique UNIQUE(id,company_id,purchase_order_id)
);
CREATE INDEX goods_receipts_company_po_idx ON public.goods_receipts(company_id,purchase_order_id,status);

ALTER TABLE public.goods_receipts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.goods_receipts FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.goods_receipts TO authenticated;
CREATE POLICY "members read goods receipts" ON public.goods_receipts
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=goods_receipts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY "warehouse roles create goods receipts" ON public.goods_receipts
FOR INSERT TO authenticated WITH CHECK(received_by=(SELECT auth.uid()) AND status='draft' AND EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=goods_receipts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations')
));
CREATE POLICY "warehouse roles update draft goods receipts" ON public.goods_receipts
FOR UPDATE TO authenticated USING(status='draft' AND EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=goods_receipts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=goods_receipts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations')
));

CREATE TABLE public.goods_receipt_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  goods_receipt_id uuid NOT NULL,
  purchase_order_id uuid NOT NULL,
  purchase_order_line_id uuid NOT NULL,
  product_id uuid NOT NULL,
  location_id uuid NOT NULL,
  accepted_quantity numeric(18,3) NOT NULL DEFAULT 0 CHECK(accepted_quantity>=0),
  rejected_quantity numeric(18,3) NOT NULL DEFAULT 0 CHECK(rejected_quantity>=0),
  unit_cost numeric(18,2) NOT NULL CHECK(unit_cost>0),
  rejection_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT goods_receipt_lines_receipt_fk FOREIGN KEY(goods_receipt_id,company_id,purchase_order_id)
    REFERENCES public.goods_receipts(id,company_id,purchase_order_id),
  CONSTRAINT goods_receipt_lines_po_line_fk FOREIGN KEY(purchase_order_line_id,company_id,purchase_order_id)
    REFERENCES public.purchase_order_lines(id,company_id,purchase_order_id),
  CONSTRAINT goods_receipt_lines_product_fk FOREIGN KEY(product_id,company_id)
    REFERENCES public.products(id,company_id),
  CONSTRAINT goods_receipt_lines_location_fk FOREIGN KEY(location_id,company_id)
    REFERENCES public.locations(id,company_id),
  CONSTRAINT goods_receipt_lines_idempotency UNIQUE(goods_receipt_id,purchase_order_line_id,location_id),
  CONSTRAINT goods_receipt_lines_nonzero CHECK(accepted_quantity+rejected_quantity>0)
);
CREATE INDEX goods_receipt_lines_company_po_line_idx
  ON public.goods_receipt_lines(company_id,purchase_order_line_id);

ALTER TABLE public.goods_receipt_lines ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.goods_receipt_lines FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.goods_receipt_lines TO authenticated;
CREATE POLICY "members read goods receipt lines" ON public.goods_receipt_lines
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=goods_receipt_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY "warehouse roles insert goods receipt lines" ON public.goods_receipt_lines
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.goods_receipts gr ON gr.id=goods_receipt_lines.goods_receipt_id AND gr.company_id=goods_receipt_lines.company_id
  WHERE m.company_id=goods_receipt_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations') AND gr.status='draft'
));
CREATE POLICY "warehouse roles update goods receipt lines" ON public.goods_receipt_lines
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.goods_receipts gr ON gr.id=goods_receipt_lines.goods_receipt_id AND gr.company_id=goods_receipt_lines.company_id
  WHERE m.company_id=goods_receipt_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations') AND gr.status='draft'
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m JOIN public.goods_receipts gr ON gr.id=goods_receipt_lines.goods_receipt_id AND gr.company_id=goods_receipt_lines.company_id
  WHERE m.company_id=goods_receipt_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','operations') AND gr.status='draft'
));

CREATE OR REPLACE FUNCTION public.guard_goods_receipt_line()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
  v_receipt_status text;
  v_po_status text;
  v_po_line public.purchase_order_lines%ROWTYPE;
  v_location_active boolean;
  v_prior_received numeric(18,3);
  v_current_received numeric(18,3);
BEGIN
  SELECT gr.status INTO v_receipt_status FROM public.goods_receipts gr
  WHERE gr.id=NEW.goods_receipt_id AND gr.company_id=NEW.company_id AND gr.purchase_order_id=NEW.purchase_order_id;
  IF v_receipt_status IS DISTINCT FROM 'draft' THEN RAISE EXCEPTION 'Goods-receipt lines can only be edited while the receipt is draft'; END IF;
  SELECT * INTO v_po_line FROM public.purchase_order_lines pol
  WHERE pol.id=NEW.purchase_order_line_id AND pol.company_id=NEW.company_id AND pol.purchase_order_id=NEW.purchase_order_id;
  IF NOT FOUND OR v_po_line.product_id IS DISTINCT FROM NEW.product_id
    THEN RAISE EXCEPTION 'Receipt line must reference the same product on its purchase order'; END IF;
  SELECT po.status INTO v_po_status FROM public.purchase_orders po
  WHERE po.id=NEW.purchase_order_id AND po.company_id=NEW.company_id;
  IF v_po_status NOT IN('approved','sent','part_received')
    THEN RAISE EXCEPTION 'Goods can only be received against an approved, dispatched or partially received order'; END IF;
  SELECT l.active INTO v_location_active FROM public.locations l
  WHERE l.id=NEW.location_id AND l.company_id=NEW.company_id;
  IF v_location_active IS DISTINCT FROM true THEN RAISE EXCEPTION 'Receipt location must be active in the same company'; END IF;
  IF NEW.accepted_quantity<0 OR NEW.rejected_quantity<0 OR NEW.accepted_quantity+NEW.rejected_quantity<=0
    THEN RAISE EXCEPTION 'Receipt quantities must be non-negative and at least one must be positive'; END IF;
  IF NEW.rejected_quantity>0 AND length(trim(coalesce(NEW.rejection_note,'')))<5
    THEN RAISE EXCEPTION 'Rejected quantities require a documented rejection reason'; END IF;
  NEW.unit_cost:=v_po_line.unit_price;

  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':po-line:'||NEW.purchase_order_line_id::text,0));
  SELECT coalesce(sum(grl.accepted_quantity+grl.rejected_quantity),0) INTO v_prior_received
  FROM public.goods_receipt_lines grl JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id
  WHERE grl.company_id=NEW.company_id AND grl.purchase_order_line_id=NEW.purchase_order_line_id
    AND gr.status='posted' AND gr.id<>NEW.goods_receipt_id;
  SELECT coalesce(sum(grl.accepted_quantity+grl.rejected_quantity),0) INTO v_current_received
  FROM public.goods_receipt_lines grl
  WHERE grl.company_id=NEW.company_id AND grl.goods_receipt_id=NEW.goods_receipt_id
    AND grl.purchase_order_line_id=NEW.purchase_order_line_id
    AND (TG_OP<>'UPDATE' OR grl.id<>OLD.id);
  IF v_prior_received+v_current_received+NEW.accepted_quantity+NEW.rejected_quantity>v_po_line.ordered_quantity
    THEN RAISE EXCEPTION 'Accepted goods would exceed the remaining ordered quantity'; END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER goods_receipt_line_guard BEFORE INSERT OR UPDATE ON public.goods_receipt_lines
FOR EACH ROW EXECUTE FUNCTION public.guard_goods_receipt_line();

CREATE OR REPLACE FUNCTION public.guard_goods_receipt()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
  v_role text;
  v_po_status text;
  v_line record;
  v_prior_received numeric(18,3);
  v_current_received numeric(18,3);
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS NULL OR v_role NOT IN('founder_a','operations')
    THEN RAISE EXCEPTION 'Only Founder A or Operations may manage or post goods receipts'; END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.status<>'draft' OR NEW.received_by<>auth.uid() OR NEW.posted_by IS NOT NULL OR NEW.posted_at IS NOT NULL
      THEN RAISE EXCEPTION 'Goods receipts must be created as draft by the authenticated receiver'; END IF;
  ELSE
    IF OLD.status<>'draft' THEN RAISE EXCEPTION 'Posted goods receipts are immutable'; END IF;
    IF NEW.status='draft' AND (NEW.posted_by IS NOT NULL OR NEW.posted_at IS NOT NULL)
      THEN RAISE EXCEPTION 'Draft receipts cannot carry posting identity or timestamp'; END IF;
    IF NEW.company_id IS DISTINCT FROM OLD.company_id OR NEW.purchase_order_id IS DISTINCT FROM OLD.purchase_order_id
      OR NEW.receipt_number IS DISTINCT FROM OLD.receipt_number OR NEW.received_by IS DISTINCT FROM OLD.received_by
      THEN RAISE EXCEPTION 'Goods receipt identity cannot be changed'; END IF;
    IF NEW.status='posted' THEN
      SELECT po.status INTO v_po_status FROM public.purchase_orders po
      WHERE po.id=NEW.purchase_order_id AND po.company_id=NEW.company_id;
      IF v_po_status NOT IN('approved','sent','part_received')
        THEN RAISE EXCEPTION 'Purchase order is not open for receiving'; END IF;
      IF NOT EXISTS(SELECT 1 FROM public.goods_receipt_lines l WHERE l.goods_receipt_id=NEW.id AND l.company_id=NEW.company_id)
        THEN RAISE EXCEPTION 'A goods receipt must contain at least one line'; END IF;
      FOR v_line IN
        SELECT DISTINCT purchase_order_line_id FROM public.goods_receipt_lines
        WHERE goods_receipt_id=NEW.id AND company_id=NEW.company_id ORDER BY purchase_order_line_id
      LOOP
        PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':po-line:'||v_line.purchase_order_line_id::text,0));
        SELECT coalesce(sum(grl.accepted_quantity+grl.rejected_quantity),0) INTO v_prior_received
        FROM public.goods_receipt_lines grl JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id
        WHERE grl.company_id=NEW.company_id AND grl.purchase_order_line_id=v_line.purchase_order_line_id
          AND gr.status='posted' AND gr.id<>NEW.id;
        SELECT coalesce(sum(grl.accepted_quantity+grl.rejected_quantity),0) INTO v_current_received
        FROM public.goods_receipt_lines grl
        WHERE grl.company_id=NEW.company_id AND grl.goods_receipt_id=NEW.id
          AND grl.purchase_order_line_id=v_line.purchase_order_line_id;
        IF v_prior_received+v_current_received>
          (SELECT pol.ordered_quantity FROM public.purchase_order_lines pol WHERE pol.id=v_line.purchase_order_line_id)
          THEN RAISE EXCEPTION 'Posting this receipt would over-receive a purchase-order line'; END IF;
      END LOOP;
      NEW.posted_by:=auth.uid();
      NEW.posted_at:=now();
    ELSIF NEW.status<>'draft' THEN RAISE EXCEPTION 'Invalid goods-receipt status transition'; END IF;
  END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER goods_receipt_guard BEFORE INSERT OR UPDATE ON public.goods_receipts
FOR EACH ROW EXECUTE FUNCTION public.guard_goods_receipt();

ALTER TABLE public.inventory_movements ADD COLUMN source_line_id uuid;
ALTER TABLE public.inventory_movements
  ADD CONSTRAINT inventory_movements_goods_receipt_line_fk
  FOREIGN KEY(source_line_id) REFERENCES public.goods_receipt_lines(id);
CREATE UNIQUE INDEX inventory_movements_goods_receipt_line_uidx
ON public.inventory_movements(reference_id,source_line_id)
WHERE reference_type='goods_receipt' AND source_line_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.post_goods_receipt_inventory()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE v_line record; v_po_status text;
BEGIN
  IF OLD.status='draft' AND NEW.status='posted' THEN
    FOR v_line IN
      SELECT grl.*,pol.unit_price,gr.receipt_number
      FROM public.goods_receipt_lines grl
      JOIN public.purchase_order_lines pol ON pol.id=grl.purchase_order_line_id AND pol.company_id=grl.company_id
      JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id
      WHERE grl.goods_receipt_id=NEW.id AND grl.company_id=NEW.company_id
      ORDER BY grl.purchase_order_line_id,grl.location_id
    LOOP
      IF v_line.accepted_quantity>0 THEN
        INSERT INTO public.inventory_movements(
          company_id,product_id,location_id,movement_type,quantity_delta,unit_cost,
          reference_type,reference_id,source_line_id,reason,recorded_by
        ) VALUES (
          NEW.company_id,v_line.product_id,v_line.location_id,'receipt',v_line.accepted_quantity,
          v_line.unit_cost,'goods_receipt',NEW.id,v_line.id,
          'Goods receipt '||NEW.receipt_number,NEW.posted_by
        );
      END IF;
    END LOOP;

    UPDATE public.purchase_orders po
    SET status=CASE WHEN EXISTS(
      SELECT 1 FROM public.purchase_order_lines pol
      LEFT JOIN (
        SELECT grl.purchase_order_line_id,sum(grl.accepted_quantity+grl.rejected_quantity) AS received
        FROM public.goods_receipt_lines grl JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id
        WHERE gr.company_id=NEW.company_id AND gr.purchase_order_id=NEW.purchase_order_id AND gr.status='posted'
        GROUP BY grl.purchase_order_line_id
      ) received ON received.purchase_order_line_id=pol.id
      WHERE pol.purchase_order_id=NEW.purchase_order_id AND pol.company_id=NEW.company_id
        AND coalesce(received.received,0)<pol.ordered_quantity
    ) THEN 'part_received' ELSE 'received' END
    WHERE po.id=NEW.purchase_order_id AND po.company_id=NEW.company_id;
  END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER goods_receipt_inventory_posting
AFTER UPDATE OF status ON public.goods_receipts
FOR EACH ROW EXECUTE FUNCTION public.post_goods_receipt_inventory();

-- All new transaction evidence is captured by the immutable audit ledger.
CREATE TRIGGER purchase_order_lines_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.purchase_order_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER goods_receipts_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.goods_receipts
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER goods_receipt_lines_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.goods_receipt_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
