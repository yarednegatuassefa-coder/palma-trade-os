-- Procurement authority envelopes: durable, purpose-bound anti-splitting control.
-- Not applied to production. Requires disposable-database validation and review first.

CREATE TABLE public.purchase_authority_envelopes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  envelope_number text NOT NULL,
  purpose text NOT NULL CHECK (length(btrim(purpose)) >= 12),
  scope text NOT NULL CHECK (length(btrim(scope)) >= 12),
  cost_centre text,
  currency char(3) NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB'),
  authorised_ceiling numeric(18,2) NOT NULL CHECK (authorised_ceiling > 0),
  valid_from timestamptz NOT NULL,
  valid_until timestamptz NOT NULL,
  approval_reference text NOT NULL CHECK (length(btrim(approval_reference)) >= 3),
  evidence_reference text NOT NULL CHECK (length(btrim(evidence_reference)) >= 3),
  issued_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  issued_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','revoked')),
  revoked_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  revoked_at timestamptz,
  revocation_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, id),
  UNIQUE (company_id, envelope_number),
  CHECK (valid_until > valid_from),
  CHECK (
    (status = 'active' AND revoked_by IS NULL AND revoked_at IS NULL AND revocation_reason IS NULL)
    OR
    (status = 'revoked' AND revoked_by IS NOT NULL AND revoked_at IS NOT NULL
      AND length(btrim(coalesce(revocation_reason,''))) >= 5)
  )
);

ALTER TABLE public.purchase_requests
  ADD COLUMN IF NOT EXISTS authority_envelope_id uuid;
ALTER TABLE public.purchase_orders
  ADD COLUMN IF NOT EXISTS authority_envelope_id uuid;

ALTER TABLE public.purchase_requests
  ADD CONSTRAINT purchase_requests_authority_envelope_fk
  FOREIGN KEY (company_id, authority_envelope_id)
  REFERENCES public.purchase_authority_envelopes(company_id, id)
  ON DELETE RESTRICT;

ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_authority_envelope_fk
  FOREIGN KEY (company_id, authority_envelope_id)
  REFERENCES public.purchase_authority_envelopes(company_id, id)
  ON DELETE RESTRICT;

CREATE INDEX purchase_authority_envelopes_active_idx
  ON public.purchase_authority_envelopes(company_id, valid_until)
  WHERE status = 'active';
CREATE INDEX purchase_orders_authority_envelope_idx
  ON public.purchase_orders(company_id, authority_envelope_id, approved_at)
  WHERE authority_envelope_id IS NOT NULL;

ALTER TABLE public.purchase_authority_envelopes ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE ON public.purchase_authority_envelopes TO authenticated;

CREATE POLICY "company members read purchasing authority envelopes"
ON public.purchase_authority_envelopes FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = purchase_authority_envelopes.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
));

CREATE POLICY "founder a issues purchasing authority envelopes"
ON public.purchase_authority_envelopes FOR INSERT TO authenticated
WITH CHECK (
  issued_by = (SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id = purchase_authority_envelopes.company_id
      AND m.user_id = (SELECT auth.uid()) AND m.active AND m.role = 'founder_a'
  )
);

CREATE POLICY "founder a revokes purchasing authority envelopes"
ON public.purchase_authority_envelopes FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = purchase_authority_envelopes.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active AND m.role = 'founder_a'
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = purchase_authority_envelopes.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active AND m.role = 'founder_a'
));

CREATE OR REPLACE FUNCTION public.guard_purchase_authority_envelope()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF auth.uid() IS NULL OR NEW.issued_by IS DISTINCT FROM auth.uid()
       OR NOT EXISTS (
         SELECT 1 FROM public.company_memberships m
         WHERE m.company_id = NEW.company_id AND m.user_id = auth.uid()
           AND m.active AND m.role = 'founder_a'
       ) THEN
      RAISE EXCEPTION 'Only Founder A may issue a purchasing authority envelope';
    END IF;
    IF NEW.valid_from < now() - interval '5 minutes' THEN
      RAISE EXCEPTION 'Authority envelopes cannot be backdated';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Purchasing authority envelopes cannot be deleted';
  END IF;

  IF (NEW.company_id, NEW.envelope_number, NEW.purpose, NEW.scope, NEW.cost_centre,
      NEW.currency, NEW.authorised_ceiling, NEW.valid_from, NEW.valid_until,
      NEW.approval_reference, NEW.evidence_reference, NEW.issued_by, NEW.issued_at,
      NEW.created_at)
     IS DISTINCT FROM
     (OLD.company_id, OLD.envelope_number, OLD.purpose, OLD.scope, OLD.cost_centre,
      OLD.currency, OLD.authorised_ceiling, OLD.valid_from, OLD.valid_until,
      OLD.approval_reference, OLD.evidence_reference, OLD.issued_by, OLD.issued_at,
      OLD.created_at) THEN
    RAISE EXCEPTION 'Issued authority terms are immutable; issue a new envelope instead';
  END IF;

  IF OLD.status <> 'active' OR NEW.status <> 'revoked'
     OR length(btrim(coalesce(NEW.revocation_reason,''))) < 5 THEN
    RAISE EXCEPTION 'An active envelope may only be revoked by Founder A with a recorded reason';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id = OLD.company_id AND m.user_id = auth.uid()
      AND m.active AND m.role = 'founder_a'
  ) THEN
    RAISE EXCEPTION 'Only Founder A may revoke a purchasing authority envelope';
  END IF;
  NEW.revoked_by := auth.uid();
  NEW.revoked_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER purchase_authority_envelope_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.purchase_authority_envelopes
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_authority_envelope();

