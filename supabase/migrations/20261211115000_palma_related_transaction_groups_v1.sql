-- Related-transaction groups make delegated purchasing limits precise:
-- Founder B is limited to ETB 2,000 per grouped commitment and ETB 10,000/month,
-- not ETB 2,000 for every unrelated purchase inside an entire initiative.

CREATE TABLE public.purchase_commitment_groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  authority_envelope_id uuid NOT NULL,
  group_key text NOT NULL,
  purpose text NOT NULL,
  approved_budget numeric(18,2) NOT NULL CHECK(approved_budget>0),
  currency char(3) NOT NULL DEFAULT 'ETB' CHECK(currency='ETB'),
  status text NOT NULL DEFAULT 'active' CHECK(status IN('active','closed','cancelled')),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT purchase_commitment_groups_key_format CHECK(group_key ~ '^[a-z0-9][a-z0-9_-]{2,79}$'),
  CONSTRAINT purchase_commitment_groups_purpose_length CHECK(length(trim(purpose)) BETWEEN 8 AND 500),
  CONSTRAINT purchase_commitment_groups_envelope_fk FOREIGN KEY(authority_envelope_id,company_id)
    REFERENCES public.purchase_authority_envelopes(id,company_id),
  CONSTRAINT purchase_commitment_groups_key_unique UNIQUE(company_id,group_key),
  CONSTRAINT purchase_commitment_groups_scope_unique UNIQUE(id,company_id,authority_envelope_id)
);
CREATE INDEX purchase_commitment_groups_envelope_idx
  ON public.purchase_commitment_groups(company_id,authority_envelope_id,status);

ALTER TABLE public.purchase_requests ADD COLUMN commitment_group_id uuid;
ALTER TABLE public.purchase_orders ADD COLUMN commitment_group_id uuid;
ALTER TABLE public.purchase_requests
  ADD CONSTRAINT purchase_requests_commitment_group_fk
  FOREIGN KEY(commitment_group_id,company_id,authority_envelope_id)
  REFERENCES public.purchase_commitment_groups(id,company_id,authority_envelope_id);
ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_commitment_group_fk
  FOREIGN KEY(commitment_group_id,company_id,authority_envelope_id)
  REFERENCES public.purchase_commitment_groups(id,company_id,authority_envelope_id);

ALTER TABLE public.purchase_commitment_groups ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.purchase_commitment_groups FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.purchase_commitment_groups TO authenticated;
CREATE POLICY purchase_commitment_groups_member_read ON public.purchase_commitment_groups
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_commitment_groups.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY purchase_commitment_groups_founder_a_insert ON public.purchase_commitment_groups
FOR INSERT TO authenticated WITH CHECK(created_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_commitment_groups.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
));
CREATE POLICY purchase_commitment_groups_founder_a_update ON public.purchase_commitment_groups
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_commitment_groups.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_commitment_groups.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
));

CREATE OR REPLACE FUNCTION public.guard_purchase_commitment_group()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE v_role text; v_envelope public.purchase_authority_envelopes%ROWTYPE;
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS DISTINCT FROM 'founder_a'
    THEN RAISE EXCEPTION 'Only Founder A may establish or administer related-transaction groups'; END IF;
  SELECT * INTO v_envelope FROM public.purchase_authority_envelopes e
  WHERE e.id=NEW.authority_envelope_id AND e.company_id=NEW.company_id;
  IF NOT FOUND OR v_envelope.status<>'active' OR v_envelope.currency<>'ETB'
    THEN RAISE EXCEPTION 'Related-transaction group requires an active same-company initiative envelope'; END IF;
  IF NEW.approved_budget<=0 OR NEW.approved_budget>v_envelope.approved_budget
    THEN RAISE EXCEPTION 'Related-transaction group budget must be within the initiative envelope'; END IF;
  IF TG_OP='INSERT' THEN
    NEW.created_by:=auth.uid();
  ELSE
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.company_id IS DISTINCT FROM OLD.company_id
      OR NEW.authority_envelope_id IS DISTINCT FROM OLD.authority_envelope_id
      OR NEW.group_key IS DISTINCT FROM OLD.group_key OR NEW.purpose IS DISTINCT FROM OLD.purpose
      OR NEW.approved_budget IS DISTINCT FROM OLD.approved_budget OR NEW.currency IS DISTINCT FROM OLD.currency
      OR NEW.created_by IS DISTINCT FROM OLD.created_by
      THEN RAISE EXCEPTION 'Related-transaction group identity and budget are immutable'; END IF;
    IF OLD.status<>'active' THEN RAISE EXCEPTION 'Closed or cancelled related-transaction groups are immutable'; END IF;
  END IF;
  NEW.group_key:=lower(trim(NEW.group_key));
  NEW.purpose:=trim(NEW.purpose);
  NEW.updated_at:=now();
  RETURN NEW;
