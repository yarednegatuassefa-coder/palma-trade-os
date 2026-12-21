-- Disposable PALMA Core permission registry tests. Never run against production.
-- Assumes production-baseline-smoke.sql has created two companies, two users and memberships.
-- Add the independent approver as a member of tenant A for maker-checker tests.
INSERT INTO public.company_memberships (company_id, user_id, role, active)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-000000000002', 'founder_b', true);
INSERT INTO public.palma_registry_admin_grants
  (company_id, user_id, can_propose, can_approve, grant_version, created_by)
VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-000000000001', true, false, 1, '10000000-0000-4000-8000-000000000001'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-000000000002', false, true, 1, '10000000-0000-4000-8000-000000000001');

DO $$
BEGIN
  IF has_table_privilege('authenticated', 'public.palma_permission_grants', 'SELECT') THEN
    RAISE EXCEPTION 'Authenticated role must not read the permission registry directly';
  END IF;
  IF has_table_privilege('service_role', 'public.palma_permission_grants', 'INSERT') THEN
    RAISE EXCEPTION 'Service role must not directly insert permission grants';
  END IF;
  IF has_table_privilege('service_role', 'public.palma_permission_grants', 'UPDATE') THEN
    RAISE EXCEPTION 'Service role must not directly update permission grants';
  END IF;
  IF has_function_privilege('authenticated', 'public.palma_get_permission_snapshot(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role must not execute the trusted snapshot function';
  END IF;
END $$;

SET ROLE service_role;
DO $$
DECLARE
  v_proposal uuid;
  v_self_proposal uuid;
  v_revoke_proposal uuid;
  v_regrant_proposal uuid;
  v_agent_draft_proposal uuid;
  v_agent_approve_proposal uuid;
  v_grant_id uuid;
  v_version integer;
  v_snapshot jsonb;
BEGIN
  v_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'finance', 'finance.journal.draft', 'allow',
    NULL, NULL, NULL, 'Initial finance journal drafting grant', 1
  );
  PERFORM public.palma_record_permission_approval(
    v_proposal, '20000000-0000-4000-8000-000000000002', 'approved', 'Independent founder approval'
  );
  v_version := public.palma_apply_permission_change(
    v_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 2 THEN RAISE EXCEPTION 'Expected policy version 2, got %', v_version; END IF;
  IF public.palma_apply_permission_change(v_proposal, '20000000-0000-4000-8000-000000000002') <> 2 THEN
    RAISE EXCEPTION 'Applying the same proposal twice must be idempotent';
  END IF;

  v_snapshot := public.palma_get_permission_snapshot('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  IF (v_snapshot->>'policyVersion')::integer <> 2 OR jsonb_array_length(v_snapshot->'grants') <> 1 THEN
    RAISE EXCEPTION 'Grant snapshot does not reflect the committed policy';
  END IF;
  IF v_snapshot->'grants'->0->>'active' <> 'true'
     OR v_snapshot->'grants'->0->>'permissionId' <> 'finance.journal.draft' THEN
    RAISE EXCEPTION 'Snapshot grant payload is malformed';
  END IF;
  v_grant_id := (v_snapshot->'grants'->0->>'grantId')::uuid;

  v_self_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'finance', 'finance.journal.approve', 'allow',
    NULL, NULL, NULL, 'Self-approval rejection test', 2
  );
  BEGIN
    PERFORM public.palma_record_permission_approval(
      v_self_proposal, '10000000-0000-4000-8000-000000000001', 'approved', 'Attempted self approval'
    );
    RAISE EXCEPTION 'SELF_APPROVAL_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SELF_APPROVAL_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'A proposer cannot approve their own permission change' THEN RAISE; END IF;
  END;

  v_revoke_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'revoke', NULL, NULL, NULL, NULL, NULL,
    NULL, NULL, v_grant_id, 'Revoke test grant', 2
  );
  PERFORM public.palma_record_permission_approval(
    v_revoke_proposal, '20000000-0000-4000-8000-000000000002', 'approved', 'Independent revocation approval'
  );
  v_version := public.palma_apply_permission_change(
    v_revoke_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 3 THEN RAISE EXCEPTION 'Expected policy version 3 after revocation, got %', v_version; END IF;

  v_snapshot := public.palma_get_permission_snapshot('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  IF (v_snapshot->>'policyVersion')::integer <> 3 OR jsonb_array_length(v_snapshot->'grants') <> 0 THEN
    RAISE EXCEPTION 'Revoked grant remains in active permission snapshot';
  END IF;
  IF (SELECT count(*) FROM public.palma_permission_revocations WHERE grant_id = v_grant_id) <> 1 THEN
    RAISE EXCEPTION 'Immutable revocation event was not recorded';
  END IF;

  PERFORM public.palma_record_permission_approval(
    v_self_proposal, '20000000-0000-4000-8000-000000000002', 'approved', 'Approval after another policy change'
  );
  BEGIN
    PERFORM public.palma_apply_permission_change(
      v_self_proposal, '20000000-0000-4000-8000-000000000002'
    );
    RAISE EXCEPTION 'STALE_POLICY_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'STALE_POLICY_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'Permission proposal is stale; current policy version is 3%' THEN RAISE; END IF;
  END;
  IF EXISTS (
    SELECT 1 FROM public.palma_permission_grants
    WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      AND permission_id = 'finance.journal.approve'
  ) THEN
    RAISE EXCEPTION 'Stale proposal created a permission grant';
  END IF;

  v_regrant_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'finance', 'finance.journal.draft', 'allow',
    NULL, NULL, NULL, 'Regrant after immutable revocation', 3
  );
  PERFORM public.palma_record_permission_approval(
    v_regrant_proposal, '20000000-0000-4000-8000-000000000002', 'approved', 'Independent regrant approval'
  );
  v_version := public.palma_apply_permission_change(
    v_regrant_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 4 THEN RAISE EXCEPTION 'Expected policy version 4 after regrant, got %', v_version; END IF;
  v_snapshot := public.palma_get_permission_snapshot('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  IF jsonb_array_length(v_snapshot->'grants') <> 1
     OR (v_snapshot->'grants'->0->>'grantVersion')::integer <> 2 THEN
    RAISE EXCEPTION 'Regrant did not create a new immutable grant version';
  END IF;

  -- Explicitly grant the tenant-A requester the exact agent test permissions.
  -- The agent claim API will revalidate these grants and the current policy version.
  v_agent_draft_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'user', '10000000-0000-4000-8000-000000000001', NULL,
    'finance.journal.draft', 'allow', NULL, NULL, NULL,
    'Agent CI draft permission', 4
  );
  PERFORM public.palma_record_permission_approval(
    v_agent_draft_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI permission grant'
  );
  v_version := public.palma_apply_permission_change(
    v_agent_draft_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 5 THEN RAISE EXCEPTION 'Expected agent draft policy version 5, got %', v_version; END IF;

  v_agent_approve_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'user', '10000000-0000-4000-8000-000000000001', NULL,
    'finance.journal.approve', 'allow', NULL, NULL, NULL,
    'Agent CI maker-checker permission', 5
  );
  PERFORM public.palma_record_permission_approval(
    v_agent_approve_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI maker-checker grant'
  );
  v_version := public.palma_apply_permission_change(
    v_agent_approve_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 6 THEN RAISE EXCEPTION 'Expected agent approval policy version 6, got %', v_version; END IF;

  v_snapshot := public.palma_get_permission_snapshot('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  IF (v_snapshot->>'policyVersion')::integer <> 6
     OR jsonb_array_length(v_snapshot->'grants') <> 3 THEN
    RAISE EXCEPTION 'Agent CI permission grants or policy version are not visible in snapshot';
  END IF;
END;
$;
RESET ROLE;

DO $$
BEGIN
  BEGIN
    UPDATE public.palma_permission_catalog SET risk = 'low' WHERE permission_id = 'finance.journal.draft';
    RAISE EXCEPTION 'IMMUTABILITY_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'IMMUTABILITY_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'PALMA permission registry records are append-only%' THEN RAISE; END IF;
  END;
END $$;
