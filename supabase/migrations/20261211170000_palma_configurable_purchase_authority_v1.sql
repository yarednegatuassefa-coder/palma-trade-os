-- Effective-dated, company-scoped delegated purchasing authority policies.
-- Launch values are seeded as policy data; future changes are proposals approved by Founder A.
CREATE TABLE public.purchase_authority_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  policy_name text NOT NULL,
  subject_role text NOT NULL CHECK (subject_role='founder_b'),
  currency char(3) NOT NULL DEFAULT 'ETB' CHECK (currency='ETB'),
  per_transaction_limit numeric(18,2) NOT NULL CHECK (per_transaction_limit > 0),
  per_commitment_group_limit numeric(18,2) NOT NULL CHECK (per_commitment_group_limit > 0),
  monthly_limit numeric(18,2) NOT NULL CHECK (monthly_limit > 0),
  effective_from timestamptz NOT NULL,
  effective_until timestamptz,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','superseded','cancelled')),
  version integer NOT NULL CHECK (version > 0),
  rationale text NOT NULL,
  created_by uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  activated_by uuid REFERENCES auth.users(id),
  activated_at timestamptz,
  CONSTRAINT purchase_authority_policy_dates CHECK (effective_until IS NULL OR effective_until > effective_from),
  CONSTRAINT purchase_authority_policy_version_unique UNIQUE(company_id,subject_role,version),
  CONSTRAINT purchase_authority_policy_id_company_unique UNIQUE(id,company_id),
  CONSTRAINT purchase_authority_policy_snapshot_unique UNIQUE(id,company_id,version)
);
CREATE INDEX purchase_authority_policy_effective_idx
  ON public.purchase_authority_policies(company_id,subject_role,effective_from DESC);

ALTER TABLE public.purchase_orders
  ADD COLUMN authority_policy_id uuid,
  ADD COLUMN authority_policy_version integer;
ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_authority_policy_snapshot_pair
  CHECK ((authority_policy_id IS NULL AND authority_policy_version IS NULL)
      OR (authority_policy_id IS NOT NULL AND authority_policy_version IS NOT NULL AND authority_policy_version > 0));
ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_authority_policy_fk
  FOREIGN KEY(authority_policy_id,company_id,authority_policy_version)
  REFERENCES public.purchase_authority_policies(id,company_id,version);

ALTER TABLE public.purchase_authority_policies ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.purchase_authority_policies FROM anon,authenticated;
GRANT SELECT,INSERT ON public.purchase_authority_policies TO authenticated;
REVOKE UPDATE,DELETE ON public.purchase_authority_policies FROM authenticated;
GRANT UPDATE ON public.purchase_authority_policies TO authenticated;
DROP POLICY IF EXISTS purchase_authority_policy_founder_a_update ON public.purchase_authority_policies;
CREATE POLICY purchase_authority_policy_member_read ON public.purchase_authority_policies
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_policies.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY purchase_authority_policy_propose ON public.purchase_authority_policies
FOR INSERT TO authenticated WITH CHECK (
  created_by=(SELECT auth.uid()) AND status='draft' AND EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id=purchase_authority_policies.company_id
      AND m.user_id=(SELECT auth.uid()) AND m.active
      AND m.role IN ('founder_a','founder_b','finance','operations')
  )
);
CREATE POLICY purchase_authority_policy_founder_a_update ON public.purchase_authority_policies
FOR UPDATE TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_policies.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
)) WITH CHECK (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_authority_policies.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'
));

-- The migration's baseline policy preserves the current launch delegation.
INSERT INTO public.purchase_authority_policies(
  company_id,policy_name,subject_role,currency,per_transaction_limit,
  per_commitment_group_limit,monthly_limit,effective_from,status,version,rationale
)
SELECT DISTINCT m.company_id,'Launch delegation — Founder B','founder_b','ETB',
       2000,2000,10000,now(),'active',1,
       'Initial low-capital operating policy. Values are intentionally conservative and may be changed prospectively through Founder A approval.'
FROM public.company_memberships m
WHERE m.role='founder_b'
  AND NOT EXISTS (
    SELECT 1 FROM public.purchase_authority_policies p
    WHERE p.company_id=m.company_id AND p.subject_role='founder_b'
  );

-- Preserve the exact launch-policy version on pre-existing Founder B approvals.
-- The preceding procurement migration enforced these same ETB limits; this
-- backfill records that control as the historical policy evidence.
ALTER TABLE public.purchase_orders DISABLE TRIGGER purchase_order_authority_guard;
UPDATE public.purchase_orders po
SET authority_policy_id=p.id,
    authority_policy_version=p.version
FROM public.purchase_authority_policies p
WHERE p.company_id=po.company_id
  AND p.subject_role='founder_b'
  AND p.version=1
  AND po.approved_by IS NOT NULL
  AND po.approved_at IS NOT NULL
  AND po.status IN ('approved','sent','part_received','received','cancelled')
  AND EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id=po.company_id AND m.user_id=po.approved_by AND m.role='founder_b'
  );
ALTER TABLE public.purchase_orders ENABLE TRIGGER purchase_order_authority_guard;

