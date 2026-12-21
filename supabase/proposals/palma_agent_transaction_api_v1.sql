-- PALMA Agent Transaction API v1
-- DESIGN PROPOSAL ONLY. Apply only after the base schema proposal is validated
-- against a reconstructed disposable baseline. Never apply directly to production.
--
-- All functions are SECURITY INVOKER. EXECUTE is granted only to service_role.
-- Calls must be made by trusted server code after authenticating the human actor,
-- resolving tenant membership and permission grants, and validating current policy.

BEGIN;

-- Claim is a single transaction: lock operation, validate exact approval, increment
-- attempt + fencing generation, set lease, and append the event before commit.
-- Narrow SECURITY DEFINER lock helper: service_role may request a policy-version
-- lock without receiving direct SELECT privileges on the policy-version table.
CREATE OR REPLACE FUNCTION public.palma_agent_lock_current_policy_version(p_company_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $agent_policy_lock$
DECLARE
  v_policy_version integer;
BEGIN
  IF p_company_id IS NULL THEN
    RAISE EXCEPTION 'Company is required for policy lock' USING ERRCODE = '22023';
  END IF;
  SELECT policy_version INTO v_policy_version
  FROM public.palma_company_policy_versions
  WHERE company_id = p_company_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Company permission policy version is unavailable' USING ERRCODE = '42501';
  END IF;
  RETURN v_policy_version;
END;
$agent_policy_lock$;

REVOKE ALL ON FUNCTION public.palma_agent_lock_current_policy_version(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_lock_current_policy_version(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.palma_agent_claim_operation(
  p_operation_id uuid,
  p_worker_id text,
  p_lease_seconds integer DEFAULT 60
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_current_policy_version integer;
  v_member_role text;
  v_permission public.palma_permission_catalog%ROWTYPE;
BEGIN
  IF p_operation_id IS NULL
     OR p_worker_id IS NULL
     OR length(btrim(p_worker_id)) NOT BETWEEN 1 AND 160
     OR p_lease_seconds IS NULL
     OR p_lease_seconds NOT BETWEEN 10 AND 300 THEN
    RAISE EXCEPTION 'Invalid agent claim parameters' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_op
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Agent operation not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_op.status <> 'ready' THEN
    RAISE EXCEPTION 'Operation is not ready for a first claim' USING ERRCODE = '55000';
  END IF;

  IF v_op.expires_at <= v_now THEN
    RAISE EXCEPTION 'Operation has expired' USING ERRCODE = '55000';
  END IF;

  -- Revalidate current tenant policy and human membership at claim time.
  -- The shared policy-version lock serializes this check against permission
  -- changes, whose application takes an exclusive lock on the same row.
  v_current_policy_version := public.palma_agent_lock_current_policy_version(v_op.company_id);

  IF v_current_policy_version::bigint <> v_op.expected_policy_version THEN
    RAISE EXCEPTION 'Current permission policy changed; operation must be re-authorized' USING ERRCODE = '42501';
  END IF;

  SELECT role INTO v_member_role
  FROM public.company_memberships
  WHERE company_id = v_op.company_id
    AND user_id = v_op.requested_by
    AND active = true
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operation requester is no longer an active company member' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_permission
  FROM public.palma_permission_catalog
  WHERE permission_id = v_op.permission_id;

  IF NOT FOUND
     OR v_permission.risk <> v_op.risk_tier
     OR (v_permission.approval_mode <> 'none') <> v_op.approval_required THEN
    RAISE EXCEPTION 'Operation permission metadata no longer matches the canonical catalog' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id
      AND g.permission_id = v_op.permission_id
      AND g.effect = 'allow'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (
        SELECT 1 FROM public.palma_permission_revocations r
        WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
      )
      AND (
        (g.subject_type = 'user' AND g.subject_user_id = v_op.requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_member_role)
      )
  ) OR EXISTS (
    SELECT 1
    FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id
      AND g.permission_id = v_op.permission_id
      AND g.effect = 'deny'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (
        SELECT 1 FROM public.palma_permission_revocations r
        WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
      )
      AND (
        (g.subject_type = 'user' AND g.subject_user_id = v_op.requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_member_role)
      )
  ) THEN
    RAISE EXCEPTION 'Current permission grant is absent, expired or explicitly denied' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.palma_agent_postcondition_manifests pm
    WHERE pm.operation_id = v_op.operation_id
      AND pm.company_id = v_op.company_id
      AND pm.action_digest = v_op.action_digest
      AND pm.policy_version = v_op.expected_policy_version
      AND pm.manifest_status = 'sealed'
  ) THEN
    RAISE EXCEPTION 'A sealed action-bound postcondition manifest is required' USING ERRCODE = '55000';
  END IF;

  IF v_op.approval_required AND NOT EXISTS (
    SELECT 1
    FROM public.palma_agent_approvals ap
    JOIN public.company_memberships approver_membership
      ON approver_membership.company_id = ap.company_id
     AND approver_membership.user_id = ap.approved_by
     AND approver_membership.active = true
    WHERE ap.operation_id = v_op.operation_id
      AND ap.company_id = v_op.company_id
      AND ap.action_digest = v_op.action_digest
      AND ap.requested_by = v_op.requested_by
      AND ap.policy_version = v_op.expected_policy_version
      AND ap.decision = 'approved'
      AND ap.approved_by <> ap.requested_by
      AND ap.decided_at <= v_now
      AND ap.expires_at > v_now
      AND EXISTS (
        SELECT 1 FROM public.palma_permission_grants g
        WHERE g.company_id = ap.company_id
          AND g.permission_id = ap.approval_permission_id
          AND g.effect = 'allow'
          AND (g.valid_from IS NULL OR g.valid_from <= v_now)
          AND (g.valid_until IS NULL OR g.valid_until > v_now)
          AND NOT EXISTS (
            SELECT 1 FROM public.palma_permission_revocations r
            WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
          )
          AND (
            (g.subject_type = 'user' AND g.subject_user_id = ap.approved_by)
            OR (g.subject_type = 'role' AND g.subject_role = approver_membership.role)
          )
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.palma_permission_grants g
        WHERE g.company_id = ap.company_id
          AND g.permission_id = ap.approval_permission_id
          AND g.effect = 'deny'
          AND (g.valid_from IS NULL OR g.valid_from <= v_now)
          AND (g.valid_until IS NULL OR g.valid_until > v_now)
          AND NOT EXISTS (
            SELECT 1 FROM public.palma_permission_revocations r
            WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
          )
          AND (
            (g.subject_type = 'user' AND g.subject_user_id = ap.approved_by)
            OR (g.subject_type = 'role' AND g.subject_role = approver_membership.role)
          )
      )
  ) THEN
    RAISE EXCEPTION 'A current exact-action approval is required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.palma_agent_operations
  SET status = 'executing',
      execution_attempt = execution_attempt + 1,
      lease_generation = lease_generation + 1,
      lease_owner = p_worker_id,
      lease_expires_at = v_now + make_interval(secs => p_lease_seconds),
      started_at = COALESCE(started_at, v_now)
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_op;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type,
    actor_kind, agent_principal, from_status, to_status, details, created_at
  )
  SELECT
    v_op.operation_id, v_op.company_id,
    COALESCE(MAX(sequence_no), 0) + 1,
    'execution_claimed', 'agent', v_op.agent_principal,
    'ready', 'executing',
    jsonb_build_object(
      'worker_id', p_worker_id,
      'lease_generation', v_op.lease_generation,
      'execution_attempt', v_op.execution_attempt,
      'lease_expires_at', v_op.lease_expires_at
    ),
    v_now
  FROM public.palma_agent_operation_events
  WHERE operation_id = v_op.operation_id;

  RETURN v_op;
END;
$$;

-- A worker can finalize only while it owns the current, unexpired fencing token.
-- Success requires passing, persisted evidence for every required postcondition.
DROP FUNCTION IF EXISTS public.palma_agent_complete_operation(uuid, text, bigint, text[]);
DROP FUNCTION IF EXISTS public.palma_agent_finish_execution(uuid, text, text, bigint, text, text, text);
DROP FUNCTION IF EXISTS public.palma_agent_mark_expired_lease_unknown(uuid, bigint);

CREATE OR REPLACE FUNCTION public.palma_agent_complete_operation(
  p_operation_id uuid,
  p_worker_id text,
  p_lease_generation bigint
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_complete$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_manifest public.palma_agent_postcondition_manifests%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_verified_postconditions jsonb;
BEGIN
  IF p_operation_id IS NULL
     OR p_worker_id IS NULL
     OR length(btrim(p_worker_id)) NOT BETWEEN 1 AND 160
     OR p_lease_generation IS NULL
     OR p_lease_generation < 1 THEN
    RAISE EXCEPTION 'Invalid agent completion parameters' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_op
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Agent operation not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_op.status <> 'executing'
     OR v_op.lease_owner <> p_worker_id
     OR v_op.lease_generation <> p_lease_generation
     OR v_op.lease_expires_at IS NULL
     OR v_op.lease_expires_at <= v_now THEN
    RAISE EXCEPTION 'Worker lease is absent, expired or fenced out' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_manifest
  FROM public.palma_agent_postcondition_manifests pm
  WHERE pm.operation_id = v_op.operation_id
    AND pm.company_id = v_op.company_id
    AND pm.action_digest = v_op.action_digest
    AND pm.policy_version = v_op.expected_policy_version
    AND pm.manifest_status = 'sealed'
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'A sealed action-bound postcondition manifest is required' USING ERRCODE = '55000';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.palma_agent_required_postconditions pc
    WHERE pc.manifest_id = v_manifest.manifest_id
      AND pc.required = true
  ) THEN
    RAISE EXCEPTION 'Sealed postcondition manifest contains no required checks' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.palma_agent_required_postconditions pc
    WHERE pc.manifest_id = v_manifest.manifest_id
      AND pc.required = true
      AND NOT EXISTS (
        SELECT 1
        FROM public.palma_agent_evidence ev
        WHERE ev.operation_id = v_op.operation_id
          AND ev.company_id = v_op.company_id
          AND ev.postcondition_id = pc.postcondition_id
          AND ev.attempt_no = v_op.execution_attempt
          AND ev.passed = true
          AND ev.verifier_id = pc.verifier_id
          AND ev.verifier_version = pc.verifier_version
          AND ev.verified_at <= v_now
      )
  ) THEN
    RAISE EXCEPTION 'Required manifest postcondition evidence is missing, stale or failed' USING ERRCODE = '55000';
  END IF;

  SELECT jsonb_agg(pc.postcondition_id ORDER BY pc.postcondition_id)
  INTO v_verified_postconditions
  FROM public.palma_agent_required_postconditions pc
  WHERE pc.manifest_id = v_manifest.manifest_id
    AND pc.required = true;

  UPDATE public.palma_agent_operations
  SET status = 'succeeded',
      lease_owner = NULL,
      lease_expires_at = NULL,
      completed_at = v_now
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_op;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type,
    actor_kind, agent_principal, from_status, to_status, details, created_at
  )
  SELECT
    v_op.operation_id, v_op.company_id,
    COALESCE(MAX(sequence_no), 0) + 1,
    'execution_succeeded', 'agent', v_op.agent_principal,
    'executing', 'succeeded',
    jsonb_build_object(
      'lease_generation', p_lease_generation,
      'manifest_version', v_manifest.manifest_version,
      'manifest_digest', v_manifest.manifest_digest,
      'verified_postconditions', v_verified_postconditions
    ),
    v_now
  FROM public.palma_agent_operation_events
  WHERE operation_id = v_op.operation_id;

  RETURN v_op;
