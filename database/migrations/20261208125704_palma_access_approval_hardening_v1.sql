-- Applied as migration palma_access_approval_hardening_v1.
-- Removes global and schema-specific default access for client roles.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE ALL ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "authorized roles update approval_requests" ON public.approval_requests;
CREATE POLICY "requesters edit own pending approval requests" ON public.approval_requests FOR UPDATE TO authenticated
USING(status='pending' AND requested_by=(SELECT auth.uid()) AND EXISTS(
 SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
WITH CHECK(status='pending' AND requested_by=(SELECT auth.uid()) AND EXISTS(
 SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "founder_a decides approval requests" ON public.approval_requests FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=approval_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'));

DROP POLICY IF EXISTS "authorized roles update purchase_requests" ON public.purchase_requests;
CREATE POLICY "requesters edit own unapproved purchase requests" ON public.purchase_requests FOR UPDATE TO authenticated
USING(status IN('draft','submitted') AND requested_by=(SELECT auth.uid()) AND EXISTS(
 SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active))
WITH CHECK(status IN('draft','submitted') AND requested_by=(SELECT auth.uid()) AND EXISTS(
 SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "founder_a decides purchase requests" ON public.purchase_requests FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=purchase_requests.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'));

CREATE OR REPLACE FUNCTION public.guard_approval_request_decision()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.status<>'pending' OR NEW.decided_by IS NOT NULL OR NEW.decided_at IS NOT NULL THEN RAISE EXCEPTION 'Approval requests must be submitted pending and undecided'; END IF;
  IF auth.uid() IS NOT NULL AND NEW.requested_by<>auth.uid() THEN RAISE EXCEPTION 'Submit as the authenticated user'; END IF;
  RETURN NEW;
 END IF;
 IF OLD.status<>'pending' THEN RAISE EXCEPTION 'A decided approval request is immutable'; END IF;
 IF NEW.status IN('approved','rejected') THEN
  IF NOT EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=NEW.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a')
   THEN RAISE EXCEPTION 'Only Founder A may decide an approval request'; END IF;
  NEW.decided_by:=auth.uid(); NEW.decided_at:=now();
 ELSIF NEW.status<>'pending' THEN RAISE EXCEPTION 'Invalid approval request status transition';
 END IF;
 RETURN NEW;
END; $$;
CREATE TRIGGER approval_request_decision_guard BEFORE INSERT OR UPDATE ON public.approval_requests
FOR EACH ROW EXECUTE FUNCTION public.guard_approval_request_decision();

CREATE OR REPLACE FUNCTION public.guard_purchase_request_decision()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.status NOT IN('draft','submitted') OR NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL
   THEN RAISE EXCEPTION 'Purchase requests must be created draft/submitted and unapproved'; END IF;
  IF auth.uid() IS NOT NULL AND NEW.requested_by IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'Create as authenticated user'; END IF;
  RETURN NEW;
 END IF;
 IF OLD.status IN('approved','rejected','converted','cancelled') THEN RAISE EXCEPTION 'Finalised purchase request is immutable'; END IF;
 IF NEW.status IN('approved','rejected') THEN
  IF NOT EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=NEW.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a')
   THEN RAISE EXCEPTION 'Only Founder A may approve or reject a purchase request'; END IF;
  NEW.approved_by:=auth.uid(); NEW.approved_at:=now();
 ELSIF NEW.status NOT IN('draft','submitted','cancelled') THEN RAISE EXCEPTION 'Invalid purchase request status transition';
 END IF;
 RETURN NEW;
END; $$;
CREATE TRIGGER purchase_request_decision_guard BEFORE INSERT OR UPDATE ON public.purchase_requests
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_request_decision();
