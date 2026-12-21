-- PALMA Durable Agent Transaction Control v1
-- DESIGN PROPOSAL ONLY. Do not apply to production.
-- Requires companies/company_memberships/auth.users and the PALMA permission registry baseline.
-- No agent runtime or production endpoint is authorized by this proposal.

BEGIN;

CREATE TABLE public.palma_agent_operations (
  operation_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  agent_principal text NOT NULL CHECK (length(btrim(agent_principal)) BETWEEN 1 AND 160),
  permission_id text NOT NULL CHECK (length(btrim(permission_id)) BETWEEN 1 AND 160),
  action_type text NOT NULL CHECK (length(btrim(action_type)) BETWEEN 1 AND 160),
  resource_type text NOT NULL CHECK (length(btrim(resource_type)) BETWEEN 1 AND 120),
  resource_id text NOT NULL CHECK (length(btrim(resource_id)) BETWEEN 1 AND 200),
  action_digest text NOT NULL CHECK (action_digest ~ '^[0-9a-f]{64}$'),
  action_payload jsonb NOT NULL CHECK (
    jsonb_typeof(action_payload) = 'object'
    AND octet_length(action_payload::text) <= 65536
  ),
  expected_resource_version text NOT NULL CHECK (length(btrim(expected_resource_version)) BETWEEN 1 AND 200),
  expected_policy_version bigint NOT NULL CHECK (expected_policy_version > 0),
  idempotency_key text NOT NULL CHECK (length(btrim(idempotency_key)) BETWEEN 16 AND 200),
  risk_tier text NOT NULL CHECK (risk_tier IN ('low','medium','high','critical')),
  approval_required boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'created' CHECK (status IN (
    'created','awaiting_approval','ready','executing','succeeded',
    'failed_no_effect','unknown_requires_reconciliation',
    'reconciled_no_effect','manual_review','rejected','expired'
  )),
  execution_attempt integer NOT NULL DEFAULT 0 CHECK (execution_attempt >= 0),
  lease_owner text,
  lease_expires_at timestamptz,
  lease_generation bigint NOT NULL DEFAULT 0 CHECK (lease_generation >= 0),
  result_reference text,
  last_error_code text,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  started_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (operation_id, company_id, action_digest),
  UNIQUE (operation_id, company_id, action_digest, expected_policy_version),
  UNIQUE (operation_id, company_id),
  UNIQUE (operation_id, company_id, action_digest, requested_by, expected_policy_version),
  UNIQUE (company_id, requested_by, agent_principal, idempotency_key),
  CHECK (expires_at > created_at),
  CHECK (
    (status IN ('succeeded','rejected','expired','manual_review') AND completed_at IS NOT NULL)
    OR status NOT IN ('succeeded','rejected','expired','manual_review')
  ),
  CHECK (
    (lease_owner IS NULL AND lease_expires_at IS NULL)
    OR (lease_owner IS NOT NULL AND lease_expires_at IS NOT NULL)
  )
);

COMMENT ON TABLE public.palma_agent_operations IS
  'Durable, tenant-scoped agent operation envelope and state. Writes are server-only; never store credentials or raw secrets in action_payload.';
COMMENT ON COLUMN public.palma_agent_operations.idempotency_key IS
  'Unique within company, requesting user and agent principal. On conflict the server must compare action_digest and reject key reuse for a different action.';
COMMENT ON COLUMN public.palma_agent_operations.lease_generation IS
  'Monotonic fencing generation for executor leases; every claim/reclaim increments it atomically.';

CREATE INDEX palma_agent_operations_company_status_created_idx
  ON public.palma_agent_operations (company_id, status, created_at DESC);
CREATE INDEX palma_agent_operations_company_resource_idx
  ON public.palma_agent_operations (company_id, resource_type, resource_id, created_at DESC);
CREATE INDEX palma_agent_operations_expiry_idx
  ON public.palma_agent_operations (expires_at)
  WHERE status IN ('created','awaiting_approval','ready','executing');

CREATE TABLE public.palma_agent_approvals (
  approval_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  operation_id uuid NOT NULL,
  company_id uuid NOT NULL,
  action_digest text NOT NULL CHECK (action_digest ~ '^[0-9a-f]{64}$'),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approval_permission_id text NOT NULL REFERENCES public.palma_permission_catalog(permission_id) ON DELETE RESTRICT,
  decision text NOT NULL CHECK (decision IN ('approved','rejected')),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 2000),
  policy_version bigint NOT NULL CHECK (policy_version > 0),
  decided_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  FOREIGN KEY (operation_id, company_id, action_digest, requested_by, policy_version)
    REFERENCES public.palma_agent_operations(operation_id, company_id, action_digest, requested_by, expected_policy_version)
    ON DELETE RESTRICT,
  UNIQUE (operation_id),
  CHECK (requested_by <> approved_by),
  CHECK (expires_at > decided_at)
);

