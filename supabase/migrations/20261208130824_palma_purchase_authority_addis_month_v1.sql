-- Applied as Supabase migration palma_purchase_authority_addis_month_v1.
-- Use the company's Africa/Addis_Ababa calendar month for delegated authority.
CREATE INDEX IF NOT EXISTS purchase_orders_authority_month_idx
ON public.purchase_orders(company_id, approved_by, approved_at)
INCLUDE (total, supplier_id)
WHERE approved_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS purchase_orders_supplier_month_idx
ON public.purchase_orders(company_id, supplier_id, approved_by, approved_at)
INCLUDE (total)
WHERE approved_by IS NOT NULL;

CREATE OR REPLACE FUNCTION public.guard_purchase_order_authority()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
 actor_role text; request_status text; request_company uuid; request_currency char(3);
 request_estimate numeric; local_month timestamp; month_start timestamptz; month_end timestamptz;
 month_total numeric(18,2); supplier_month_total numeric(18,2);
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
   IF NEW.currency<>'ETB' OR NEW.total>2000 THEN RAISE EXCEPTION 'Founder B delegated authority is limited to ETB 2,000 per transaction; Founder A approval is required'; END IF;
   local_month:=date_trunc('month',now() AT TIME ZONE 'Africa/Addis_Ababa');
   month_start:=local_month AT TIME ZONE 'Africa/Addis_Ababa';
   month_end:=(local_month+interval '1 month') AT TIME ZONE 'Africa/Addis_Ababa';
   PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':'||auth.uid()::text||':'||local_month::date::text,0));
   SELECT coalesce(sum(po.total),0) INTO month_total FROM public.purchase_orders po
   WHERE po.company_id=NEW.company_id AND po.approved_by=auth.uid()
    AND po.approved_at>=month_start AND po.approved_at<month_end
    AND (TG_OP='INSERT' OR po.id<>NEW.id);
   IF month_total+NEW.total>10000 THEN RAISE EXCEPTION 'Founder B monthly delegated purchasing cap of ETB 10,000 would be exceeded'; END IF;
   SELECT coalesce(sum(po.total),0) INTO supplier_month_total FROM public.purchase_orders po
   WHERE po.company_id=NEW.company_id AND po.supplier_id=NEW.supplier_id AND po.approved_by=auth.uid()
    AND po.approved_at>=month_start AND po.approved_at<month_end
    AND (TG_OP='INSERT' OR po.id<>NEW.id);
   IF supplier_month_total+NEW.total>2000
    THEN RAISE EXCEPTION 'Conservative anti-splitting control: Founder B supplier-month aggregate exceeds ETB 2,000; Founder A approval is required'; END IF;
  ELSIF actor_role<>'founder_a' THEN RAISE EXCEPTION 'Only Founder A or Founder B may approve a purchase order';
  END IF;
 END IF;
 RETURN NEW;
END; $$;
