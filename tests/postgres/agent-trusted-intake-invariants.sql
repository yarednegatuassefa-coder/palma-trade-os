-- Trusted agent intake/approval/reconciliation RPC invariants.
-- Runs only after the proposal SQL in disposable PostgreSQL CI.
SET ROLE service_role;

DO $intake$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_replay public.palma_agent_operations%ROWTYPE;
  v_unknown public.palma_agent_operations%ROWTYPE;
BEGIN
  BEGIN
    PERFORM public.palma_agent_create_operation(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000002',
      'palma-ci-agent','finance.journal.draft','finance.journal.draft','journal_entries',
      'JRN-UNAUTHORIZED-001', repeat('8',64), '{"memo":"no grant"}'::jsonb,
      'v1', 10, 'agent-unauthorized-ci-001', 'high', false,
      clock_timestamp() + interval '1 hour'
    );
    RAISE EXCEPTION 'UNAUTHORIZED_OPERATION_CREATION_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'UNAUTHORIZED_OPERATION_CREATION_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'Current permission grant is absent, expired or explicitly denied' THEN RAISE; END IF;
  END;

  v_op := public.palma_agent_create_operation(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent','finance.journal.approve','finance.journal.approve','journal_entries',
    'JRN-INTAKE-001', repeat('f',64), '{"title":"draft-only"}'::jsonb,
    'v1', 10, 'agent-intake-idempotency-001', 'critical', true,
    clock_timestamp() + interval '1 hour'
  );
  IF v_op.status <> 'awaiting_approval' THEN RAISE EXCEPTION 'Approval-required operation was not held'; END IF;

  v_replay := public.palma_agent_create_operation(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent','finance.journal.approve','document.record','document',
    'DOC-INTAKE-001', repeat('f',64), '{"title":"draft-only"}'::jsonb,
    'v1', 10, 'agent-intake-idempotency-001', 'critical', true,
    clock_timestamp() + interval '1 hour'
  );
  IF v_replay.operation_id <> v_op.operation_id THEN RAISE EXCEPTION 'Idempotent replay created a second operation'; END IF;

  BEGIN
    PERFORM public.palma_agent_create_operation(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      'palma-ci-agent','finance.journal.approve','document.record','document',
      'DOC-INTAKE-001', repeat('1',64), '{"title":"different"}'::jsonb,
      'v1', 10, 'agent-intake-idempotency-001', 'critical', true,
      clock_timestamp() + interval '1 hour'
    );
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSE_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'IDEMPOTENCY_KEY_REUSE_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'Idempotency key was reused for a different action' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.palma_agent_submit_approval(
      v_op.operation_id, repeat('f',64),
      '10000000-0000-4000-8000-000000000001',
      'finance.journal.approve',
      'approved','Self approval attempt',clock_timestamp() + interval '30 minutes'
    );
    RAISE EXCEPTION 'SELF_APPROVAL_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SELF_APPROVAL_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'Approval is stale, self-approved, mismatched or outside operation scope' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.palma_agent_submit_approval(
      v_op.operation_id, repeat('f',64),
      '20000000-0000-4000-8000-000000000002',
      'finance.journal.approve',
      'approved','Checker without agent approval grant',clock_timestamp() + interval '30 minutes'
    );
    RAISE EXCEPTION 'UNAUTHORIZED_CHECKER_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'UNAUTHORIZED_CHECKER_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'Approver permission grant is absent, expired or explicitly denied' THEN RAISE; END IF;
  END;

  v_op := public.palma_agent_submit_approval(
    v_op.operation_id, repeat('f',64),
    '30000000-0000-4000-8000-000000000003',
    'finance.journal.approve',
    'approved','Independent CI checker',clock_timestamp() + interval '30 minutes'
  );
  IF v_op.status <> 'ready' THEN RAISE EXCEPTION 'Independent approval did not release operation to ready'; END IF;

  v_unknown := public.palma_agent_create_operation(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent','finance.journal.draft','finance.journal.draft','journal_entries',
    'JRN-RECON-001', repeat('9',64), '{"title":"reconcile"}'::jsonb,
    'v1', 10, 'agent-reconcile-idempotency-001', 'high', false,
    clock_timestamp() + interval '1 hour'
  );

  INSERT INTO public.palma_agent_postcondition_manifests (
    manifest_id, operation_id, company_id, action_digest, policy_version,
    manifest_version, manifest_digest
  ) VALUES (
    'f9000000-0000-4000-8000-000000000009',
    v_unknown.operation_id, v_unknown.company_id, v_unknown.action_digest, 10, 1,
    encode(extensions.digest(
      'reconciliation-observed' || chr(31) || 'ci-reconciliation-verifier' ||
      chr(31) || '1.0.0' || chr(31) || 'true',
      'sha256'
    ), 'hex')
  );
  INSERT INTO public.palma_agent_required_postconditions (
    manifest_id, operation_id, company_id, action_digest, policy_version,
    postcondition_id, verifier_id, verifier_version, required
  ) VALUES (
    'f9000000-0000-4000-8000-000000000009',
    v_unknown.operation_id, v_unknown.company_id, v_unknown.action_digest, 10,
    'reconciliation-observed', 'ci-reconciliation-verifier', '1.0.0', true
  );
  PERFORM public.palma_agent_seal_postcondition_manifest('f9000000-0000-4000-8000-000000000009');

  v_unknown := public.palma_agent_claim_operation(v_unknown.operation_id,'worker-reconcile-ci',10);
  PERFORM pg_sleep(10.1);
  v_unknown := public.palma_agent_mark_unknown(v_unknown.operation_id);
  v_unknown := public.palma_agent_reconcile_operation(
    v_unknown.operation_id,'no_effect_confirmed','ci-authoritative-fixture',
    'ci://provider/reconcile/no-effect'
  );
  IF v_unknown.status <> 'reconciled_no_effect' THEN RAISE EXCEPTION 'Confirmed no-effect was not recorded'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.palma_agent_operation_events
    WHERE operation_id = v_unknown.operation_id
      AND event_type = 'reconciliation_no_effect'
      AND details->>'automatic_retry_permitted' = 'false'
      AND details->>'evidence_reference' = 'ci://provider/reconcile/no-effect'
  ) THEN RAISE EXCEPTION 'Reconciliation evidence/event was not persisted'; END IF;
END;
$intake$;

DO $privileges$
BEGIN
  IF has_function_privilege('authenticated','public.palma_agent_create_operation(uuid,uuid,text,text,text,text,text,text,jsonb,text,bigint,text,text,boolean,timestamptz)','EXECUTE')
     OR has_function_privilege('anon','public.palma_agent_submit_approval(uuid,text,uuid,text,text,text,timestamptz)','EXECUTE')
     OR has_function_privilege('authenticated','public.palma_agent_reconcile_operation(uuid,text,text,text)','EXECUTE')
     OR has_function_privilege('authenticated','public.palma_agent_lock_current_policy_version(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.palma_agent_lock_current_policy_version(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Browser role can invoke trusted agent intake/approval/reconciliation';
  END IF;
  IF NOT has_function_privilege('service_role','public.palma_agent_create_operation(uuid,uuid,text,text,text,text,text,text,jsonb,text,bigint,text,text,boolean,timestamptz)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.palma_agent_submit_approval(uuid,text,uuid,text,text,text,timestamptz)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.palma_agent_reconcile_operation(uuid,text,text,text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.palma_agent_lock_current_policy_version(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Trusted server role lacks agent intake/approval/reconciliation RPC access';
  END IF;
END;
$privileges$;

RESET ROLE;
