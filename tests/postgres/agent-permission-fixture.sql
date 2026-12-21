-- Seed only the exact tenant-A permissions needed by agent CI tests.
-- Runs after all pre-existing permission-registry/procurement tests, so it does
-- not alter their expected policy-version sequence. Uses actor-bound human RPCs.
SET ROLE service_role;
CREATE TEMP TABLE agent_ci_policy_context AS
SELECT policy_version
FROM public.palma_company_policy_versions
WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
GRANT SELECT ON agent_ci_policy_context TO authenticated;
RESET ROLE;

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';

DO $agent_permissions$
DECLARE
  v_version integer;
  v_proposal uuid;
BEGIN
  SELECT policy_version INTO v_version FROM pg_temp.agent_ci_policy_context;
  IF v_version IS NULL THEN RAISE EXCEPTION 'Tenant-A permission policy version fixture is missing'; END IF;

  v_proposal := public.palma_submit_permission_change_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'user', '10000000-0000-4000-8000-000000000001', NULL,
    'finance.journal.draft', 'allow', NULL, NULL, NULL,
    'Agent CI requester permission', v_version
  );
  PERFORM set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', false);
  PERFORM public.palma_record_permission_approval_authenticated(
    v_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI requester permission'
  );
  v_version := public.palma_apply_permission_change_authenticated(
    v_proposal, '20000000-0000-4000-8000-000000000002'
  );

  PERFORM set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', false);
  v_proposal := public.palma_submit_permission_change_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'founder_a',
    'finance.journal.approve', 'allow', NULL, NULL, NULL,
    'Agent CI maker-checker authority', v_version
  );
  PERFORM set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', false);
  PERFORM public.palma_record_permission_approval_authenticated(
    v_proposal, '20000000-0000-4000-8000-000000000002',
    'approved', 'Independent agent CI checker authority'
  );
  v_version := public.palma_apply_permission_change_authenticated(
    v_proposal, '20000000-0000-4000-8000-000000000002'
  );
  IF v_version <> 10 THEN RAISE EXCEPTION 'Expected agent fixture policy version 10, got %', v_version; END IF;
END;
$agent_permissions$;

RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE service_role;
DO $agent_permission_snapshot$
DECLARE
  v_snapshot jsonb;
  v_version integer;
BEGIN
  SELECT policy_version INTO v_version
  FROM public.palma_company_policy_versions
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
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
$agent_permission_snapshot$;
RESET ROLE;