CREATE OR REPLACE FUNCTION public.guard_purchase_authority_policy()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE v_role text;
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS NULL THEN
    RAISE EXCEPTION 'Purchasing policy changes require an authenticated company member';
  END IF;
  IF TG_OP='INSERT' THEN
    IF v_role NOT IN ('founder_a','founder_b','finance','operations')
      OR NEW.status<>'draft' OR NEW.created_by IS DISTINCT FROM auth.uid()
      OR NEW.activated_by IS NOT NULL OR NEW.activated_at IS NOT NULL
      THEN RAISE EXCEPTION 'Authorised company members may submit draft purchasing policy proposals'; END IF;
    NEW.version := coalesce((SELECT max(p.version)+1 FROM public.purchase_authority_policies p
      WHERE p.company_id=NEW.company_id AND p.subject_role=NEW.subject_role),1);
  ELSE
    IF v_role<>'founder_a' THEN RAISE EXCEPTION 'Only Founder A may activate or cancel purchasing policies'; END IF;
    IF (NEW.id,NEW.company_id,NEW.policy_name,NEW.subject_role,NEW.currency,
        NEW.per_transaction_limit,NEW.per_commitment_group_limit,NEW.monthly_limit,
        NEW.effective_from,NEW.version,NEW.rationale,NEW.created_by,NEW.created_at)
       IS DISTINCT FROM
       (OLD.id,OLD.company_id,OLD.policy_name,OLD.subject_role,OLD.currency,
        OLD.per_transaction_limit,OLD.per_commitment_group_limit,OLD.monthly_limit,
        OLD.effective_from,OLD.version,OLD.rationale,OLD.created_by,OLD.created_at)
      THEN RAISE EXCEPTION 'Purchasing policy terms are immutable; submit a new version'; END IF;
    IF OLD.status='draft' AND NEW.status IN ('active','cancelled') THEN
      IF NEW.status='active' THEN
        NEW.activated_by:=auth.uid();
        NEW.activated_at:=now();
      END IF;
    ELSIF OLD.status='active' AND NEW.status='superseded'
      AND NEW.effective_until IS NOT NULL AND NEW.effective_until>OLD.effective_from THEN
      IF NEW.activated_by IS DISTINCT FROM OLD.activated_by
        OR NEW.activated_at IS DISTINCT FROM OLD.activated_at
        THEN RAISE EXCEPTION 'Policy activation evidence is immutable'; END IF;
    ELSE
      RAISE EXCEPTION 'Invalid purchasing policy lifecycle transition';
    END IF;
  END IF;
  IF length(trim(NEW.policy_name))<3 OR length(trim(NEW.rationale))<12
    THEN RAISE EXCEPTION 'Policy name and rationale must be meaningful'; END IF;
  RETURN NEW;
END; $$;
CREATE TRIGGER purchase_authority_policy_guard
BEFORE INSERT OR UPDATE ON public.purchase_authority_policies
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_authority_policy();
CREATE TRIGGER purchase_authority_policy_audit
AFTER INSERT OR UPDATE OR DELETE ON public.purchase_authority_policies
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE OR REPLACE FUNCTION public.activate_purchase_authority_policy(p_policy_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public AS $activate_policy$
DECLARE
  v_policy public.purchase_authority_policies%ROWTYPE;
  v_role text;
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.user_id=auth.uid() AND m.active
    AND m.company_id=(SELECT p.company_id FROM public.purchase_authority_policies p WHERE p.id=p_policy_id)
  LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS DISTINCT FROM 'founder_a'
    THEN RAISE EXCEPTION 'Only Founder A may activate a purchasing authority policy'; END IF;
  SELECT * INTO v_policy FROM public.purchase_authority_policies
  WHERE id=p_policy_id FOR UPDATE;
  IF NOT FOUND OR v_policy.status<>'draft' THEN
    RAISE EXCEPTION 'Only a draft purchasing policy can be activated';
  END IF;
  IF v_policy.effective_from <= now() THEN
    RAISE EXCEPTION 'Policy activation must be prospective; choose a future effective time';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_policy.company_id::text||':authority-policy:'||v_policy.subject_role,0));
  UPDATE public.purchase_authority_policies
  SET status='superseded',effective_until=v_policy.effective_from
  WHERE company_id=v_policy.company_id AND subject_role=v_policy.subject_role
    AND status='active' AND effective_from<v_policy.effective_from;
  IF EXISTS (
    SELECT 1 FROM public.purchase_authority_policies p
    WHERE p.company_id=v_policy.company_id AND p.subject_role=v_policy.subject_role
      AND p.id<>v_policy.id AND p.status IN ('active','superseded')
      AND tstzrange(p.effective_from,p.effective_until,'[)') &&
          tstzrange(v_policy.effective_from,v_policy.effective_until,'[)')
  ) THEN RAISE EXCEPTION 'Purchasing policy effective dates overlap an existing policy'; END IF;
  UPDATE public.purchase_authority_policies
  SET status='active',activated_by=auth.uid(),activated_at=now()
  WHERE id=p_policy_id;
  RETURN p_policy_id;