COMMENT ON TABLE public.palma_agent_approvals IS
  'Immutable, exact-action human approval or rejection. Records the exact approval permission ID; the database revalidates current membership, approver permission, policy and maker-checker rules.';

CREATE TABLE public.palma_agent_operation_events (
  event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  operation_id uuid NOT NULL,
  company_id uuid NOT NULL,
  sequence_no bigint NOT NULL CHECK (sequence_no > 0),
  event_type text NOT NULL CHECK (event_type IN (
    'created','policy_allowed','policy_denied','approval_requested',
    'approved','rejected','execution_claimed','execution_started',
    'execution_succeeded','execution_failed_no_effect',
    'outcome_unknown','reconciliation_succeeded',
    'reconciliation_no_effect','manual_review_required',
    'expired','postcondition_verified'
  )),
  actor_kind text NOT NULL CHECK (actor_kind IN ('user','agent','system')),
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  agent_principal text,
  from_status text,
  to_status text,
  details jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (
    jsonb_typeof(details) = 'object' AND octet_length(details::text) <= 16384
  ),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (operation_id, company_id)
    REFERENCES public.palma_agent_operations(operation_id, company_id)
    ON DELETE RESTRICT,
  UNIQUE (operation_id, sequence_no),
  CHECK (
    (actor_kind = 'user' AND actor_user_id IS NOT NULL)
    OR (actor_kind IN ('agent','system') AND actor_user_id IS NULL)
  )
);

CREATE INDEX palma_agent_operation_events_company_time_idx
  ON public.palma_agent_operation_events (company_id, created_at DESC);

CREATE TABLE public.palma_agent_evidence (
  evidence_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  operation_id uuid NOT NULL,
  company_id uuid NOT NULL,
  postcondition_id text NOT NULL CHECK (length(btrim(postcondition_id)) BETWEEN 1 AND 160),
  attempt_no integer NOT NULL CHECK (attempt_no > 0),
  passed boolean NOT NULL,
  verifier_id text NOT NULL CHECK (length(btrim(verifier_id)) BETWEEN 1 AND 160),
  verifier_version text NOT NULL CHECK (length(btrim(verifier_version)) BETWEEN 1 AND 80),
  evidence_reference text NOT NULL CHECK (length(btrim(evidence_reference)) BETWEEN 1 AND 1000),
  evidence_digest text CHECK (evidence_digest IS NULL OR evidence_digest ~ '^[0-9a-f]{64}$'),
  verified_at timestamptz NOT NULL DEFAULT now(),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (
    jsonb_typeof(metadata) = 'object' AND octet_length(metadata::text) <= 16384
  ),
  FOREIGN KEY (operation_id, company_id)
    REFERENCES public.palma_agent_operations(operation_id, company_id)
    ON DELETE RESTRICT,
  UNIQUE (operation_id, postcondition_id, attempt_no)
);

CREATE INDEX palma_agent_evidence_company_operation_idx
  ON public.palma_agent_evidence (company_id, operation_id, verified_at DESC);

-- Immutable tables reject UPDATE and DELETE. Corrections are new events/evidence.
CREATE OR REPLACE FUNCTION public.palma_agent_reject_immutable_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'PALMA agent evidence and approval records are append-only';
END;
$$;

CREATE TRIGGER palma_agent_approvals_immutable
BEFORE UPDATE OR DELETE ON public.palma_agent_approvals
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_reject_immutable_mutation();

CREATE TRIGGER palma_agent_operation_events_immutable
BEFORE UPDATE OR DELETE ON public.palma_agent_operation_events
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_reject_immutable_mutation();

CREATE TRIGGER palma_agent_evidence_immutable
BEFORE UPDATE OR DELETE ON public.palma_agent_evidence
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_reject_immutable_mutation();

