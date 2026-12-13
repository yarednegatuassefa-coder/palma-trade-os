-- Two-session procurement command/revocation race. Never run against production.
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, target_grant_id, reason, proposed_by, expected_policy_version
)
SELECT
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'revoke', g.grant_id, 'Revoke procurement request-create permission in race test',
  '10000000-0000-4000-8000-000000000001', 6
FROM public.palma_permission_grants g
WHERE g.company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  AND g.subject_type = 'role' AND g.subject_role = 'founder_a'
  AND g.permission_id = 'procurement.request.create'
  AND g.effect = 'allow'
  AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id);

INSERT INTO public.palma_permission_change_approvals (
  proposal_id, company_id, approver_id, decision, reason
) VALUES (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Independent approval for procurement revocation race'
);

CREATE OR REPLACE FUNCTION public.palma_test_delay_purchase_request_insert()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.purpose LIKE 'Policy lock race request:%' THEN
    PERFORM pg_sleep(2);
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER palma_test_delay_purchase_request_insert
BEFORE INSERT ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.palma_test_delay_purchase_request_insert();
