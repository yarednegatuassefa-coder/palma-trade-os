-- Disposable rollback-atomicity fixture. Never run against production.
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, subject_type, subject_role, permission_id,
  effect, reason, proposed_by, expected_policy_version
) VALUES (
  '77777777-7777-4777-8777-777777777777',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'grant', 'role', 'finance', 'procurement.request.create',
  'allow', 'Rollback atomicity fault-injection test',
  '10000000-0000-4000-8000-000000000001', 6
);
INSERT INTO public.palma_permission_change_approvals (
  proposal_id, company_id, approver_id, decision, reason
) VALUES (
  '77777777-7777-4777-8777-777777777777',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Independent rollback-test approval'
);
CREATE OR REPLACE FUNCTION public.palma_test_fail_registry_application()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.proposal_id = '77777777-7777-4777-8777-777777777777' THEN
    RAISE EXCEPTION 'PALMA_TEST_FORCED_APPLICATION_FAILURE';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER palma_test_fail_registry_application
BEFORE INSERT ON public.palma_permission_change_applications
FOR EACH ROW EXECUTE FUNCTION public.palma_test_fail_registry_application();
