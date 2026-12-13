-- PALMA first transactional procurement command.
-- PROPOSAL ONLY: apply after the v1 permission registry and v2 actor-binding
-- proposals, and only in the disposable PostgreSQL reconstruction.
BEGIN;

CREATE TABLE public.palma_domain_command_receipts (
  receipt_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  command_id text NOT NULL CHECK (command_id = 'procurement.request.create'),
  idempotency_key uuid NOT NULL,
  payload jsonb NOT NULL,
  resource_id uuid NOT NULL,
  policy_version integer NOT NULL CHECK (policy_version > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, actor_id, command_id, idempotency_key)
);

ALTER TABLE public.palma_domain_command_receipts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.palma_domain_command_receipts FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER palma_domain_command_receipts_immutable
BEFORE UPDATE OR DELETE ON public.palma_domain_command_receipts
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();

CREATE OR REPLACE FUNCTION public.palma_prepare_purchase_request_command(
  p_company_id uuid,
  p_actor_id uuid,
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
  v_policy_version integer;
  v_existing_payload jsonb;
  v_existing_resource uuid;
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested procurement actor';
  END IF;
  IF p_company_id IS NULL OR p_idempotency_key IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR (SELECT count(*) FROM jsonb_object_keys(p_payload)) <> 3
     OR NOT (p_payload ? 'purpose' AND p_payload ? 'estimated_total' AND p_payload ? 'currency')
     OR jsonb_typeof(p_payload->'purpose') <> 'string'
     OR length(trim(p_payload->>'purpose')) NOT BETWEEN 8 AND 1000
     OR jsonb_typeof(p_payload->'estimated_total') <> 'number'
     OR (p_payload->>'estimated_total')::numeric <= 0
     OR jsonb_typeof(p_payload->'currency') <> 'string'
     OR p_payload->>'currency' <> 'ETB' THEN
    RAISE EXCEPTION 'Invalid purchase-request command payload';
  END IF;

  SELECT m.role INTO v_role
  FROM public.company_memberships m
  WHERE m.company_id = p_company_id AND m.user_id = p_actor_id AND m.active
  FOR SHARE;
  IF v_role IS NULL OR v_role NOT IN ('founder_a','founder_b','finance','operations','sales') THEN
    RAISE EXCEPTION 'Actor is not authorised to create purchase requests for this company';
  END IF;

  -- Shared row lock allows concurrent commands but blocks policy-version
  -- updates/revocations until this command transaction commits.
  SELECT v.policy_version INTO v_policy_version
  FROM public.palma_company_policy_versions v
  WHERE v.company_id = p_company_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Company permission registry is not initialised';
  END IF;

  -- Serialize only duplicate retries; unrelated company commands can proceed.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_company_id::text || ':' || p_actor_id::text || ':procurement.request.create:' || p_idempotency_key::text,
    0
  ));

  SELECT r.payload, r.resource_id INTO v_existing_payload, v_existing_resource
  FROM public.palma_domain_command_receipts r
  WHERE r.company_id = p_company_id
    AND r.actor_id = p_actor_id
    AND r.command_id = 'procurement.request.create'
    AND r.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing_payload IS DISTINCT FROM p_payload THEN
      RAISE EXCEPTION 'Idempotency key was already used with a different purchase-request payload';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.purchase_requests pr
      WHERE pr.id = v_existing_resource
        AND pr.company_id = p_company_id
        AND pr.requested_by = p_actor_id
    ) THEN
      RAISE EXCEPTION 'The original purchase request no longer exists; submit a new command with a new idempotency key';
    END IF;
    RETURN QUERY SELECT v_existing_resource, v_policy_version;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.create'
      AND g.effect = 'deny'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= now())
      AND (g.valid_until IS NULL OR now() < g.valid_until)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
  ) THEN
    RAISE EXCEPTION 'Purchase-request creation is explicitly denied by company policy';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id
      AND g.permission_id = 'procurement.request.create'
      AND g.effect = 'allow'
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_actor_id)
        OR (g.subject_type = 'role' AND g.subject_role = v_role))
      AND (g.valid_from IS NULL OR g.valid_from <= now())
      AND (g.valid_until IS NULL OR now() < g.valid_until)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
  ) THEN
    RAISE EXCEPTION 'No active explicit permission grant for purchase-request creation';
  END IF;

  RETURN QUERY SELECT NULL::uuid, v_policy_version;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_record_purchase_request_command(
  p_company_id uuid,
  p_actor_id uuid,
  p_idempotency_key uuid,
  p_payload jsonb,
  p_policy_version integer,
  p_resource_id uuid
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
    WHERE pr.id = p_resource_id
      AND pr.company_id = p_company_id
      AND pr.requested_by = p_actor_id
      AND pr.status = 'draft'
      AND pr.approved_by IS NULL
      AND pr.approved_at IS NULL
      AND pr.purpose = p_payload->>'purpose'
      AND pr.estimated_total = (p_payload->>'estimated_total')::numeric
      AND pr.currency = (p_payload->>'currency')::char(3)
  ) THEN
    RAISE EXCEPTION 'Purchase-request command receipt does not match the created draft';
  END IF;
  INSERT INTO public.palma_domain_command_receipts (
    company_id, actor_id, command_id, idempotency_key, payload, resource_id, policy_version
  ) VALUES (
    p_company_id, p_actor_id, 'procurement.request.create',
    p_idempotency_key, p_payload, p_resource_id, p_policy_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_create_purchase_request_authenticated(
  p_company_id uuid,
  p_actor_id uuid,
  p_purpose text,
  p_estimated_total numeric,
  p_currency char(3),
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
  IF p_purpose IS NULL OR length(trim(p_purpose)) NOT BETWEEN 8 AND 1000
     OR p_estimated_total IS NULL OR p_estimated_total <= 0
     OR p_currency IS DISTINCT FROM 'ETB'::char(3)
     OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Invalid purchase-request command input';
  END IF;

  v_payload := jsonb_build_object(
    'purpose', trim(p_purpose),
    'estimated_total', p_estimated_total,
    'currency', 'ETB'
  );

  SELECT p.existing_resource_id, p.policy_version
  INTO v_existing_resource, v_policy_version
  FROM public.palma_prepare_purchase_request_command(
    p_company_id, p_actor_id, p_idempotency_key, v_payload
  ) p;

  IF v_existing_resource IS NOT NULL THEN
    RETURN v_existing_resource;
  END IF;

  -- SECURITY DEFINER is paired with an explicit replication of the existing
  -- purchase_requests INSERT policy in the locked prepare helper. Authenticated
  -- direct INSERT is revoked below, so this command is the only human write path.
  -- The existing decision trigger still enforces actor identity and draft state.
  INSERT INTO public.purchase_requests (
    company_id, requested_by, purpose, estimated_total, currency, status
  ) VALUES (
    p_company_id, p_actor_id, trim(p_purpose), p_estimated_total, 'ETB', 'draft'
  )
  RETURNING id INTO v_resource_id;

  PERFORM public.palma_record_purchase_request_command(
    p_company_id, p_actor_id, p_idempotency_key, v_payload, v_policy_version, v_resource_id
  );
  RETURN v_resource_id;
END;
$$;

REVOKE ALL ON FUNCTION public.palma_prepare_purchase_request_command(uuid,uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_record_purchase_request_command(uuid,uuid,uuid,jsonb,integer,uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE INSERT ON TABLE public.purchase_requests FROM authenticated;
REVOKE ALL ON FUNCTION public.palma_create_purchase_request_authenticated(uuid,uuid,text,numeric,char,uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.palma_create_purchase_request_authenticated(uuid,uuid,text,numeric,char,uuid) TO authenticated;

COMMIT;