CREATE OR REPLACE FUNCTION public.guard_purchase_request_authority_envelope()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE actor_role text;
DECLARE env_company uuid;
DECLARE env_status text;
BEGIN
  IF NEW.authority_envelope_id IS NULL THEN
    IF auth.uid() IS NOT NULL THEN
      SELECT m.role INTO actor_role
      FROM public.company_memberships m
      WHERE m.company_id = NEW.company_id AND m.user_id = auth.uid() AND m.active
      LIMIT 1;
      IF actor_role = 'founder_b' AND NEW.status IN ('submitted','approved') THEN
        RAISE EXCEPTION 'Founder B purchase requests require a Founder A-issued authority envelope';
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  SELECT e.company_id, e.status INTO env_company, env_status
  FROM public.purchase_authority_envelopes e
  WHERE e.id = NEW.authority_envelope_id;

  IF env_company IS DISTINCT FROM NEW.company_id OR env_status IS DISTINCT FROM 'active' THEN
    RAISE EXCEPTION 'Purchase request requires an active same-company authority envelope';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_authority_envelopes e
    WHERE e.id = NEW.authority_envelope_id
      AND now() BETWEEN e.valid_from AND e.valid_until
  ) THEN
    RAISE EXCEPTION 'Purchasing authority envelope is outside its validity period';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER purchase_request_authority_envelope_guard
BEFORE INSERT OR UPDATE ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_request_authority_envelope();

