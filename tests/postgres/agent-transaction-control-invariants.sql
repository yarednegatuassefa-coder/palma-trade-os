-- PALMA durable agent transaction-control integration tests.
-- Runs only in the disposable PostgreSQL baseline reconstruction CI job.
-- Never run against production.
SET ROLE service_role;

-- Four operations across two tenants: completion, unknown outcome, concurrent claim, and expired approval.
INSERT INTO public.palma_agent_operations (
  operation_id, company_id, requested_by, agent_principal, permission_id,
  action_type, resource_type, resource_id, action_digest, action_payload,
  expected_resource_version, expected_policy_version, idempotency_key,
  risk_tier, approval_required, status, expires_at
) VALUES
  (
    'a1000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent', 'finance.journal.approve',
    'journal.approve', 'journal_entries', 'JRN-CI-001',
    repeat('a', 64), '{"amountMinor":"10000","currency":"ETB"}',
    '1', 10, 'agent-ci-completion-0001', 'critical', true, 'ready',
    clock_timestamp() + interval '1 hour'
  ),
  (
    'b1000000-0000-4000-8000-000000000002',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    '20000000-0000-4000-8000-000000000002',
    'palma-ci-agent', 'finance.journal.draft',
    'journal.draft', 'journal_entries', 'JRN-CI-TENANT-B',
    repeat('b', 64), '{"amountMinor":"20000","currency":"ETB"}',
    '1', 1, 'agent-ci-tenant-b-0001', 'medium', false, 'ready',
    clock_timestamp() + interval '1 hour'
  ),
  (
    'a3000000-0000-4000-8000-000000000003',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent', 'finance.journal.draft',
    'journal.draft', 'journal_entries', 'JRN-CI-UNKNOWN',
    repeat('c', 64), '{"amountMinor":"30000","currency":"ETB"}',
    '1', 10, 'agent-ci-unknown-0001', 'high', false, 'ready',
    clock_timestamp() + interval '1 hour'
  ),
  (
    'a4000000-0000-4000-8000-000000000004',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent', 'finance.journal.draft',
    'journal.draft', 'journal_entries', 'JRN-CI-RACE',
    repeat('d', 64), '{"amountMinor":"40000","currency":"ETB"}',
    '1', 10, 'agent-ci-race-0001', 'high', false, 'ready',
    clock_timestamp() + interval '1 hour'
  ),
  (
    'a5000000-0000-4000-8000-000000000005',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent', 'finance.journal.approve',
    'journal.approve', 'journal_entries', 'JRN-CI-EXPIRED-APPROVAL',
    repeat('e', 64), '{"amountMinor":"50000","currency":"ETB"}',
    '1', 10, 'agent-ci-expired-approval-0001', 'critical', true, 'ready',
    clock_timestamp() + interval '1 hour'
  );

INSERT INTO public.palma_agent_approvals (
  operation_id, company_id, action_digest, requested_by, approved_by,
  approval_permission_id, decision, reason, policy_version, decided_at, expires_at
) VALUES
  (
    'a1000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', repeat('a', 64),
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000003',
    'finance.journal.approve', 'approved', 'Independent CI approval', 10,
    clock_timestamp(), clock_timestamp() + interval '30 minutes'
  ),
  (
    'a5000000-0000-4000-8000-000000000005',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', repeat('e', 64),
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000003',
    'finance.journal.approve', 'approved', 'Expired approval fixture', 10,
    clock_timestamp() - interval '2 hours',
    clock_timestamp() - interval '1 hour'
  );

