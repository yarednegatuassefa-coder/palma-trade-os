-- Two-session procurement approval/revocation race. Never run against production.
-- The preceding request-create revocation race must have advanced policy v6 -> v7
-- and left the in-flight request draft with its submission permission intact.
INSERT INTO public.palma_permission_change_proposals (
  proposal_id, company_id, action, target_grant_id, reason, proposed_by, expected_policy_version
)
SELECT
  'abababab-abab-4bab-8bab-abababababab',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'revoke', g.grant_id,
  'Revoke procurement request-approval permission during a concurrent decision',
  '10000000-0000-4000-8000-000000000001', 7
FROM public.palma_permission_grants g
WHERE g.company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  AND g.subject_type = 'role' AND g.subject_role = 'founder_a'
  AND g.permission_id = 'procurement.request.approve'
  AND g.effect = 'allow'
  AND NOT EXISTS (
    SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id
  );

INSERT INTO public.palma_permission_change_approvals (
  proposal_id, company_id, approver_id, decision, reason
) VALUES (
  'abababab-abab-4bab-8bab-abababababab',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'approved', 'Independent approval for procurement decision/revocation race'
);

CREATE OR REPLACE FUNCTION public.palma_test_delay_purchase_request_decision()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'approved' AND NEW.purpose LIKE 'Policy lock race request:%' THEN
    PERFORM pg_sleep(2);
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER palma_test_delay_purchase_request_decision
BEFORE UPDATE ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.palma_test_delay_purchase_request_decision();
