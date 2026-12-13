-- PALMA transactional purchase-request approval command.
-- PROPOSAL ONLY: apply after the permission registry, actor-binding,
-- procurement create and procurement submit proposals in disposable PostgreSQL.
BEGIN;

ALTER TABLE public.palma_domain_command_receipts
  DROP CONSTRAINT IF EXISTS palma_domain_command_receipts_command_id_check;
ALTER TABLE public.palma_domain_command_receipts
  ADD CONSTRAINT palma_domain_command_receipts_command_id_check
  CHECK (command_id IN (
    'procurement.request.create',
    'procurement.request.submit',
    'procurement.request.approve'
  ));

-- Preserve the captured Founder A approval boundary, but make the decision
-- evidence semantically accurate: approved_by/approved_at only on approval.
CREATE OR REPLACE FUNCTION public.guard_purchase_request_decision()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public'
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status NOT IN ('draft','submitted')
       OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL THEN
      RAISE EXCEPTION 'Purchase requests must be created as draft or submitted and unapproved';
    END IF;
    IF auth.uid() IS NOT NULL AND NEW.requested_by IS DISTINCT FROM auth.uid() THEN
      RAISE EXCEPTION 'A user may only create a purchase request as themselves';
    END IF;
    RETURN NEW;
  END IF;

  IF OLD.status IN ('approved','rejected','converted','cancelled') THEN
    RAISE EXCEPTION 'A finalised purchase request is immutable';
  END IF;

  IF NEW.status IN ('approved','rejected') THEN
    IF OLD.status <> 'submitted' THEN
      RAISE EXCEPTION 'Only a submitted purchase request may be approved or rejected';
    END IF;
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'An authenticated decision maker is required';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.company_memberships m
      WHERE m.company_id = NEW.company_id
        AND m.user_id = auth.uid()
        AND m.active AND m.role = 'founder_a'
    ) THEN
      RAISE EXCEPTION 'Only an active Founder A may decide a purchase request';
    END IF;
    IF NEW.requested_by = auth.uid() THEN
      RAISE EXCEPTION 'The purchase-request maker cannot approve or reject their own request';
    END IF;
    IF NEW.status = 'approved' THEN
      NEW.approved_by := auth.uid();
      NEW.approved_at := now();
    ELSE
      NEW.approved_by := NULL;
      NEW.approved_at := NULL;
    END IF;
  ELSIF NEW.status NOT IN ('draft','submitted','cancelled') THEN
    RAISE EXCEPTION 'Invalid purchase request status transition';
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_decide_purchase_request_authenticated(
  p_company_id uuid,
  p_actor_id uuid,
  p_request_id uuid,
  p_decision text,
  p_reason text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
DECLARE
  v_role text;
  v_policy_version integer;
  v_existing_payload jsonb;
  v_existing_resource uuid;
  v_payload jsonb;
  v_requester uuid;
  v_status text;
  v_result uuid;
  v_now timestamptz := now();
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested procurement approver';
  END IF;
  IF p_company_id IS NULL OR p_request_id IS NULL OR p_idempotency_key IS NULL
     OR p_decision IS NULL OR p_decision NOT IN ('approved','rejected')
     OR (p_decision = 'rejected' AND length(trim(coalesce(p_reason,''))) = 0)
     OR length(coalesce(p_reason,'')) > 1000 THEN
    RAISE EXCEPTION 'Invalid purchase-request decision command';
  END IF;

  v_payload := jsonb_build_object(
    'request_id', p_request_id::text,
    'decision', p_decision,
    'reason', nullif(trim(coalesce(p_reason,'')), '')
  );

  SELECT m.role INTO v_role
  FROM public.company_memberships m
  WHERE m.company_id = p_company_id
    AND m.user_id = p_actor_id
    AND m.active
  FOR SHARE;
  IF v_role IS DISTINCT FROM 'founder_a' THEN
    RAISE EXCEPTION 'Only an active Founder A may decide a purchase request';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_company_id::text || ':' || p_actor_id::text ||
    ':procurement.request.approve:' || p_idempotency_key::text,
    0
  ));

  SELECT r.payload, r.resource_id
    INTO v_existing_payload, v_existing_resource
  FROM public.palma_domain_command_receipts r
  WHERE r.company_id = p_company_id
    AND r.actor_id = p_actor_id
    AND r.command_id = 'procurement.request.approve'
    AND r.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing_payload IS DISTINCT FROM v_payload
       OR v_existing_resource IS DISTINCT FROM p_request_id THEN
      RAISE EXCEPTION 'Idempotency key was already used with a different purchase-request decision';
    END IF;
    RETURN v_existing_resource;
  END IF;

  -- This is the same serialization row locked by permission grant/revocation
  -- application. A concurrent revocation and this decision have one order.
  SELECT v.policy_version INTO v_policy_version
  FROM public.palma_company_policy_versions v
  WHERE v.company_id = p_company_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Company permission registry is not initialised';
  END IF;
  -- Evaluate grant validity after any wait for a concurrent revocation.
  v_now := clock_timestamp();

  IF EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.approve'
      AND g.effect = 'deny'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR v_now < g.valid_until)
      AND NOT EXISTS (
        SELECT 1 FROM public.palma_permission_revocations r
        WHERE r.grant_id = g.grant_id
      )
  ) THEN
    RAISE EXCEPTION 'Purchase-request approval is explicitly denied by company policy';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.approve'
      AND g.effect = 'allow'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR v_now < g.valid_until)
      AND NOT EXISTS (
        SELECT 1 FROM public.palma_permission_revocations r
        WHERE r.grant_id = g.grant_id
      )
  ) THEN
    RAISE EXCEPTION 'No active explicit permission grant for purchase-request approval';
  END IF;

  SELECT pr.requested_by, pr.status
    INTO v_requester, v_status
  FROM public.purchase_requests pr
  WHERE pr.id = p_request_id
    AND pr.company_id = p_company_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase request not found in the authorised company';
  END IF;
  IF v_status <> 'submitted' THEN
    RAISE EXCEPTION 'Only a submitted purchase request may be decided';
  END IF;
  IF v_requester IS NULL OR v_requester = p_actor_id THEN
    RAISE EXCEPTION 'The purchase-request maker cannot approve or reject their own request';
  END IF;

  UPDATE public.purchase_requests
  SET status = p_decision,
      approval_notes = nullif(trim(coalesce(p_reason,'')), ''),
      approved_by = CASE WHEN p_decision = 'approved' THEN p_actor_id ELSE NULL END,
      approved_at = CASE WHEN p_decision = 'approved' THEN v_now ELSE NULL END
  WHERE id = p_request_id
    AND company_id = p_company_id
    AND status = 'submitted'
  RETURNING id INTO v_result;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase request changed before the decision; refresh and retry';
  END IF;

  INSERT INTO public.palma_domain_command_receipts (
    company_id, actor_id, command_id, idempotency_key,
    payload, resource_id, policy_version
  ) VALUES (
    p_company_id, p_actor_id, 'procurement.request.approve',
    p_idempotency_key, v_payload, v_result, v_policy_version
  );
  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.palma_decide_purchase_request_authenticated(uuid,uuid,uuid,text,text,uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.palma_decide_purchase_request_authenticated(uuid,uuid,uuid,text,text,uuid)
  TO authenticated;

COMMIT;
