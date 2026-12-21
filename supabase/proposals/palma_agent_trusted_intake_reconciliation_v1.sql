-- PALMA trusted agent intake and reconciliation API v1
-- DESIGN PROPOSAL ONLY. Requires the operation, manifest and transaction API proposals.
-- The application must authenticate the human, resolve membership/grants, evaluate
-- permission and derive all actor/tenant fields before calling these service-only RPCs.
-- No production migration or runtime endpoint is authorized by this file.

BEGIN;

CREATE OR REPLACE FUNCTION public.palma_agent_create_operation(
  p_company_id uuid,
  p_requested_by uuid,
  p_agent_principal text,
  p_permission_id text,
  p_action_type text,
  p_resource_type text,
  p_resource_id text,
  p_action_digest text,
  p_action_payload jsonb,
  p_expected_resource_version text,
  p_expected_policy_version bigint,
  p_idempotency_key text,
  p_risk_tier text,
  p_approval_required boolean,
  p_expires_at timestamptz
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_create$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_current_policy_version integer;
  v_member_role text;
  v_permission public.palma_permission_catalog%ROWTYPE;
BEGIN
  IF p_company_id IS NULL OR p_requested_by IS NULL
     OR p_agent_principal IS NULL OR length(btrim(p_agent_principal)) NOT BETWEEN 1 AND 160
     OR p_permission_id IS NULL OR length(btrim(p_permission_id)) NOT BETWEEN 1 AND 160
     OR p_action_type IS NULL OR length(btrim(p_action_type)) NOT BETWEEN 1 AND 160
     OR p_resource_type IS NULL OR length(btrim(p_resource_type)) NOT BETWEEN 1 AND 120
     OR p_resource_id IS NULL OR length(btrim(p_resource_id)) NOT BETWEEN 1 AND 200
     OR p_action_digest IS NULL OR p_action_digest !~ '^[0-9a-f]{64}$'
     OR p_action_payload IS NULL OR jsonb_typeof(p_action_payload) <> 'object'
     OR octet_length(p_action_payload::text) > 65536
     OR p_expected_resource_version IS NULL OR length(btrim(p_expected_resource_version)) NOT BETWEEN 1 AND 200
     OR p_expected_policy_version IS NULL OR p_expected_policy_version < 1
     OR p_idempotency_key IS NULL OR length(btrim(p_idempotency_key)) NOT BETWEEN 16 AND 200
     OR p_risk_tier IS NULL OR p_risk_tier NOT IN ('low','medium','high','critical')
     OR p_approval_required IS NULL
     OR p_expires_at IS NULL OR p_expires_at <= v_now
     OR p_expires_at > v_now + interval '24 hours' THEN
    RAISE EXCEPTION 'Invalid trusted agent operation envelope' USING ERRCODE = '22023';
  END IF;

  SELECT policy_version INTO v_current_policy_version
  FROM public.palma_company_policy_versions
  WHERE company_id = p_company_id
  FOR SHARE;
  IF NOT FOUND OR v_current_policy_version::bigint <> p_expected_policy_version THEN
    RAISE EXCEPTION 'Current permission policy changed; operation must be re-authorized' USING ERRCODE = '42501';
  END IF;

  SELECT role INTO v_member_role
  FROM public.company_memberships
  WHERE company_id = p_company_id AND user_id = p_requested_by AND active = true
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operation requester is not an active company member' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_permission
  FROM public.palma_permission_catalog
  WHERE permission_id = p_permission_id;
  IF NOT FOUND
     OR v_permission.risk <> p_risk_tier
     OR (v_permission.approval_mode <> 'none') <> p_approval_required THEN
    RAISE EXCEPTION 'Operation permission metadata does not match the canonical catalog' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id AND g.permission_id = p_permission_id
      AND g.effect = 'allow'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_member_role))
  ) OR EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = p_company_id AND g.permission_id = p_permission_id
      AND g.effect = 'deny'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_member_role))
  ) THEN
    RAISE EXCEPTION 'Current permission grant is absent, expired or explicitly denied' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.palma_agent_operations (
    company_id, requested_by, agent_principal, permission_id, action_type,
    resource_type, resource_id, action_digest, action_payload,
    expected_resource_version, expected_policy_version, idempotency_key,
    risk_tier, approval_required, status, expires_at
  ) VALUES (
    p_company_id, p_requested_by, p_agent_principal, p_permission_id, p_action_type,
    p_resource_type, p_resource_id, p_action_digest, p_action_payload,
    p_expected_resource_version, p_expected_policy_version, p_idempotency_key,
    p_risk_tier, p_approval_required,
    CASE WHEN p_approval_required THEN 'awaiting_approval' ELSE 'ready' END,
    p_expires_at
  )
  ON CONFLICT (company_id, requested_by, agent_principal, idempotency_key) DO NOTHING
  RETURNING * INTO v_op;

  IF NOT FOUND THEN
    SELECT * INTO v_op
    FROM public.palma_agent_operations
    WHERE company_id = p_company_id
      AND requested_by = p_requested_by
      AND agent_principal = p_agent_principal
      AND idempotency_key = p_idempotency_key
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Idempotent operation could not be resolved' USING ERRCODE = '40001';
    END IF;
    IF v_op.action_digest <> p_action_digest THEN
      RAISE EXCEPTION 'Idempotency key was reused for a different action' USING ERRCODE = '23505';
    END IF;
    RETURN v_op;
  END IF;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    actor_user_id, agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_op.operation_id, v_op.company_id, 1, 'created', 'user',
    v_op.requested_by, v_op.agent_principal, NULL, v_op.status,
    jsonb_build_object(
      'action_digest', v_op.action_digest,
      'permission_id', v_op.permission_id,
      'risk_tier', v_op.risk_tier,
      'approval_required', v_op.approval_required
    ), v_now
  );
  RETURN v_op;
