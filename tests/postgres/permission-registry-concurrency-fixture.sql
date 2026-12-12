-- Disposable multi-session permission-registry race fixture. Never run against production.
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, subject_type, subject_role, permission_id,
  effect, reason, proposed_by, expected_policy_version
) VALUES (
  'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'grant', 'role', 'finance', 'finance.journal.approve',
  'allow', 'Concurrent apply idempotency race test',
  '10000000-0000-4000-8000-000000000001', 4
);
INSERT INTO public.palma_permission_change_approvals (
  proposal_id, company_id, approver_id, decision, reason
) VALUES (
  'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Concurrent apply test approval'
);
CREATE OR REPLACE FUNCTION public.palma_test_delay_policy_update()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_sleep(1);
  RETURN NEW;
END;
$$;
CREATE TRIGGER palma_test_delay_policy_update
BEFORE UPDATE ON public.palma_company_policy_versions
FOR EACH ROW EXECUTE FUNCTION public.palma_test_delay_policy_update();
