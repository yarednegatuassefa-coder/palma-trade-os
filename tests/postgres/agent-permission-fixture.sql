-- Seed only the exact tenant-A permissions needed by agent CI tests.
-- Runs after all pre-existing permission-registry/procurement tests, so it does
-- not alter their expected policy-version sequence.
SET ROLE service_role;

DO $agent_permissions$
DECLARE
  v_version integer;
  v_proposal uuid;
  v_snapshot jsonb;
BEGIN
  SELECT policy_version INTO v_version
  FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF NOT FOUND THEN RAISE EXCEPTION 'Tenant-A permission policy version fixture is missing'; END IF;

  v_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'user', '10000000-0000-4000-8000-000000000001', NULL,
    'finance.journal.draft', 'allow', NULL, NULL, NULL,
    'Agent CI requester permission', v_version
  );
  PERFORM public.palma_record_permission_approval(
    v_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI requester permission'
  );
  v_version := public.palma_apply_permission_change(
    v_proposal, '20000000-0000-4000-8000-000000000002'
  );

  v_proposal := public.palma_submit_permission_change(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'founder_a',
    'finance.journal.approve', 'allow', NULL, NULL, NULL,
    'Agent CI maker-checker authority', v_version
  );
  PERFORM public.palma_record_permission_approval(
    v_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI checker authority'
  );
  v_version := public.palma_apply_permission_change(
    v_proposal, '20000000-0000-4000-8000-000000000002'
  );

  IF v_version <> 10 THEN RAISE EXCEPTION 'Expected agent fixture policy version 10, got %', v_version; END IF;

  v_snapshot := public.palma_get_permission_snapshot('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  IF (v_snapshot->>'policyVersion')::integer <> v_version
     OR NOT EXISTS (
       SELECT 1 FROM jsonb_array_elements(v_snapshot->'grants') g
       WHERE g->>'permissionId' = 'finance.journal.draft'
         AND g->>'subjectType' = 'user'
         AND g->>'subjectId' = '10000000-0000-4000-8000-000000000001'
         AND g->>'effect' = 'allow'
     )
     OR NOT EXISTS (
       SELECT 1 FROM jsonb_array_elements(v_snapshot->'grants') g
       WHERE g->>'permissionId' = 'finance.journal.approve'
         AND g->>'subjectType' = 'role'
         AND g->>'subjectId' = 'founder_a'
         AND g->>'effect' = 'allow'
     ) THEN
    RAISE EXCEPTION 'Explicit agent CI requester/checker permissions were not committed';
  END IF;
END;
$agent_permissions$;

RESET ROLE;