END;
$agent_create$;

CREATE OR REPLACE FUNCTION public.palma_agent_submit_approval(
  p_operation_id uuid,
  p_action_digest text,
  p_approved_by uuid,
  p_approval_permission_id text,
  p_decision text,
  p_reason text,
  p_expires_at timestamptz
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_approval$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_sequence bigint;
  v_current_policy_version integer;
  v_approver_role text;
  v_requester_role text;
BEGIN
  IF p_operation_id IS NULL OR p_action_digest IS NULL
     OR p_action_digest !~ '^[0-9a-f]{64}$'
     OR p_approved_by IS NULL
     OR p_approval_permission_id IS NULL OR length(btrim(p_approval_permission_id)) NOT BETWEEN 1 AND 160
     OR p_decision IS NULL OR p_decision NOT IN ('approved','rejected')
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 2000
     OR p_expires_at IS NULL THEN
    RAISE EXCEPTION 'Invalid exact-action approval decision' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_op
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Agent operation not found' USING ERRCODE = 'P0002'; END IF;

  IF v_op.status <> 'awaiting_approval'
     OR v_op.expires_at <= v_now
     OR v_op.action_digest <> p_action_digest
     OR v_op.requested_by = p_approved_by
     OR p_expires_at <= v_now
     OR p_expires_at > v_op.expires_at THEN
    RAISE EXCEPTION 'Approval is stale, self-approved, mismatched or outside operation scope' USING ERRCODE = '42501';
  END IF;

  SELECT policy_version INTO v_current_policy_version
  FROM public.palma_company_policy_versions
  WHERE company_id = v_op.company_id
  FOR SHARE;
  IF NOT FOUND OR v_current_policy_version::bigint <> v_op.expected_policy_version THEN
    RAISE EXCEPTION 'Current permission policy changed; approval must be re-authorized' USING ERRCODE = '42501';
  END IF;

  SELECT role INTO v_approver_role
  FROM public.company_memberships
  WHERE company_id = v_op.company_id AND user_id = p_approved_by AND active = true
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Approver is not an active company member' USING ERRCODE = '42501'; END IF;

  SELECT role INTO v_requester_role
  FROM public.company_memberships
  WHERE company_id = v_op.company_id AND user_id = v_op.requested_by AND active = true
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Requester is no longer an active company member' USING ERRCODE = '42501'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id AND g.permission_id = v_op.permission_id
      AND g.effect = 'allow'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = v_op.requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_requester_role))
  ) OR EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id AND g.permission_id = v_op.permission_id
      AND g.effect = 'deny'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = v_op.requested_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_requester_role))
  ) THEN
    RAISE EXCEPTION 'Requester permission grant is absent, expired or explicitly denied' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id AND g.permission_id = p_approval_permission_id
      AND g.effect = 'allow'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_approved_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_approver_role))
  ) OR EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    WHERE g.company_id = v_op.company_id AND g.permission_id = p_approval_permission_id
      AND g.effect = 'deny'
      AND (g.valid_from IS NULL OR g.valid_from <= v_now)
      AND (g.valid_until IS NULL OR g.valid_until > v_now)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id)
      AND ((g.subject_type = 'user' AND g.subject_user_id = p_approved_by)
        OR (g.subject_type = 'role' AND g.subject_role = v_approver_role))
  ) THEN
    RAISE EXCEPTION 'Approver permission grant is absent, expired or explicitly denied' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.palma_agent_approvals (
    operation_id, company_id, action_digest, requested_by, approved_by,
    approval_permission_id, decision, reason, policy_version, decided_at, expires_at
  ) VALUES (
    v_op.operation_id, v_op.company_id, v_op.action_digest, v_op.requested_by,
    p_approved_by, p_approval_permission_id, p_decision, btrim(p_reason),
    v_op.expected_policy_version, v_now, p_expires_at
  );

  UPDATE public.palma_agent_operations
  SET status = CASE WHEN p_decision = 'approved' THEN 'ready' ELSE 'rejected' END,
      completed_at = CASE WHEN p_decision = 'rejected' THEN v_now ELSE NULL END
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_op;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.palma_agent_operation_events
  WHERE operation_id = p_operation_id;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    actor_user_id, agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_op.operation_id, v_op.company_id, v_sequence,
    CASE WHEN p_decision = 'approved' THEN 'approved' ELSE 'rejected' END,
    'user', p_approved_by, v_op.agent_principal, 'awaiting_approval',
    v_op.status,
    jsonb_build_object(
      'action_digest', v_op.action_digest,
      'approval_permission_id', p_approval_permission_id,
      'approval_id', (SELECT approval_id FROM public.palma_agent_approvals WHERE operation_id = v_op.operation_id),
      'reason', btrim(p_reason)
    ), v_now
  );
  RETURN v_op;
