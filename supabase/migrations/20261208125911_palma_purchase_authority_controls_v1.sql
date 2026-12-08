-- Applied as Supabase migration palma_purchase_authority_controls_v1.
-- Conservative supplier-month anti-splitting proxy until purchase-order line items exist.
CREATE UNIQUE INDEX IF NOT EXISTS purchase_orders_one_po_per_request_idx
ON public.purchase_orders(company_id,request_id) WHERE request_id IS NOT NULL;

DROP POLICY IF EXISTS "authorized roles insert purchase_orders" ON public.purchase_orders;
CREATE POLICY "procurement roles insert purchase orders" ON public.purchase_orders FOR INSERT TO authenticated
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_orders.company_id
 AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')));

DROP POLICY IF EXISTS "authorized roles update purchase_orders" ON public.purchase_orders;
CREATE POLICY "procurement roles update purchase orders" ON public.purchase_orders FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_orders.company_id
 AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_orders.company_id
 AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')));

CREATE OR REPLACE FUNCTION public.guard_purchase_order_authority()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
 actor_role text; request_status text; request_company uuid; request_currency char(3);
 request_estimate numeric; month_start timestamptz; month_total numeric(18,2);
 supplier_month_total numeric(18,2);
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Purchase orders must be created or changed by an authenticated company member'; END IF;
 SELECT m.role INTO actor_role FROM public.company_memberships m
 WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
 IF actor_role IS NULL OR actor_role NOT IN('founder_a','founder_b','finance','operations')
  THEN RAISE EXCEPTION 'User is not authorised to manage purchase orders'; END IF;

 IF TG_OP='INSERT' THEN
  IF NEW.status NOT IN('draft','pending_approval') OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL
   THEN RAISE EXCEPTION 'Purchase orders must be created as draft or pending approval'; END IF;
 ELSE
  IF OLD.status IN('received','cancelled') THEN RAISE EXCEPTION 'Received or cancelled purchase orders are immutable'; END IF;
  IF OLD.status IN('approved','sent','part_received') AND
   (NEW.supplier_id,NEW.request_id,NEW.order_date,NEW.currency,NEW.subtotal,NEW.delivery_cost,NEW.tax_amount,NEW.total)
   IS DISTINCT FROM
   (OLD.supplier_id,OLD.request_id,OLD.order_date,OLD.currency,OLD.subtotal,OLD.delivery_cost,OLD.tax_amount,OLD.total)
   THEN RAISE EXCEPTION 'Commercial terms cannot be changed after purchase-order approval; create a new request'; END IF;
  IF NEW.status='approved' AND OLD.status IN('draft','pending_approval') THEN
   IF NEW.approved_by IS NOT NULL AND NEW.approved_by<>auth.uid() THEN RAISE EXCEPTION 'approved_by must match authenticated approver'; END IF;
   NEW.approved_by:=auth.uid(); NEW.approved_at:=now();
  ELSIF NEW.status IN('sent','part_received','received','cancelled') THEN
   IF OLD.status NOT IN('approved','sent','part_received') THEN RAISE EXCEPTION 'Purchase order must be approved before dispatch, receipt or cancellation'; END IF;
   IF NEW.approved_by IS DISTINCT FROM OLD.approved_by OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
    THEN RAISE EXCEPTION 'Approval identity and timestamp are immutable'; END IF;
  ELSIF NEW.status NOT IN('draft','pending_approval','approved') THEN RAISE EXCEPTION 'Invalid purchase-order status transition';
  END IF;
 END IF;

 IF NEW.total<=0 OR NEW.subtotal<0 OR NEW.delivery_cost<0 OR NEW.tax_amount<0
  THEN RAISE EXCEPTION 'Purchase-order amounts must be valid and total must be positive'; END IF;
 IF NEW.request_id IS NULL THEN RAISE EXCEPTION 'A purchase order requires an approved purchase request'; END IF;
 SELECT pr.status,pr.company_id,pr.currency,pr.estimated_total
 INTO request_status,request_company,request_currency,request_estimate
 FROM public.purchase_requests pr WHERE pr.id=NEW.request_id;
 IF request_status IS DISTINCT FROM 'approved' OR request_company IS DISTINCT FROM NEW.company_id
  OR request_currency IS DISTINCT FROM NEW.currency OR request_estimate IS NULL OR NEW.total>request_estimate
  THEN RAISE EXCEPTION 'Purchase order must match an approved same-company request and remain within its approved estimate'; END IF;

 IF NEW.status='approved' AND (TG_OP='INSERT' OR OLD.status<>'approved') THEN
  IF actor_role='founder_b' THEN
   IF NEW.currency<>'ETB' OR NEW.total>2000
    THEN RAISE EXCEPTION 'Founder B delegated authority is limited to ETB 2,000 per transaction; Founder A approval is required'; END IF;
   month_start:=date_trunc('month',now());
   PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':'||auth.uid()::text||':'||month_start::date::text,0));
   SELECT coalesce(sum(po.total),0) INTO month_total FROM public.purchase_orders po
   WHERE po.company_id=NEW.company_id AND po.approved_by=auth.uid()
    AND po.approved_at>=month_start AND po.approved_at<month_start+interval '1 month'
    AND (TG_OP='INSERT' OR po.id<>NEW.id);
   IF month_total+NEW.total>10000 THEN RAISE EXCEPTION 'Founder B monthly delegated purchasing cap of ETB 10,000 would be exceeded'; END IF;
   SELECT coalesce(sum(po.total),0) INTO supplier_month_total FROM public.purchase_orders po
   WHERE po.company_id=NEW.company_id AND po.supplier_id=NEW.supplier_id AND po.approved_by=auth.uid()
    AND po.approved_at>=month_start AND po.approved_at<month_start+interval '1 month'
    AND (TG_OP='INSERT' OR po.id<>NEW.id);
   IF supplier_month_total+NEW.total>2000
    THEN RAISE EXCEPTION 'Conservative anti-splitting control: Founder B supplier-month aggregate exceeds ETB 2,000; Founder A approval is required'; END IF;
  ELSIF actor_role<>'founder_a' THEN RAISE EXCEPTION 'Only Founder A or Founder B may approve a purchase order';
  END IF;
 END IF;
 RETURN NEW;
END; $$;

CREATE TRIGGER purchase_order_authority_guard BEFORE INSERT OR UPDATE ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_authority();
