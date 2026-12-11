-- Initiative-level purchasing authority envelopes.
-- Founder A defines the business initiative and its ceiling; all related purchase
-- requests and orders must use that same envelope. Founder B cannot create envelopes.

CREATE TABLE IF NOT EXISTS public.purchase_authority_envelopes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  initiative_key text NOT NULL,
  initiative_name text NOT NULL,
  scope_description text NOT NULL,
  currency char(3) NOT NULL DEFAULT 'ETB',
  approved_budget numeric(18,2) NOT NULL,
  status text NOT NULL DEFAULT 'active',
  valid_from date NOT NULL DEFAULT (now() AT TIME ZONE 'Africa/Addis_Ababa')::date,
  valid_until date,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT purchase_authority_envelopes_key_format CHECK (initiative_key ~ '^[a-z0-9][a-z0-9_-]{2,79}$'),
  CONSTRAINT purchase_authority_envelopes_budget_positive CHECK (approved_budget > 0),
  CONSTRAINT purchase_authority_envelopes_currency_etb CHECK (currency = 'ETB'),
  CONSTRAINT purchase_authority_envelopes_status CHECK (status IN ('active','closed','cancelled')),
  CONSTRAINT purchase_authority_envelopes_dates CHECK (valid_until IS NULL OR valid_until >= valid_from),
  CONSTRAINT purchase_authority_envelopes_company_key_unique UNIQUE(company_id, initiative_key),
  CONSTRAINT purchase_authority_envelopes_id_company_unique UNIQUE(id, company_id)
);

DROP TRIGGER IF EXISTS purchase_authority_envelopes_audit_event ON public.purchase_authority_envelopes;
CREATE TRIGGER purchase_authority_envelopes_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.purchase_authority_envelopes
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

ALTER TABLE public.purchase_requests
  ADD COLUMN IF NOT EXISTS authority_envelope_id uuid;
ALTER TABLE public.purchase_orders
  ADD COLUMN IF NOT EXISTS authority_envelope_id uuid;

ALTER TABLE public.purchase_requests
  ADD CONSTRAINT purchase_requests_authority_envelope_fk
  FOREIGN KEY (authority_envelope_id, company_id)
  REFERENCES public.purchase_authority_envelopes(id, company_id);
ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_authority_envelope_fk
  FOREIGN KEY (authority_envelope_id, company_id)
  REFERENCES public.purchase_authority_envelopes(id, company_id);

CREATE INDEX IF NOT EXISTS purchase_requests_authority_envelope_idx
  ON public.purchase_requests(company_id, authority_envelope_id, status);
-- Cancelled commitments remain in the authority ledger and therefore stay indexed.
CREATE INDEX IF NOT EXISTS purchase_orders_authority_envelope_idx
  ON public.purchase_orders(company_id, authority_envelope_id, status);

ALTER TABLE public.purchase_authority_envelopes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.purchase_authority_envelopes FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.purchase_authority_envelopes TO authenticated;

DROP POLICY IF EXISTS "members read purchase authority envelopes" ON public.purchase_authority_envelopes;
CREATE POLICY "members read purchase authority envelopes"
ON public.purchase_authority_envelopes FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_envelopes.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

DROP POLICY IF EXISTS "founder_a create purchase authority envelopes" ON public.purchase_authority_envelopes;
CREATE POLICY "founder_a create purchase authority envelopes"
ON public.purchase_authority_envelopes FOR INSERT TO authenticated
WITH CHECK (created_by=(SELECT auth.uid()) AND EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_envelopes.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
));

DROP POLICY IF EXISTS "founder_a update purchase authority envelopes" ON public.purchase_authority_envelopes;
CREATE POLICY "founder_a update purchase authority envelopes"
ON public.purchase_authority_envelopes FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_envelopes.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_envelopes.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
));

CREATE OR REPLACE FUNCTION public.guard_purchase_authority_envelope()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE v_role text;
BEGIN
  SELECT m.role INTO v_role
  FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active
  LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS DISTINCT FROM 'founder_a'
    THEN RAISE EXCEPTION 'Only Founder A may establish or administer purchasing authority envelopes'; END IF;

  IF TG_OP='INSERT' THEN
    NEW.created_by:=auth.uid();
    NEW.updated_at:=now();
  ELSE
    IF NEW.company_id IS DISTINCT FROM OLD.company_id
      OR NEW.initiative_key IS DISTINCT FROM OLD.initiative_key
      OR NEW.initiative_name IS DISTINCT FROM OLD.initiative_name
      OR NEW.scope_description IS DISTINCT FROM OLD.scope_description
      OR NEW.currency IS DISTINCT FROM OLD.currency
      OR NEW.approved_budget IS DISTINCT FROM OLD.approved_budget
      OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
      OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
      OR NEW.created_by IS DISTINCT FROM OLD.created_by
      THEN RAISE EXCEPTION 'Initiative identity, scope, budget and dates are immutable; close and establish a new approved envelope'; END IF;
    IF OLD.status<>'active' THEN RAISE EXCEPTION 'Closed or cancelled authority envelopes are immutable'; END IF;
    IF NEW.status NOT IN ('active','closed','cancelled') THEN RAISE EXCEPTION 'Invalid authority envelope status'; END IF;
    NEW.updated_at:=now();
  END IF;
  IF length(trim(NEW.initiative_name))<3 OR length(trim(NEW.scope_description))<10
    THEN RAISE EXCEPTION 'Initiative name and scope description must be meaningful'; END IF;
  RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS purchase_authority_envelope_guard ON public.purchase_authority_envelopes;
