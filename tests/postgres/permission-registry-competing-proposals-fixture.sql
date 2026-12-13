-- Disposable competing-proposal fixture. Never run against production.
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, subject_type, subject_role, permission_id,
  effect, reason, proposed_by, expected_policy_version
) VALUES
(
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'grant', 'role', 'finance', 'procurement.request.update',
  'allow', 'Competing proposal A at same expected policy version',
  '10000000-0000-4000-8000-000000000001', 5
),
(
  'ffffffff-ffff-4fff-8fff-ffffffffffff',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'grant', 'role', 'operations', 'commercial.evidence.record',
  'allow', 'Competing proposal B at same expected policy version',
  '10000000-0000-4000-8000-000000000001', 5
);
INSERT INTO public.palma_permission_change_approvals (
  proposal_id, company_id, approver_id, decision, reason
) VALUES
(
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Approved proposal A'
),
(
  'ffffffff-ffff-4fff-8fff-ffffffffffff',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Approved proposal B'
);
CREATE OR REPLACE FUNCTION public.palma_test_delay_policy_increment()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_sleep(1);
  RETURN NEW;
END;
$$;
CREATE TRIGGER palma_test_delay_policy_increment
BEFORE UPDATE ON public.palma_company_policy_versions
FOR EACH ROW EXECUTE FUNCTION public.palma_test_delay_policy_increment();
