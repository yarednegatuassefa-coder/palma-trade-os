-- Disposable approval race fixture. Never run against production.
INSERT INTO auth.users (id) VALUES ('30000000-0000-4000-8000-000000000003');
INSERT INTO public.company_memberships (company_id, user_id, role, active)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','30000000-0000-4000-8000-000000000003','operations',true);
INSERT INTO public.palma_registry_admin_grants
  (company_id, user_id, can_propose, can_approve, grant_version, created_by)
VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','30000000-0000-4000-8000-000000000003',false,true,1,'10000000-0000-4000-8000-000000000001');
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, subject_type, subject_role, permission_id,
  effect, reason, proposed_by, expected_policy_version
) VALUES (
  'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'grant', 'role', 'operations', 'documents.record',
  'allow', 'Concurrent approval uniqueness race',
  '10000000-0000-4000-8000-000000000001', 5
);
CREATE OR REPLACE FUNCTION public.palma_test_delay_approval_insert()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_sleep(1);
  RETURN NEW;
END;
$$;
CREATE TRIGGER palma_test_delay_approval_insert
BEFORE INSERT ON public.palma_permission_change_approvals
FOR EACH ROW EXECUTE FUNCTION public.palma_test_delay_approval_insert();