CREATE TRIGGER purchase_authority_envelope_guard
BEFORE INSERT OR UPDATE ON public.purchase_authority_envelopes
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_authority_envelope();

CREATE OR REPLACE FUNCTION public.guard_purchase_request_authority_envelope()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE e public.purchase_authority_envelopes%ROWTYPE;
BEGIN
  IF NEW.authority_envelope_id IS NULL THEN
    RAISE EXCEPTION 'A purchase request must be assigned to a Founder A-approved initiative envelope';
  END IF;
  SELECT * INTO e FROM public.purchase_authority_envelopes
  WHERE id=NEW.authority_envelope_id AND company_id=NEW.company_id;
  IF NOT FOUND OR e.status<>'active' OR e.currency<>NEW.currency
    THEN RAISE EXCEPTION 'Purchase request must reference an active same-company ETB authority envelope'; END IF;
  IF NEW.estimated_total<=0 OR NEW.estimated_total>e.approved_budget
    THEN RAISE EXCEPTION 'Purchase request estimate must be positive and within the initiative envelope budget'; END IF;
  IF TG_OP='UPDATE' AND NEW.authority_envelope_id IS DISTINCT FROM OLD.authority_envelope_id
    THEN RAISE EXCEPTION 'A purchase request cannot be moved between initiative envelopes'; END IF;
  RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS purchase_request_authority_envelope_guard ON public.purchase_requests;
CREATE TRIGGER purchase_request_authority_envelope_guard
BEFORE INSERT OR UPDATE ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_request_authority_envelope();

