-- Agent claim must revalidate current company policy, membership and grant state.
-- Uses the actor-bound permission registry wrapper to revoke the grant.
-- Runs only after all ordinary agent claim/race tests in disposable PostgreSQL CI.
SET ROLE service_role;
CREATE TEMP TABLE agent_policy_revocation_context (
  operation_id uuid NOT NULL,
  grant_id uuid NOT NULL,
  new_policy_version integer
);
GRANT SELECT, INSERT, UPDATE ON agent_policy_revocation_context TO authenticated;

DO $create_stale_operation$
DECLARE
  v_op public.palma_agent_operations%ROWTYPE;
  v_grant_id uuid;
BEGIN
  v_op := public.palma_agent_create_operation(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'palma-ci-agent',
    'finance.journal.draft',
    'finance.journal.draft',
    'journal_entries',
    'JRN-CI-REVOKED-AUTHORITY',
    repeat('c',64),
    '{"memo":"must not execute after grant revocation"}'::jsonb,
    '1',
    10,
    'agent-policy-revoke-ci-0001',
    'high',
    false,
    clock_timestamp() + interval '1 hour'
  );

  INSERT INTO public.palma_agent_postcondition_manifests (
    manifest_id, operation_id, company_id, action_digest, policy_version,
    manifest_version, manifest_digest
  ) VALUES (
    'fa000000-0000-4000-8000-00000000000a',
    v_op.operation_id, v_op.company_id, v_op.action_digest, 10, 1,
    encode(extensions.digest(
      'resource-current' || chr(31) || 'ci-policy-verifier' ||
      chr(31) || '1.0.0' || chr(31) || 'true',
      'sha256'
    ), 'hex')
  );

  INSERT INTO public.palma_agent_required_postconditions (
    manifest_id, operation_id, company_id, action_digest, policy_version,
    postcondition_id, verifier_id, verifier_version, required
  ) VALUES (
    'fa000000-0000-4000-8000-00000000000a',
    v_op.operation_id, v_op.company_id, v_op.action_digest, 10,
    'resource-current', 'ci-policy-verifier', '1.0.0', true
  );
  PERFORM public.palma_agent_seal_postcondition_manifest('fa000000-0000-4000-8000-00000000000a');

  SELECT g.grant_id INTO v_grant_id
  FROM public.palma_permission_grants g
  WHERE g.company_id = v_op.company_id
    AND g.subject_type = 'user'
    AND g.subject_user_id = v_op.requested_by
    AND g.permission_id = v_op.permission_id
    AND g.effect = 'allow'
    AND NOT EXISTS (
      SELECT 1 FROM public.palma_permission_revocations r
      WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
    );
  IF v_grant_id IS NULL THEN RAISE EXCEPTION 'Expected explicit user grant fixture is missing'; END IF;

  INSERT INTO pg_temp.agent_policy_revocation_context (operation_id, grant_id)
  VALUES (v_op.operation_id, v_grant_id);
END;
$create_stale_operation$;

RESET ROLE;
SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';

DO $revoke_agent_grant$
DECLARE
  v_grant_id uuid;
  v_operation_id uuid;
  v_proposal_id uuid;
  v_version integer;
BEGIN
  SELECT grant_id, operation_id INTO v_grant_id, v_operation_id
  FROM pg_temp.agent_policy_revocation_context;

  v_proposal_id := public.palma_submit_permission_change_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'revoke',
    NULL, NULL, NULL, NULL, NULL, NULL, NULL,
    v_grant_id,
    'CI verifies stale agent operation is blocked after permission revocation',
    10
  );

  PERFORM set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', false);
  PERFORM public.palma_record_permission_approval_authenticated(
    v_proposal_id,
    '20000000-0000-4000-8000-000000000002',
    'approved',
    'Independent CI revocation approval'
  );
  v_version := public.palma_apply_permission_change_authenticated(
    v_proposal_id,
    '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 11 THEN RAISE EXCEPTION 'Expected policy version 11 after revocation, got %', v_version; END IF;

  UPDATE pg_temp.agent_policy_revocation_context
  SET new_policy_version = v_version
  WHERE operation_id = v_operation_id;
END;
$revoke_agent_grant$;

RESET ROLE;
RESET request.jwt.claim.sub;
SET ROLE service_role;

DO $claim_stale_operation$
DECLARE
  v_operation_id uuid;
  v_version integer;
BEGIN
  SELECT operation_id, new_policy_version INTO v_operation_id, v_version
  FROM pg_temp.agent_policy_revocation_context;
  IF v_version <> 11 THEN RAISE EXCEPTION 'Revocation version was not recorded'; END IF;

  BEGIN
    PERFORM public.palma_agent_claim_operation(v_operation_id, 'worker-stale-policy', 60);
    RAISE EXCEPTION 'STALE_POLICY_OPERATION_WAS_CLAIMED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'STALE_POLICY_OPERATION_WAS_CLAIMED' THEN RAISE; END IF;
    IF SQLERRM <> 'Current permission policy changed; operation must be re-authorized' THEN RAISE; END IF;
  END;
END;
$claim_stale_operation$;

RESET ROLE;