-- Immutable identity/action fields and an explicit, fail-closed state machine.
CREATE OR REPLACE FUNCTION public.palma_agent_guard_operation_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_transition_allowed boolean := false;
BEGIN
  IF ROW(
    NEW.operation_id, NEW.company_id, NEW.requested_by, NEW.agent_principal,
    NEW.permission_id, NEW.action_type, NEW.resource_type, NEW.resource_id,
    NEW.action_digest, NEW.action_payload, NEW.expected_resource_version,
    NEW.expected_policy_version, NEW.idempotency_key, NEW.risk_tier,
    NEW.approval_required, NEW.created_at, NEW.expires_at
  ) IS DISTINCT FROM ROW(
    OLD.operation_id, OLD.company_id, OLD.requested_by, OLD.agent_principal,
    OLD.permission_id, OLD.action_type, OLD.resource_type, OLD.resource_id,
    OLD.action_digest, OLD.action_payload, OLD.expected_resource_version,
    OLD.expected_policy_version, OLD.idempotency_key, OLD.risk_tier,
    OLD.approval_required, OLD.created_at, OLD.expires_at
  ) THEN
    RAISE EXCEPTION 'PALMA agent action identity and payload are immutable';
  END IF;

  v_transition_allowed :=
    (OLD.status = 'created' AND NEW.status IN ('awaiting_approval','ready','rejected','expired')) OR
    (OLD.status = 'awaiting_approval' AND NEW.status IN ('ready','rejected','expired')) OR
    (OLD.status = 'ready' AND NEW.status IN ('executing','expired')) OR
    (OLD.status = 'executing' AND NEW.status IN ('succeeded','failed_no_effect','unknown_requires_reconciliation')) OR
    (OLD.status = 'unknown_requires_reconciliation' AND NEW.status IN ('succeeded','reconciled_no_effect','manual_review')) OR
    (OLD.status = 'failed_no_effect' AND NEW.status = 'reconciled_no_effect') OR
    (OLD.status = 'reconciled_no_effect' AND NEW.status = 'ready');

  IF OLD.status IS DISTINCT FROM NEW.status AND NOT v_transition_allowed THEN
    RAISE EXCEPTION 'Invalid PALMA agent operation state transition: % -> %', OLD.status, NEW.status;
  END IF;

  IF NEW.execution_attempt < OLD.execution_attempt OR NEW.lease_generation < OLD.lease_generation THEN
    RAISE EXCEPTION 'PALMA agent execution counters cannot decrease';
  END IF;

  IF NEW.status = 'executing' AND NEW.execution_attempt < OLD.execution_attempt + 1 THEN
    RAISE EXCEPTION 'Claiming execution must increment execution_attempt';
  END IF;

  IF NEW.status IN ('succeeded','rejected','expired','manual_review') AND NEW.completed_at IS NULL THEN
    RAISE EXCEPTION 'Terminal operation states require completed_at';
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER palma_agent_operations_guard_update
BEFORE UPDATE ON public.palma_agent_operations
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_guard_operation_update();

-- Tenant reads only. No direct writes for anon/authenticated; trusted server
-- handlers use a server-only credential and still enforce application policy.
ALTER TABLE public.palma_agent_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_operations FORCE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_approvals FORCE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_operation_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_operation_events FORCE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_evidence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_evidence FORCE ROW LEVEL SECURITY;

CREATE POLICY palma_agent_operations_scoped_read
ON public.palma_agent_operations FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = palma_agent_operations.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (m.role IN ('founder_a','finance') OR palma_agent_operations.requested_by = (SELECT auth.uid()))
));

CREATE POLICY palma_agent_approvals_scoped_read
ON public.palma_agent_approvals FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = palma_agent_approvals.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (
      m.role IN ('founder_a','finance')
      OR palma_agent_approvals.requested_by = (SELECT auth.uid())
      OR palma_agent_approvals.approved_by = (SELECT auth.uid())
    )
));

CREATE POLICY palma_agent_operation_events_scoped_read
ON public.palma_agent_operation_events FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.palma_agent_operations o
  JOIN public.company_memberships m ON m.company_id = o.company_id
  WHERE o.operation_id = palma_agent_operation_events.operation_id
    AND o.company_id = palma_agent_operation_events.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (
      m.role IN ('founder_a','finance')
      OR o.requested_by = (SELECT auth.uid())
      OR EXISTS (
        SELECT 1 FROM public.palma_agent_approvals ap
        WHERE ap.operation_id = o.operation_id
          AND ap.company_id = o.company_id
          AND ap.approved_by = (SELECT auth.uid())
      )
    )
));