CREATE OR REPLACE FUNCTION public.guard_purchase_order_authority()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  actor_role text;
  request_status text;
  request_company uuid;
  request_currency char(3);
  request_estimate numeric;
  request_envelope uuid;
  envelope_status text;
  envelope_ceiling numeric(18,2);
  envelope_valid_from timestamptz;
  envelope_valid_until timestamptz;
  envelope_total numeric(18,2);
  local_month timestamp;
  month_start timestamptz;
  month_end timestamptz;
  month_total numeric(18,2);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Purchase orders must be changed by an authenticated company member';
  END IF;

  SELECT m.role INTO actor_role
  FROM public.company_memberships m
  WHERE m.company_id = NEW.company_id AND m.user_id = auth.uid() AND m.active
  LIMIT 1;
  IF actor_role IS NULL OR actor_role NOT IN ('founder_a','founder_b','finance','operations') THEN
    RAISE EXCEPTION 'User is not authorised to manage purchase orders';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status NOT IN ('draft','pending_approval')
       OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL THEN
      RAISE EXCEPTION 'Purchase orders must be created as draft or pending approval';
    END IF;
  ELSE
    IF OLD.status IN ('received','cancelled') THEN
      RAISE EXCEPTION 'Received or cancelled purchase orders are immutable';
    END IF;
    IF OLD.status IN ('approved','sent','part_received')
       AND (NEW.supplier_id, NEW.request_id, NEW.authority_envelope_id, NEW.order_date,
            NEW.currency, NEW.subtotal, NEW.delivery_cost, NEW.tax_amount, NEW.total)
           IS DISTINCT FROM
           (OLD.supplier_id, OLD.request_id, OLD.authority_envelope_id, OLD.order_date,
            OLD.currency, OLD.subtotal, OLD.delivery_cost, OLD.tax_amount, OLD.total) THEN
      RAISE EXCEPTION 'Approved commercial terms and authority envelope are immutable';
    END IF;
    IF NEW.status = 'approved' AND OLD.status IN ('draft','pending_approval') THEN
      IF NEW.approved_by IS NOT NULL AND NEW.approved_by <> auth.uid() THEN
        RAISE EXCEPTION 'approved_by must match the authenticated approver';
      END IF;
      NEW.approved_by := auth.uid();
      NEW.approved_at := now();
    ELSIF NEW.status IN ('sent','part_received','received','cancelled') THEN
      IF OLD.status NOT IN ('approved','sent','part_received') THEN
        RAISE EXCEPTION 'Purchase order must be approved before dispatch, receipt or cancellation';
      END IF;
      IF NEW.approved_by IS DISTINCT FROM OLD.approved_by
         OR NEW.approved_at IS DISTINCT FROM OLD.approved_at THEN
        RAISE EXCEPTION 'Approval identity and timestamp are immutable';
      END IF;
    ELSIF NEW.status NOT IN ('draft','pending_approval','approved') THEN
      RAISE EXCEPTION 'Invalid purchase-order status transition';
    END IF;
  END IF;

  IF NEW.total <= 0 OR NEW.subtotal < 0 OR NEW.delivery_cost < 0 OR NEW.tax_amount < 0 THEN
    RAISE EXCEPTION 'Purchase-order amounts must be valid and total must be positive';
  END IF;
  IF NEW.request_id IS NULL THEN
    RAISE EXCEPTION 'A purchase order requires an approved purchase request';
  END IF;

  SELECT pr.status, pr.company_id, pr.currency, pr.estimated_total, pr.authority_envelope_id
    INTO request_status, request_company, request_currency, request_estimate, request_envelope
  FROM public.purchase_requests pr
  WHERE pr.id = NEW.request_id;

  IF request_status IS DISTINCT FROM 'approved'
     OR request_company IS DISTINCT FROM NEW.company_id
     OR request_currency IS DISTINCT FROM NEW.currency
     OR request_estimate IS NULL OR NEW.total > request_estimate
     OR request_envelope IS DISTINCT FROM NEW.authority_envelope_id THEN
    RAISE EXCEPTION 'Purchase order must match an approved same-company request, its authority envelope and approved estimate';
  END IF;

  IF NEW.status = 'approved' AND (TG_OP = 'INSERT' OR OLD.status <> 'approved') THEN
    -- Serialize every approval against this envelope, including Founder A overrides,
    -- so simultaneous approvals cannot race past a later Founder B envelope check.
    IF NEW.authority_envelope_id IS NOT NULL THEN
      PERFORM 1 FROM public.purchase_authority_envelopes e
      WHERE e.company_id = NEW.company_id AND e.id = NEW.authority_envelope_id
      FOR UPDATE;
    END IF;

    IF actor_role = 'founder_b' THEN
      IF NEW.currency <> 'ETB' OR NEW.authority_envelope_id IS NULL THEN
        RAISE EXCEPTION 'Founder B approval requires ETB and a Founder A-issued authority envelope';
      END IF;

      SELECT e.status, e.authorised_ceiling, e.valid_from, e.valid_until
        INTO envelope_status, envelope_ceiling, envelope_valid_from, envelope_valid_until
      FROM public.purchase_authority_envelopes e
      WHERE e.company_id = NEW.company_id AND e.id = NEW.authority_envelope_id;

      IF envelope_status IS DISTINCT FROM 'active'
         OR now() < envelope_valid_from OR now() > envelope_valid_until THEN
        RAISE EXCEPTION 'Authority envelope is inactive or outside its validity period';
      END IF;

      SELECT coalesce(sum(po.total),0) INTO envelope_total
      FROM public.purchase_orders po
      WHERE po.company_id = NEW.company_id
        AND po.authority_envelope_id = NEW.authority_envelope_id
        AND po.approved_by IS NOT NULL
        AND (TG_OP = 'INSERT' OR po.id <> NEW.id);

      IF envelope_total + NEW.total > envelope_ceiling THEN
        RAISE EXCEPTION 'Related purchase commitments exceed the Founder A-authorised envelope ceiling';
      END IF;

      IF NEW.total > 2000 AND envelope_ceiling <= 2000 THEN
        RAISE EXCEPTION 'A transaction above ETB 2,000 requires an explicit higher Founder A-authorised envelope';
      END IF;

      local_month := date_trunc('month', now() AT TIME ZONE 'Africa/Addis_Ababa');
      month_start := local_month AT TIME ZONE 'Africa/Addis_Ababa';
      month_end := (local_month + interval '1 month') AT TIME ZONE 'Africa/Addis_Ababa';
      PERFORM pg_advisory_xact_lock(hashtextextended(
        NEW.company_id::text || ':' || auth.uid()::text || ':' || local_month::date::text, 0
      ));

      SELECT coalesce(sum(po.total),0) INTO month_total
      FROM public.purchase_orders po
      WHERE po.company_id = NEW.company_id
        AND po.approved_by = auth.uid()
        AND po.approved_at >= month_start
        AND po.approved_at < month_end
        AND (TG_OP = 'INSERT' OR po.id <> NEW.id);

      IF month_total + NEW.total > 10000 THEN
        RAISE EXCEPTION 'Founder B monthly delegated purchasing cap of ETB 10,000 would be exceeded';
      END IF;
    ELSIF actor_role <> 'founder_a' THEN
      RAISE EXCEPTION 'Only Founder A or Founder B may approve a purchase order';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;


-- Founder A currently has a table-level DELETE policy. Prevent deletion from
-- erasing an approved commitment from envelope/monthly authority aggregates.
CREATE OR REPLACE FUNCTION public.prevent_purchase_order_delete_after_approval()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF OLD.status <> 'draft' THEN
    RAISE EXCEPTION 'Only unsubmitted draft purchase orders may be deleted; cancel or reverse later states';
  END IF;
  RETURN OLD;
END;
$$;

CREATE TRIGGER purchase_order_no_delete_after_submission
BEFORE DELETE ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.prevent_purchase_order_delete_after_approval();