END; $$;
CREATE TRIGGER purchase_commitment_group_guard
BEFORE INSERT OR UPDATE ON public.purchase_commitment_groups
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_commitment_group();
CREATE TRIGGER purchase_commitment_groups_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.purchase_commitment_groups
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE OR REPLACE FUNCTION public.guard_purchase_request_authority_envelope()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
  e public.purchase_authority_envelopes%ROWTYPE;
  g public.purchase_commitment_groups%ROWTYPE;
  v_role text;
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
  IF NEW.commitment_group_id IS NOT NULL THEN
    SELECT * INTO g FROM public.purchase_commitment_groups
    WHERE id=NEW.commitment_group_id AND company_id=NEW.company_id
      AND authority_envelope_id=NEW.authority_envelope_id;
    IF NOT FOUND OR g.status<>'active' OR NEW.estimated_total>g.approved_budget
      THEN RAISE EXCEPTION 'Purchase request must fit its active same-company related-transaction group budget'; END IF;
  END IF;
  IF TG_OP='INSERT' AND NEW.commitment_group_id IS NOT NULL THEN
    SELECT m.role INTO v_role FROM public.company_memberships m
    WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
    IF v_role IS DISTINCT FROM 'founder_a'
      THEN RAISE EXCEPTION 'Only Founder A may assign a request to a related-transaction group'; END IF;
  ELSIF TG_OP='UPDATE' AND NEW.commitment_group_id IS DISTINCT FROM OLD.commitment_group_id THEN
    SELECT m.role INTO v_role FROM public.company_memberships m
    WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
    IF v_role IS DISTINCT FROM 'founder_a'
      THEN RAISE EXCEPTION 'Only Founder A may assign or change a related-transaction group'; END IF;
  END IF;
  IF TG_OP='UPDATE' AND NEW.authority_envelope_id IS DISTINCT FROM OLD.authority_envelope_id
    THEN RAISE EXCEPTION 'A purchase request cannot be moved between initiative envelopes'; END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.guard_purchase_order_authority()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE
  actor_role text;
  request_status text;
  request_company uuid;
  request_currency char(3);
  request_estimate numeric;
  request_envelope uuid;
  request_group uuid;
  e public.purchase_authority_envelopes%ROWTYPE;
  g public.purchase_commitment_groups%ROWTYPE;
  local_month timestamp;
  month_start timestamptz;
  month_end timestamptz;
  month_total numeric(18,2);
  initiative_total numeric(18,2);
  group_total numeric(18,2);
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
      (NEW.supplier_id,NEW.request_id,NEW.order_date,NEW.currency,NEW.subtotal,NEW.delivery_cost,NEW.tax_amount,NEW.total,NEW.authority_envelope_id,NEW.commitment_group_id)
      IS DISTINCT FROM
      (OLD.supplier_id,OLD.request_id,OLD.order_date,OLD.currency,OLD.subtotal,OLD.delivery_cost,OLD.tax_amount,OLD.total,OLD.authority_envelope_id,OLD.commitment_group_id)
      THEN RAISE EXCEPTION 'Commercial terms, initiative and related-transaction assignment cannot change after approval'; END IF;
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

  SELECT pr.status,pr.company_id,pr.currency,pr.estimated_total,pr.authority_envelope_id,pr.commitment_group_id
  INTO request_status,request_company,request_currency,request_estimate,request_envelope,request_group
  FROM public.purchase_requests pr WHERE pr.id=NEW.request_id;
  IF request_status IS DISTINCT FROM 'approved' OR request_company IS DISTINCT FROM NEW.company_id
    OR request_currency IS DISTINCT FROM NEW.currency OR request_estimate IS NULL
    OR NEW.total>request_estimate OR request_envelope IS DISTINCT FROM NEW.authority_envelope_id
    OR request_group IS DISTINCT FROM NEW.commitment_group_id
    THEN RAISE EXCEPTION 'Purchase order must match an approved same-company request, estimate, initiative and related-transaction group'; END IF;

  SELECT * INTO e FROM public.purchase_authority_envelopes
  WHERE id=NEW.authority_envelope_id AND company_id=NEW.company_id;
  IF NOT FOUND OR e.status<>'active' OR e.currency<>NEW.currency
    OR e.valid_from>(now() AT TIME ZONE 'Africa/Addis_Ababa')::date
    OR (e.valid_until IS NOT NULL AND e.valid_until<(now() AT TIME ZONE 'Africa/Addis_Ababa')::date)
    THEN RAISE EXCEPTION 'Purchase order requires an active, in-date authority envelope'; END IF;

  IF NEW.commitment_group_id IS NOT NULL THEN
    SELECT * INTO g FROM public.purchase_commitment_groups
    WHERE id=NEW.commitment_group_id AND company_id=NEW.company_id
      AND authority_envelope_id=NEW.authority_envelope_id;
    IF NOT FOUND OR g.status<>'active' OR NEW.total>g.approved_budget
      THEN RAISE EXCEPTION 'Purchase order exceeds or does not match its active related-transaction group'; END IF;
  END IF;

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

    IF NEW.commitment_group_id IS NOT NULL THEN
      PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':commitment-group:'||NEW.commitment_group_id::text,0));
      SELECT coalesce(sum(po.total),0) INTO group_total FROM public.purchase_orders po
      WHERE po.company_id=NEW.company_id AND po.commitment_group_id=NEW.commitment_group_id
        AND po.status IN ('approved','sent','part_received','received','cancelled')
        AND (TG_OP='INSERT' OR po.id<>NEW.id);
      IF group_total+NEW.total>g.approved_budget
        THEN RAISE EXCEPTION 'Related-transaction group commitments exceed the Founder A-approved group budget'; END IF;
    END IF;

    IF actor_role='founder_b' THEN
      IF NEW.currency<>'ETB' OR NEW.total>2000 OR NEW.commitment_group_id IS NULL
        THEN RAISE EXCEPTION 'Founder B delegated authority is limited to ETB 2,000 per related transaction; Founder A must assign the approved commitment group'; END IF;
      IF group_total+NEW.total>2000
        THEN RAISE EXCEPTION 'Related purchases aggregate above ETB 2,000; Founder A approval is required'; END IF;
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