CREATE POLICY palma_agent_evidence_scoped_read
ON public.palma_agent_evidence FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.palma_agent_operations o
  JOIN public.company_memberships m ON m.company_id = o.company_id
  WHERE o.operation_id = palma_agent_evidence.operation_id
    AND o.company_id = palma_agent_evidence.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (
      m.role IN ('founder_a','finance')
      OR o.requested_by = (SELECT auth.uid())
      OR EXISTS (
        SELECT 1 FROM public.palma_agent_approvals ap
        WHERE ap.operation_id = o.operation_id
          AND ap.company_id = o.company_id
          AND ap.approved_by = (SELECT auth.uid())
      )
    )
));

REVOKE ALL ON public.palma_agent_operations, public.palma_agent_approvals,
  public.palma_agent_operation_events, public.palma_agent_evidence
  FROM PUBLIC, anon, authenticated;

GRANT SELECT ON public.palma_agent_operations, public.palma_agent_approvals,
  public.palma_agent_operation_events, public.palma_agent_evidence
  TO authenticated;

GRANT ALL ON public.palma_agent_operations, public.palma_agent_approvals,
  public.palma_agent_operation_events, public.palma_agent_evidence
  TO service_role;

REVOKE ALL ON FUNCTION public.palma_agent_reject_immutable_mutation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_guard_operation_update() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_reject_immutable_mutation() TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_guard_operation_update() TO service_role;


-- Atomic execution claim. An expired executing lease is deliberately NOT
-- reclaimable: its external outcome is uncertain and must be reconciled first.
-- SECURITY INVOKER is intentional; this function does not bypass RLS.
CREATE OR REPLACE FUNCTION public.palma_agent_claim_operation(
  p_operation_id uuid,
  p_worker_id text,
  p_lease_seconds integer DEFAULT 60
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_fn$
DECLARE
  v_operation public.palma_agent_operations;
  v_now timestamptz := clock_timestamp();
  v_sequence bigint;
BEGIN
  IF p_worker_id IS NULL OR length(btrim(p_worker_id)) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'Invalid worker identity';
  END IF;
  IF p_lease_seconds IS NULL OR p_lease_seconds NOT BETWEEN 5 AND 300 THEN
    RAISE EXCEPTION 'Lease duration must be between 5 and 300 seconds';
  END IF;

  SELECT * INTO v_operation
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operation not found';
  END IF;
  IF v_operation.status <> 'ready' THEN
    RAISE EXCEPTION 'Operation is not claimable from state %', v_operation.status;
  END IF;
  IF v_operation.expires_at <= v_now THEN
    RAISE EXCEPTION 'Operation has expired';
  END IF;

  IF v_operation.approval_required AND NOT EXISTS (
    SELECT 1
    FROM public.palma_agent_approvals a
    WHERE a.operation_id = v_operation.operation_id
      AND a.company_id = v_operation.company_id
      AND a.action_digest = v_operation.action_digest
      AND a.requested_by = v_operation.requested_by
      AND a.policy_version = v_operation.expected_policy_version
      AND a.decision = 'approved'
      AND a.expires_at > v_now
  ) THEN
    RAISE EXCEPTION 'A current exact-action approval is required';
  END IF;

  UPDATE public.palma_agent_operations
  SET status = 'executing',
      execution_attempt = execution_attempt + 1,
      lease_owner = p_worker_id,
      lease_expires_at = v_now + make_interval(secs => p_lease_seconds),
      lease_generation = lease_generation + 1,
      started_at = COALESCE(started_at, v_now)
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_operation;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.palma_agent_operation_events
  WHERE operation_id = p_operation_id;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_operation.operation_id, v_operation.company_id, v_sequence,
    'execution_claimed', 'agent', v_operation.agent_principal,
    'ready', 'executing',
    jsonb_build_object(
      'worker_id', p_worker_id,
      'lease_generation', v_operation.lease_generation,
      'execution_attempt', v_operation.execution_attempt
    ),
    v_now
  );

  RETURN v_operation;
END;
$agent_fn$;

