-- Applied as migration palma_approval_policy_performance_v1.
-- Consolidates permissive UPDATE policies while preserving requester edits and Founder A decisions.
DROP POLICY IF EXISTS "founder_a decides approval requests" ON public.approval_requests;
DROP POLICY IF EXISTS "requesters edit own pending approval requests" ON public.approval_requests;
CREATE POLICY "requesters and founder_a update approval requests" ON public.approval_requests FOR UPDATE TO authenticated
USING(
 (status='pending' AND requested_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
 OR EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'))
WITH CHECK(
 (status='pending' AND requested_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
 OR EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'));

DROP POLICY IF EXISTS "founder_a decides purchase requests" ON public.purchase_requests;
DROP POLICY IF EXISTS "requesters edit own unapproved purchase requests" ON public.purchase_requests;
CREATE POLICY "requesters and founder_a update purchase requests" ON public.purchase_requests FOR UPDATE TO authenticated
USING(
 (status IN('draft','submitted') AND requested_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
 OR EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'))
WITH CHECK(
 (status IN('draft','submitted') AND requested_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
 OR EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'));

CREATE INDEX IF NOT EXISTS accounting_periods_closed_by_idx ON public.accounting_periods(closed_by) WHERE closed_by IS NOT NULL;
CREATE INDEX IF NOT EXISTS journal_entries_created_by_idx ON public.journal_entries(created_by) WHERE created_by IS NOT NULL;
CREATE INDEX IF NOT EXISTS journal_entries_posted_by_idx ON public.journal_entries(posted_by) WHERE posted_by IS NOT NULL;