-- Every operation is bound to a sealed manifest before it can be claimed.
WITH items(
  manifest_id, operation_id, company_id, action_digest, policy_version,
  postcondition_id, verifier_id, verifier_version, required
) AS (
  VALUES
    ('f1000000-0000-4000-8000-000000000001'::uuid, 'a1000000-0000-4000-8000-000000000001'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('a',64), 10, 'audit-recorded', 'ci-verifier', '1.0.0', true),
    ('f1000000-0000-4000-8000-000000000001'::uuid, 'a1000000-0000-4000-8000-000000000001'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('a',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f2000000-0000-4000-8000-000000000002'::uuid, 'b1000000-0000-4000-8000-000000000002'::uuid, 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, repeat('b',64), 1, 'tenant-b-read', 'ci-verifier', '1.0.0', true),
    ('f3000000-0000-4000-8000-000000000003'::uuid, 'a3000000-0000-4000-8000-000000000003'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('c',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f4000000-0000-4000-8000-000000000004'::uuid, 'a4000000-0000-4000-8000-000000000004'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('d',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f5000000-0000-4000-8000-000000000005'::uuid, 'a5000000-0000-4000-8000-000000000005'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('e',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true)
)
INSERT INTO public.palma_agent_postcondition_manifests (
  manifest_id, operation_id, company_id, action_digest, policy_version,
  manifest_version, manifest_digest
)
SELECT
  manifest_id, operation_id, company_id, action_digest, policy_version,
  1,
  encode(
    extensions.digest(
      string_agg(
        postcondition_id || chr(31) || verifier_id || chr(31) ||
        verifier_version || chr(31) || required::text,
        chr(30) ORDER BY postcondition_id
      ),
      'sha256'
    ),
    'hex'
  )
FROM items
GROUP BY manifest_id, operation_id, company_id, action_digest, policy_version;

WITH items(
  manifest_id, operation_id, company_id, action_digest, policy_version,
  postcondition_id, verifier_id, verifier_version, required
) AS (
  VALUES
    ('f1000000-0000-4000-8000-000000000001'::uuid, 'a1000000-0000-4000-8000-000000000001'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('a',64), 10, 'audit-recorded', 'ci-verifier', '1.0.0', true),
    ('f1000000-0000-4000-8000-000000000001'::uuid, 'a1000000-0000-4000-8000-000000000001'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('a',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f2000000-0000-4000-8000-000000000002'::uuid, 'b1000000-0000-4000-8000-000000000002'::uuid, 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, repeat('b',64), 1, 'tenant-b-read', 'ci-verifier', '1.0.0', true),
    ('f3000000-0000-4000-8000-000000000003'::uuid, 'a3000000-0000-4000-8000-000000000003'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('c',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f4000000-0000-4000-8000-000000000004'::uuid, 'a4000000-0000-4000-8000-000000000004'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('d',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true),
    ('f5000000-0000-4000-8000-000000000005'::uuid, 'a5000000-0000-4000-8000-000000000005'::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, repeat('e',64), 10, 'resource-created', 'ci-verifier', '1.0.0', true)
)
INSERT INTO public.palma_agent_required_postconditions (
  manifest_id, operation_id, company_id, action_digest, policy_version,
  postcondition_id, verifier_id, verifier_version, required
)
SELECT * FROM items;

SELECT public.palma_agent_seal_postcondition_manifest('f1000000-0000-4000-8000-000000000001');
SELECT public.palma_agent_seal_postcondition_manifest('f2000000-0000-4000-8000-000000000002');
SELECT public.palma_agent_seal_postcondition_manifest('f3000000-0000-4000-8000-000000000003');
SELECT public.palma_agent_seal_postcondition_manifest('f4000000-0000-4000-8000-000000000004');
SELECT public.palma_agent_seal_postcondition_manifest('f5000000-0000-4000-8000-000000000005');

-- Exact approval is required; successful claim increments attempt and fence.
DO $$
DECLARE v_op public.palma_agent_operations;
BEGIN
  v_op := public.palma_agent_claim_operation(
    'a1000000-0000-4000-8000-000000000001', 'worker-completion', 60
  );
  IF v_op.status <> 'executing' OR v_op.execution_attempt <> 1 OR v_op.lease_generation <> 1 THEN
    RAISE EXCEPTION 'First claim did not establish attempt/fencing generation 1';
  END IF;
  IF v_op.lease_owner <> 'worker-completion' OR v_op.lease_expires_at <= clock_timestamp() THEN
    RAISE EXCEPTION 'Claim did not establish a valid worker lease';
  END IF;
END $$;

-- A missing postcondition must prevent success; evidence from another attempt is insufficient.
INSERT INTO public.palma_agent_evidence (
  operation_id, company_id, postcondition_id, attempt_no, passed,
  verifier_id, verifier_version, evidence_reference
) VALUES (
  'a1000000-0000-4000-8000-000000000001',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'resource-created', 2, true, 'ci-verifier', '1.0.0', 'ci://resource-created/stale-attempt'
);

DO $$
BEGIN
  BEGIN
    PERFORM public.palma_agent_complete_operation(
      'a1000000-0000-4000-8000-000000000001',
      'worker-completion', 1
    );
    RAISE EXCEPTION 'STALE_OR_MISSING_EVIDENCE_WAS_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'STALE_OR_MISSING_EVIDENCE_WAS_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'Required manifest postcondition evidence is missing, stale or failed' THEN RAISE; END IF;
  END;
END $$;

INSERT INTO public.palma_agent_evidence (
  operation_id, company_id, postcondition_id, attempt_no, passed,
  verifier_id, verifier_version, evidence_reference
) VALUES
  (
    'a1000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'resource-created', 1, true, 'ci-verifier', '1.0.0', 'ci://resource-created/attempt-1'
  ),
  (
    'a1000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'audit-recorded', 1, true, 'ci-verifier', '1.0.0', 'ci://audit-recorded/attempt-1'
  );

DO $$
DECLARE v_op public.palma_agent_operations; v_events integer;
BEGIN
  v_op := public.palma_agent_complete_operation(
    'a1000000-0000-4000-8000-000000000001',
    'worker-completion', 1
  );
  IF v_op.status <> 'succeeded' OR v_op.completed_at IS NULL THEN
    RAISE EXCEPTION 'Verified completion did not reach succeeded';
  END IF;
  SELECT count(*) INTO v_events
  FROM public.palma_agent_operation_events
  WHERE operation_id = v_op.operation_id
    AND event_type IN ('execution_claimed','execution_succeeded');
  IF v_events <> 2 THEN RAISE EXCEPTION 'Claim/completion event pair is not atomic'; END IF;
  IF (SELECT count(*) FROM public.palma_agent_operation_events
      WHERE operation_id = v_op.operation_id AND sequence_no IN (1,2)) <> 2 THEN
    RAISE EXCEPTION 'Operation event sequence is not contiguous';
  END IF;
END $$;

-- Expired approvals fail closed.
DO $$
BEGIN
  BEGIN
    PERFORM public.palma_agent_claim_operation(
      'a5000000-0000-4000-8000-000000000005', 'worker-expired-approval', 60
    );
    RAISE EXCEPTION 'EXPIRED_APPROVAL_WAS_ACCEPTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'EXPIRED_APPROVAL_WAS_ACCEPTED' THEN RAISE; END IF;
    IF SQLERRM <> 'A current exact-action approval is required' THEN RAISE; END IF;
  END;
END $$;

-- An expired lease is quarantined, not reassigned; the old worker cannot complete.
DO $$
DECLARE v_op public.palma_agent_operations;
BEGIN
  v_op := public.palma_agent_claim_operation(
    'a3000000-0000-4000-8000-000000000003', 'worker-lost-response', 10
  );
  PERFORM pg_sleep(10.1);
  v_op := public.palma_agent_mark_unknown(v_op.operation_id);
  IF v_op.status <> 'unknown_requires_reconciliation' OR v_op.lease_owner IS NOT NULL THEN
    RAISE EXCEPTION 'Expired lease was not quarantined';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.palma_agent_operation_events
    WHERE operation_id = v_op.operation_id
      AND event_type = 'outcome_unknown'
      AND details->>'previous_worker_id' = 'worker-lost-response'
      AND details->>'lease_generation' = '1'
  ) THEN
    RAISE EXCEPTION 'Expired worker identity/fencing evidence missing from event';
  END IF;
  BEGIN
    PERFORM public.palma_agent_complete_operation(
      v_op.operation_id, 'worker-lost-response', 1
    );
    RAISE EXCEPTION 'EXPIRED_WORKER_WAS_ALLOWED_TO_COMPLETE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'EXPIRED_WORKER_WAS_ALLOWED_TO_COMPLETE' THEN RAISE; END IF;
    IF SQLERRM <> 'Worker lease is absent, expired or fenced out' THEN RAISE; END IF;
  END;
END $$;

-- Database-enforced immutable approval, event and evidence records.
DO $$
BEGIN
  BEGIN
    UPDATE public.palma_agent_approvals
    SET reason = 'tampered'
    WHERE operation_id = 'a1000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'APPROVAL_MUTATION_WAS_ALLOWED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'APPROVAL_MUTATION_WAS_ALLOWED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'PALMA agent evidence and approval records are append-only%' THEN RAISE; END IF;
  END;
  BEGIN
    DELETE FROM public.palma_agent_operation_events
    WHERE operation_id = 'a1000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'EVENT_DELETION_WAS_ALLOWED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'EVENT_DELETION_WAS_ALLOWED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'PALMA agent evidence and approval records are append-only%' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.palma_agent_evidence
    SET passed = false
    WHERE operation_id = 'a1000000-0000-4000-8000-000000000001'
      AND postcondition_id = 'resource-created' AND attempt_no = 1;
    RAISE EXCEPTION 'EVIDENCE_MUTATION_WAS_ALLOWED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'EVIDENCE_MUTATION_WAS_ALLOWED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'PALMA agent evidence and approval records are append-only%' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.palma_agent_required_postconditions
    SET verifier_version = '9.9.9'
    WHERE manifest_id = 'f1000000-0000-4000-8000-000000000001'
      AND postcondition_id = 'resource-created';
    RAISE EXCEPTION 'MANIFEST_ITEM_MUTATION_WAS_ALLOWED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'MANIFEST_ITEM_MUTATION_WAS_ALLOWED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'PALMA agent evidence and approval records are append-only%' THEN RAISE; END IF;
  END;
  BEGIN
    INSERT INTO public.palma_agent_required_postconditions (
      manifest_id, operation_id, company_id, action_digest, policy_version,
      postcondition_id, verifier_id, verifier_version, required
    ) VALUES (
      'f1000000-0000-4000-8000-000000000001',
      'a1000000-0000-4000-8000-000000000001',
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', repeat('a',64), 1,
      'late-added-check', 'ci-verifier', '1.0.0', true
    );
    RAISE EXCEPTION 'SEALED_MANIFEST_ACCEPTED_NEW_ITEM';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SEALED_MANIFEST_ACCEPTED_NEW_ITEM' THEN RAISE; END IF;
    IF SQLERRM <> 'Postconditions can only be added to an existing draft manifest' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.palma_agent_postcondition_manifests
    SET manifest_status = 'draft', sealed_at = NULL
    WHERE manifest_id = 'f1000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'SEALED_MANIFEST_WAS_REOPENED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SEALED_MANIFEST_WAS_REOPENED' THEN RAISE; END IF;
    IF SQLERRM <> 'PALMA postcondition manifest can only transition once from draft to sealed' THEN RAISE; END IF;
  END;
END $$;

-- No browser-role writes or direct execution of privileged transaction functions.
DO $$
BEGIN
  IF has_table_privilege('authenticated', 'public.palma_agent_operations', 'INSERT')
     OR has_table_privilege('authenticated', 'public.palma_agent_operations', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.palma_agent_operations', 'DELETE') THEN
    RAISE EXCEPTION 'Authenticated clients unexpectedly have direct operation writes';
  END IF;
  IF has_table_privilege('authenticated', 'public.palma_agent_postcondition_manifests', 'INSERT')
     OR has_table_privilege('authenticated', 'public.palma_agent_required_postconditions', 'INSERT') THEN
    RAISE EXCEPTION 'Authenticated clients unexpectedly have direct manifest writes';
  END IF;
  IF has_function_privilege('authenticated', 'public.palma_agent_claim_operation(uuid,text,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.palma_agent_claim_operation(uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Untrusted role can execute the agent claim function';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.palma_agent_claim_operation(uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Trusted server role cannot execute the claim function';
  END IF;
  IF has_function_privilege('authenticated', 'public.palma_agent_seal_postcondition_manifest(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.palma_agent_seal_postcondition_manifest(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Postcondition manifest seal privilege boundary is incorrect';
  END IF;
  IF to_regprocedure('public.palma_agent_complete_operation(uuid,text,bigint,text[])') IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy caller-supplied completion manifest function still exists';
  END IF;
  IF to_regprocedure('public.palma_agent_finish_execution(uuid,text,text,bigint,text,text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy completion bypass without evidence manifest still exists';
  END IF;
  IF to_regprocedure('public.palma_agent_mark_expired_lease_unknown(uuid,bigint)') IS NOT NULL THEN
    RAISE EXCEPTION 'Superseded expired-lease transition function still exists';
  END IF;
END $$;

RESET ROLE;

-- Tenant-scoped reads: each founder sees only the company they belong to.
SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
DECLARE visible_rows integer; foreign_rows integer;
BEGIN
  SELECT count(*) INTO visible_rows FROM public.palma_agent_operations;
  SELECT count(*) INTO foreign_rows FROM public.palma_agent_operations
  WHERE company_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  IF visible_rows <> 4 OR foreign_rows <> 0 THEN
    RAISE EXCEPTION 'Tenant A RLS mismatch: visible %, foreign %', visible_rows, foreign_rows;
  END IF;
END $$;
RESET ROLE;
SET ROLE authenticated;
SET request.jwt.claim.sub = '20000000-0000-4000-8000-000000000002';
DO $tenant_b_rls$
DECLARE visible_rows integer; foreign_rows integer;
BEGIN
  SELECT count(*) INTO visible_rows FROM public.palma_agent_operations;
  SELECT count(*) INTO foreign_rows FROM public.palma_agent_operations
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF visible_rows <> 1 OR foreign_rows <> 0 THEN
    RAISE EXCEPTION 'Tenant B RLS mismatch: visible %, foreign %', visible_rows, foreign_rows;
  END IF;
END $tenant_b_rls$;
RESET ROLE;
RESET request.jwt.claim.sub;