END; $activate_policy$;
REVOKE ALL ON FUNCTION public.activate_purchase_authority_policy(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.activate_purchase_authority_policy(uuid) TO authenticated;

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
  policy public.purchase_authority_policies%ROWTYPE;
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
    IF NEW.status NOT IN ('draft','pending_approval') OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL OR NEW.authority_policy_id IS NOT NULL OR NEW.authority_policy_version IS NOT NULL
      THEN RAISE EXCEPTION 'Purchase orders must be created as draft or pending approval'; END IF;
  ELSE
    IF OLD.status IN ('received','cancelled') THEN RAISE EXCEPTION 'Received or cancelled purchase orders are immutable'; END IF;
    IF OLD.status IN ('approved','sent','part_received')
      AND (NEW.approved_by,NEW.approved_at) IS DISTINCT FROM (OLD.approved_by,OLD.approved_at)
      THEN RAISE EXCEPTION 'Approval identity and timestamp are immutable after approval'; END IF;
    IF OLD.status IN ('draft','pending_approval') AND NEW.status IN ('draft','pending_approval')
      AND (NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL)
      THEN RAISE EXCEPTION 'Unapproved purchase orders cannot carry approval evidence'; END IF;
    IF OLD.status='approved' AND NEW.status NOT IN ('approved','sent','part_received','received','cancelled')
      THEN RAISE EXCEPTION 'An approved purchase order cannot return to a pre-approval state'; END IF;
    IF OLD.status='sent' AND NEW.status NOT IN ('sent','part_received','received','cancelled')
      THEN RAISE EXCEPTION 'A dispatched purchase order cannot return to an earlier state'; END IF;
    IF OLD.status='part_received' AND NEW.status NOT IN ('part_received','received','cancelled')
      THEN RAISE EXCEPTION 'A partially received purchase order cannot return to an earlier state'; END IF;
    IF OLD.status IN ('approved','sent','part_received') AND
      (NEW.supplier_id,NEW.request_id,NEW.order_date,NEW.currency,NEW.subtotal,NEW.delivery_cost,NEW.tax_amount,NEW.total,NEW.authority_envelope_id,NEW.commitment_group_id)
      IS DISTINCT FROM
      (OLD.supplier_id,OLD.request_id,OLD.order_date,OLD.currency,OLD.subtotal,OLD.delivery_cost,OLD.tax_amount,OLD.total,OLD.authority_envelope_id,OLD.commitment_group_id)
      THEN RAISE EXCEPTION 'Commercial terms, initiative and related-transaction assignment cannot change after approval'; END IF;
    IF OLD.authority_policy_id IS DISTINCT FROM NEW.authority_policy_id
       OR OLD.authority_policy_version IS DISTINCT FROM NEW.authority_policy_version THEN
      RAISE EXCEPTION 'Applied purchasing policy evidence is immutable';
    END IF;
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
      -- Shared lock with activation prevents approvals from racing a policy cutover.
      PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':authority-policy:'||actor_role,0));
      SELECT * INTO policy FROM public.purchase_authority_policies p
      WHERE p.company_id=NEW.company_id AND p.subject_role=actor_role AND p.currency=NEW.currency
        AND p.status IN ('active','superseded') AND p.effective_from<=now()
        AND (p.effective_until IS NULL OR p.effective_until>now())
      ORDER BY p.effective_from DESC LIMIT 1;
      IF NOT FOUND THEN RAISE EXCEPTION 'No effective Founder B purchasing policy exists; Founder A approval is required'; END IF;
      IF NEW.currency<>policy.currency OR NEW.total>policy.per_transaction_limit
        OR NEW.commitment_group_id IS NULL THEN
        RAISE EXCEPTION 'Purchase order exceeds the current per-transaction authority policy or has no approved related-transaction group';
      END IF;
      IF group_total+NEW.total>policy.per_commitment_group_limit THEN
        RAISE EXCEPTION 'Related purchases exceed the current per-group authority policy; Founder A approval is required';
      END IF;
      SELECT coalesce(sum(po.total),0) INTO month_total FROM public.purchase_orders po
      WHERE po.company_id=NEW.company_id AND po.approved_by=auth.uid()
        AND po.approved_at>=month_start AND po.approved_at<month_end
        AND po.status IN ('approved','sent','part_received','received','cancelled')
        AND (TG_OP='INSERT' OR po.id<>NEW.id);
      IF month_total+NEW.total>policy.monthly_limit THEN
        RAISE EXCEPTION 'Founder B monthly delegated purchasing limit would be exceeded';
      END IF;
      NEW.authority_policy_id:=policy.id;
      NEW.authority_policy_version:=policy.version;
    ELSIF actor_role<>'founder_a' THEN
      RAISE EXCEPTION 'Only Founder A or Founder B may approve a purchase order';
    END IF;
  END IF;
  RETURN NEW;
END; $$;

COMMENT ON TABLE public.purchase_authority_policies IS
  'Effective-dated company-specific delegated purchasing policy. Amounts are data, not application constants. ETB-only until tested FX and exposure accounting exist.';
