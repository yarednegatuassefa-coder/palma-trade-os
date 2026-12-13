-- PALMA first procurement-request state transition: draft -> submitted.
-- PROPOSAL ONLY: apply after palma_core_procurement_request_command_v1.sql
-- and only in the disposable PostgreSQL reconstruction.
BEGIN;

ALTER TABLE public.palma_domain_command_receipts
  DROP CONSTRAINT IF EXISTS palma_domain_command_receipts_command_id_check;
ALTER TABLE public.palma_domain_command_receipts
  ADD CONSTRAINT palma_domain_command_receipts_command_id_check
  CHECK (command_id IN ('procurement.request.create','procurement.request.submit'));

-- Human status changes must pass through a permission-checked command.
REVOKE UPDATE ON TABLE public.purchase_requests FROM authenticated;

CREATE OR REPLACE FUNCTION public.palma_prepare_purchase_request_submit_command(
  p_company_id uuid,
  p_actor_id uuid,
  p_request_id uuid,
  p_idempotency_key uuid,
  p_payload jsonb
)
RETURNS TABLE(existing_resource_id uuid, policy_version integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
DECLARE
  v_role text;
  v_requester uuid;
  v_status text;
  v_policy_version integer;
  v_existing_payload jsonb;
  v_existing_resource uuid;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested procurement actor';
  END IF;
  IF p_company_id IS NULL OR p_request_id IS NULL OR p_idempotency_key IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR (SELECT count(*) FROM jsonb_object_keys(p_payload)) <> 1
     OR p_payload->>'request_id' IS DISTINCT FROM p_request_id::text THEN
    RAISE EXCEPTION 'Invalid purchase-request submission command payload';
  END IF;

  SELECT m.role INTO v_role
  FROM public.company_memberships m
  WHERE m.company_id = p_company_id AND m.user_id = p_actor_id AND m.active
  FOR SHARE;
  IF v_role IS NULL THEN
    RAISE EXCEPTION 'Actor is not an active member of this company';
  END IF;

  SELECT v.policy_version INTO v_policy_version
  FROM public.palma_company_policy_versions v
  WHERE v.company_id = p_company_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Company permission registry is not initialised';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_company_id::text || ':' || p_actor_id::text || ':procurement.request.submit:' || p_idempotency_key::text,
    0
  ));

  SELECT r.payload, r.resource_id INTO v_existing_payload, v_existing_resource
  FROM public.palma_domain_command_receipts r
  WHERE r.company_id = p_company_id
    AND r.actor_id = p_actor_id
    AND r.command_id = 'procurement.request.submit'
    AND r.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing_payload IS DISTINCT FROM p_payload
       OR v_existing_resource IS DISTINCT FROM p_request_id THEN
      RAISE EXCEPTION 'Idempotency key was already used with a different purchase-request submission';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.purchase_requests pr
      WHERE pr.id = v_existing_resource
        AND pr.company_id = p_company_id
        AND pr.requested_by = p_actor_id
    ) THEN
      RAISE EXCEPTION 'The original purchase request no longer exists';
    END IF;
    RETURN QUERY SELECT v_existing_resource, v_policy_version;
    RETURN;
  END IF;

  SELECT pr.requested_by, pr.status INTO v_requester, v_status
  FROM public.purchase_requests pr
  WHERE pr.id = p_request_id AND pr.company_id = p_company_id
  FOR UPDATE;
  IF NOT FOUND OR v_requester IS DISTINCT FROM p_actor_id OR v_status <> 'draft' THEN
    RAISE EXCEPTION 'Only the original requester may submit their own draft purchase request';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.update'
      AND g.effect = 'deny'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= now())
      AND (g.valid_until IS NULL OR now() < g.valid_until)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
  ) THEN
    RAISE EXCEPTION 'Purchase-request submission is explicitly denied by company policy';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.update'
      AND g.effect = 'allow'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= now())
      AND (g.valid_until IS NULL OR now() < g.valid_until)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
  ) THEN
    RAISE EXCEPTION 'No active explicit permission grant for purchase-request submission';
  END IF;

  RETURN QUERY SELECT NULL::uuid, v_policy_version;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_record_purchase_request_submit_command(
  p_company_id uuid,
  p_actor_id uuid,
  p_request_id uuid,
  p_idempotency_key uuid,
  p_payload jsonb,
  p_policy_version integer
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
DECLARE
  v_current_policy_version integer;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested procurement actor';
  END IF;
  SELECT v.policy_version INTO v_current_policy_version
  FROM public.palma_company_policy_versions v
  WHERE v.company_id = p_company_id FOR SHARE;
  IF NOT FOUND OR v_current_policy_version <> p_policy_version THEN
    RAISE EXCEPTION 'Company policy changed while recording the procurement command';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_requests pr
    WHERE pr.id = p_request_id
      AND pr.company_id = p_company_id
      AND pr.requested_by = p_actor_id
      AND pr.status = 'submitted'
  ) THEN
    RAISE EXCEPTION 'Submitted request does not match the authenticated requester';
  END IF;
  INSERT INTO public.palma_domain_command_receipts (
    company_id, actor_id, command_id, idempotency_key, payload, resource_id, policy_version
  ) VALUES (
    p_company_id, p_actor_id, 'procurement.request.submit',
    p_idempotency_key, p_payload, p_request_id, p_policy_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_submit_purchase_request_authenticated(
  p_company_id uuid,
  p_actor_id uuid,
  p_request_id uuid,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
DECLARE
  v_payload jsonb;
  v_existing_resource uuid;
  v_policy_version integer;
  v_resource_id uuid;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested procurement actor';
  END IF;
  IF p_company_id IS NULL OR p_request_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Invalid purchase-request submission command input';
  END IF;

  v_payload := jsonb_build_object('request_id', p_request_id::text);
  SELECT p.existing_resource_id, p.policy_version
  INTO v_existing_resource, v_policy_version
  FROM public.palma_prepare_purchase_request_submit_command(
    p_company_id, p_actor_id, p_request_id, p_idempotency_key, v_payload
  ) p;

  IF v_existing_resource IS NOT NULL THEN
    RETURN v_existing_resource;
  END IF;

  -- This narrow SECURITY DEFINER command duplicates the requester-only
  -- subset of the captured UPDATE policy and revokes direct human UPDATE.
  UPDATE public.purchase_requests
  SET status = 'submitted'
  WHERE id = p_request_id
    AND company_id = p_company_id
    AND requested_by = p_actor_id
    AND status = 'draft'
  RETURNING id INTO v_resource_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase request changed before submission; refresh and retry';
  END IF;

  PERFORM public.palma_record_purchase_request_submit_command(
    p_company_id, p_actor_id, p_request_id, p_idempotency_key, v_payload, v_policy_version
  );
  RETURN v_resource_id;
END;
$$;

REVOKE ALL ON FUNCTION public.palma_prepare_purchase_request_submit_command(uuid,uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_record_purchase_request_submit_command(uuid,uuid,uuid,uuid,jsonb,integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_submit_purchase_request_authenticated(uuid,uuid,uuid,uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.palma_submit_purchase_request_authenticated(uuid,uuid,uuid,uuid) TO authenticated;

COMMIT;