-- Atomic, fenced completion of one live execution attempt. This function
-- records the state change and event in the same transaction. It does not
-- independently prove business postconditions; trusted server code must
-- verify every required postcondition before requesting 'succeeded'.
CREATE OR REPLACE FUNCTION public.palma_agent_finish_execution(
  p_operation_id uuid,
  p_action_digest text,
  p_worker_id text,
  p_lease_generation bigint,
  p_target_status text,
  p_result_reference text DEFAULT NULL,
  p_error_code text DEFAULT NULL
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_fn$
DECLARE
  v_operation public.palma_agent_operations;
  v_sequence bigint;
  v_event_type text;
  v_now timestamptz := clock_timestamp();
BEGIN
  IF p_target_status IS NULL OR p_target_status NOT IN ('succeeded','failed_no_effect','unknown_requires_reconciliation') THEN
    RAISE EXCEPTION 'Unsupported execution outcome';
  END IF;

  SELECT * INTO v_operation
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operation not found';
  END IF;
  IF v_operation.action_digest <> p_action_digest THEN
    RAISE EXCEPTION 'Action digest mismatch';
  END IF;
  IF v_operation.status <> 'executing'
     OR v_operation.lease_owner IS DISTINCT FROM p_worker_id
     OR v_operation.lease_generation <> p_lease_generation
     OR v_operation.lease_expires_at IS NULL
     OR v_operation.lease_expires_at <= v_now THEN
    RAISE EXCEPTION 'Execution lease is stale, expired or owned by another worker';
  END IF;

  v_event_type := CASE p_target_status
    WHEN 'succeeded' THEN 'execution_succeeded'
    WHEN 'failed_no_effect' THEN 'execution_failed_no_effect'
    ELSE 'outcome_unknown'
  END;

  UPDATE public.palma_agent_operations
  SET status = p_target_status,
      lease_owner = NULL,
      lease_expires_at = NULL,
      result_reference = CASE WHEN p_target_status = 'succeeded' THEN p_result_reference ELSE result_reference END,
      last_error_code = p_error_code,
      completed_at = CASE WHEN p_target_status = 'succeeded' THEN v_now ELSE NULL END
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_operation;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.palma_agent_operation_events
  WHERE operation_id = p_operation_id;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_operation.operation_id, v_operation.company_id, v_sequence,
    v_event_type, 'agent', v_operation.agent_principal,
    'executing', p_target_status,
    jsonb_build_object(
      'lease_generation', p_lease_generation,
      'result_reference', CASE WHEN p_target_status = 'succeeded' THEN p_result_reference ELSE NULL END,
      'error_code', p_error_code
    ),
    v_now
  );

  RETURN v_operation;
END;
$agent_fn$;

REVOKE ALL ON FUNCTION public.palma_agent_claim_operation(uuid, text, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_finish_execution(uuid, text, text, bigint, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_claim_operation(uuid, text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_finish_execution(uuid, text, text, bigint, text, text, text) TO service_role;


-- Convert an abandoned, expired execution lease into an explicit unknown
-- outcome. This is a reconciliation queue transition, never a retry.
CREATE OR REPLACE FUNCTION public.palma_agent_mark_expired_lease_unknown(
  p_operation_id uuid,
  p_lease_generation bigint
)
RETURNS public.palma_agent_operations
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $agent_fn$
DECLARE
  v_operation public.palma_agent_operations;
  v_sequence bigint;
  v_now timestamptz := clock_timestamp();
BEGIN
  SELECT * INTO v_operation
  FROM public.palma_agent_operations
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operation not found';
  END IF;
  IF v_operation.status <> 'executing'
     OR v_operation.lease_generation <> p_lease_generation
     OR v_operation.lease_expires_at IS NULL
     OR v_operation.lease_expires_at > v_now THEN
    RAISE EXCEPTION 'Lease is not expired or fencing generation is stale';
  END IF;

  UPDATE public.palma_agent_operations
  SET status = 'unknown_requires_reconciliation',
      lease_owner = NULL,
      lease_expires_at = NULL,
      last_error_code = 'executor_lease_expired'
  WHERE operation_id = p_operation_id
  RETURNING * INTO v_operation;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.palma_agent_operation_events
  WHERE operation_id = p_operation_id;

  INSERT INTO public.palma_agent_operation_events (
    operation_id, company_id, sequence_no, event_type, actor_kind,
    agent_principal, from_status, to_status, details, created_at
  ) VALUES (
    v_operation.operation_id, v_operation.company_id, v_sequence,
    'outcome_unknown', 'system', v_operation.agent_principal,
    'executing', 'unknown_requires_reconciliation',
    jsonb_build_object('lease_generation', p_lease_generation, 'reason', 'executor_lease_expired'),
    v_now
  );

  RETURN v_operation;
END;
$agent_fn$;

REVOKE ALL ON FUNCTION public.palma_agent_mark_expired_lease_unknown(uuid, bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_mark_expired_lease_unknown(uuid, bigint) TO service_role;

COMMIT;