END;
$agent_approval$;

CREATE OR REPLACE FUNCTION public.palma_agent_reconcile_operation(
  p_operation_id uuid,
  p_outcome text,
  p_authority text,
  p_evidence_reference text
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_reconcile$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_sequence bigint;
  v_target_status text;
  v_event_type text;
BEGIN
  IF p_operation_id IS NULL
     OR p_outcome IS NULL OR p_outcome NOT IN ('no_effect_confirmed','effect_observed','unresolved')
     OR p_authority IS NULL OR length(btrim(p_authority)) NOT BETWEEN 1 AND 160
     OR p_evidence_reference IS NULL OR length(btrim(p_evidence_reference)) NOT BETWEEN 1 AND 1000 THEN
    RAISE EXCEPTION 'Invalid authoritative reconciliation result' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_op
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Agent operation not found' USING ERRCODE = 'P0002'; END IF;
  IF v_op.status <> 'unknown_requires_reconciliation' THEN
    RAISE EXCEPTION 'Only quarantined unknown operations can be reconciled' USING ERRCODE = '55000';
  END IF;

  v_target_status := CASE p_outcome
    WHEN 'no_effect_confirmed' THEN 'reconciled_no_effect'
    WHEN 'effect_observed' THEN 'manual_review'
    ELSE 'unknown_requires_reconciliation'
  END;
  v_event_type := CASE p_outcome
    WHEN 'no_effect_confirmed' THEN 'reconciliation_no_effect'
    WHEN 'effect_observed' THEN 'manual_review_required'
    ELSE 'outcome_unknown'
  END;

  UPDATE public.palma_agent_operations
  SET status = v_target_status,
      completed_at = CASE WHEN v_target_status = 'manual_review' THEN v_now ELSE NULL END,
      last_error_code = CASE WHEN p_outcome = 'unresolved' THEN 'RECONCILIATION_UNRESOLVED' ELSE NULL END
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_op;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.palma_agent_operation_events
  WHERE operation_id = p_operation_id;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_op.operation_id, v_op.company_id, v_sequence, v_event_type, 'system',
    v_op.agent_principal, 'unknown_requires_reconciliation', v_op.status,
    jsonb_build_object(
      'outcome', p_outcome,
      'authority', btrim(p_authority),
      'evidence_reference', btrim(p_evidence_reference),
      'automatic_retry_permitted', false
    ), v_now
  );
  RETURN v_op;
END;
$agent_reconcile$;

REVOKE ALL ON FUNCTION public.palma_agent_create_operation(uuid,uuid,text,text,text,text,text,text,jsonb,text,bigint,text,text,boolean,timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_submit_approval(uuid,text,uuid,text,text,text,timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_reconcile_operation(uuid,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_create_operation(uuid,uuid,text,text,text,text,text,text,jsonb,text,bigint,text,text,boolean,timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_submit_approval(uuid,text,uuid,text,text,text,timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_reconcile_operation(uuid,text,text,text) TO service_role;

COMMIT;