END;
$agent_complete$;

-- An expired lease is not reclaimed for execution. It is moved to reconciliation.
-- This prevents a second worker from repeating a side effect whose outcome is unknown.
CREATE OR REPLACE FUNCTION public.palma_agent_mark_unknown(
  p_operation_id uuid
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_previous_worker text;
BEGIN
  IF p_operation_id IS NULL THEN
    RAISE EXCEPTION 'Operation ID is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_op
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Agent operation not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_op.status <> 'executing'
     OR v_op.lease_expires_at IS NULL
     OR v_op.lease_expires_at > v_now THEN
    RAISE EXCEPTION 'Only an expired executing lease can be marked unknown' USING ERRCODE = '55000';
  END IF;

  v_previous_worker := v_op.lease_owner;

  UPDATE public.palma_agent_operations
  SET status = 'unknown_requires_reconciliation',
      lease_owner = NULL,
      lease_expires_at = NULL,
      last_error_code = 'LEASE_EXPIRED_OUTCOME_UNKNOWN'
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_op;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type,
    actor_kind, from_status, to_status, details, created_at
  )
  SELECT
    v_op.operation_id, v_op.company_id,
    COALESCE(MAX(sequence_no), 0) + 1,
    'outcome_unknown', 'system',
    'executing', 'unknown_requires_reconciliation',
    jsonb_build_object(
      'previous_worker_id', v_previous_worker,
      'lease_generation', v_op.lease_generation,
      'reason', 'lease_expired_no_authoritative_outcome'
    ),
    v_now
  FROM public.palma_agent_operation_events
  WHERE operation_id = v_op.operation_id;

  RETURN v_op;
END;
$$;

REVOKE ALL ON FUNCTION public.palma_agent_claim_operation(uuid, text, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_complete_operation(uuid, text, bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_mark_unknown(uuid) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.palma_agent_claim_operation(uuid, text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_complete_operation(uuid, text, bigint) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_mark_unknown(uuid) TO service_role;

COMMIT;