CREATE OR REPLACE FUNCTION public.guard_purchase_order_authority()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
  actor_role text;
  request_status text;
  request_company uuid;
  request_currency char(3);
  request_estimate numeric;
  request_envelope uuid;
  e public.purchase_authority_envelopes%ROWTYPE;
  local_month timestamp;
  month_start timestamptz;
  month_end timestamptz;
  month_total numeric(18,2);
  initiative_total numeric(18,2);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Purchase orders require an authenticated company member'; END IF;
  SELECT m.role INTO actor_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF actor_role IS NULL OR actor_role NOT IN ('founder_a','founder_b','finance','operations')
    THEN RAISE EXCEPTION 'User is not authorised to manage purchase orders'; END IF;

  IF TG_OP='INSERT' THEN
    IF NEW.status NOT IN ('draft','pending_approval') OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL
      THEN RAISE EXCEPTION 'Purchase orders must be created as draft or pending approval'; END IF;
  ELSE
    IF OLD.status IN ('received','cancelled') THEN RAISE EXCEPTION 'Received or cancelled purchase orders are immutable'; END IF;
    IF OLD.status IN ('approved','sent','part_received') AND
      (NEW.supplier_id,NEW.request_id,NEW.order_date,NEW.currency,NEW.subtotal,NEW.delivery_cost,NEW.tax_amount,NEW.total,NEW.authority_envelope_id)
      IS DISTINCT FROM
      (OLD.supplier_id,OLD.request_id,OLD.order_date,OLD.currency,OLD.subtotal,OLD.delivery_cost,OLD.tax_amount,OLD.total,OLD.authority_envelope_id)
      THEN RAISE EXCEPTION 'Commercial terms and initiative assignment cannot change after approval'; END IF;
    IF NEW.status='approved' AND OLD.status IN ('draft','pending_approval') THEN
      IF NEW.approved_by IS NOT NULL AND NEW.approved_by<>auth.uid()
        THEN RAISE EXCEPTION 'Approver identity must match authenticated user'; END IF;
      NEW.approved_by:=auth.uid();
      NEW.approved_at:=now();
    ELSIF NEW.status IN ('sent','part_received','received','cancelled') THEN
      IF OLD.status NOT IN ('approved','sent','part_received')
        THEN RAISE EXCEPTION 'Purchase order must be approved before dispatch, receipt or cancellation'; END IF;
      IF NEW.approved_by IS DISTINCT FROM OLD.approved_by OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
        THEN RAISE EXCEPTION 'Approval identity and timestamp are immutable'; END IF;
    ELSIF NEW.status NOT IN ('draft','pending_approval','approved')
      THEN RAISE EXCEPTION 'Invalid purchase-order status transition'; END IF;
  END IF;

  IF NEW.total<=0 OR NEW.subtotal<0 OR NEW.delivery_cost<0 OR NEW.tax_amount<0
    THEN RAISE EXCEPTION 'Purchase-order amounts must be valid and total must be positive'; END IF;
  IF NEW.request_id IS NULL OR NEW.authority_envelope_id IS NULL
    THEN RAISE EXCEPTION 'A purchase order requires an approved request and authority envelope'; END IF;

  SELECT pr.status,pr.company_id,pr.currency,pr.estimated_total,pr.authority_envelope_id
  INTO request_status,request_company,request_currency,request_estimate,request_envelope
  FROM public.purchase_requests pr WHERE pr.id=NEW.request_id;
  IF request_status IS DISTINCT FROM 'approved' OR request_company IS DISTINCT FROM NEW.company_id
    OR request_currency IS DISTINCT FROM NEW.currency OR request_estimate IS NULL
    OR NEW.total>request_estimate OR request_envelope IS DISTINCT FROM NEW.authority_envelope_id
    THEN RAISE EXCEPTION 'Purchase order must match an approved same-company request, estimate and initiative envelope'; END IF;

  SELECT * INTO e FROM public.purchase_authority_envelopes
  WHERE id=NEW.authority_envelope_id AND company_id=NEW.company_id;
  IF NOT FOUND OR e.status<>'active' OR e.currency<>NEW.currency
    OR e.valid_from>(now() AT TIME ZONE 'Africa/Addis_Ababa')::date
    OR (e.valid_until IS NOT NULL AND e.valid_until<(now() AT TIME ZONE 'Africa/Addis_Ababa')::date)
    THEN RAISE EXCEPTION 'Purchase order requires an active, in-date authority envelope'; END IF;

  IF NEW.status='approved' AND (TG_OP='INSERT' OR OLD.status<>'approved') THEN
    local_month:=date_trunc('month',now() AT TIME ZONE 'Africa/Addis_Ababa');
    month_start:=local_month AT TIME ZONE 'Africa/Addis_Ababa';
    month_end:=(local_month+interval '1 month') AT TIME ZONE 'Africa/Addis_Ababa';
    PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':'||auth.uid()::text||':'||local_month::date::text,0));

    PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':initiative:'||NEW.authority_envelope_id::text,0));
    SELECT coalesce(sum(po.total),0) INTO initiative_total FROM public.purchase_orders po
    WHERE po.company_id=NEW.company_id AND po.authority_envelope_id=NEW.authority_envelope_id
      AND po.status IN ('approved','sent','part_received','received','cancelled')
      AND (TG_OP='INSERT' OR po.id<>NEW.id);
    IF initiative_total+NEW.total>e.approved_budget
      THEN RAISE EXCEPTION 'Initiative commitments would exceed the Founder A-approved envelope budget'; END IF;

    IF actor_role='founder_b' THEN
      IF NEW.currency<>'ETB' OR NEW.total>2000
        THEN RAISE EXCEPTION 'Founder B delegated authority is limited to ETB 2,000 per transaction; Founder A approval is required'; END IF;
      IF initiative_total+NEW.total>2000
        THEN RAISE EXCEPTION 'Related purchases in this initiative aggregate above ETB 2,000; Founder A approval is required'; END IF;

      SELECT coalesce(sum(po.total),0) INTO month_total FROM public.purchase_orders po
      WHERE po.company_id=NEW.company_id AND po.approved_by=auth.uid()
        AND po.approved_at>=month_start AND po.approved_at<month_end
        AND po.status IN ('approved','sent','part_received','received','cancelled')
        AND (TG_OP='INSERT' OR po.id<>NEW.id);
      IF month_total+NEW.total>10000
        THEN RAISE EXCEPTION 'Founder B monthly delegated purchasing cap of ETB 10,000 would be exceeded'; END IF;

    ELSIF actor_role<>'founder_a' THEN
      RAISE EXCEPTION 'Only Founder A or Founder B may approve a purchase order';
    END IF;
  END IF;
  RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS purchase_order_authority_guard ON public.purchase_orders;
CREATE TRIGGER purchase_order_authority_guard
BEFORE INSERT OR UPDATE ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_authority();

-- Historical requests/orders remain readable; the trigger requires envelopes for all new writes.


-- A committed request or purchase order is a durable control record. Cancellation
-- is an audited status transition; deletion must never erase its authority history.
CREATE OR REPLACE FUNCTION public.prevent_committed_procurement_delete()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
BEGIN
  IF OLD.status <> 'draft' THEN
    RAISE EXCEPTION 'Committed procurement history cannot be deleted; use an audited cancellation or reversal';
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS purchase_request_prevent_committed_delete ON public.purchase_requests;
CREATE TRIGGER purchase_request_prevent_committed_delete
BEFORE DELETE ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.prevent_committed_procurement_delete();

DROP TRIGGER IF EXISTS purchase_order_prevent_committed_delete ON public.purchase_orders;
CREATE TRIGGER purchase_order_prevent_committed_delete
BEFORE DELETE ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.prevent_committed_procurement_delete();
