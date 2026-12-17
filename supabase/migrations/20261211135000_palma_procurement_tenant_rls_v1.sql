-- Enforce tenant isolation for the procurement headers.
-- Earlier procurement policies existed but the two parent tables were not
-- consistently protected by RLS. Enabling RLS closes cross-company reads.
ALTER TABLE public.purchase_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchase_orders ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.purchase_requests FROM anon, authenticated;
REVOKE ALL ON public.purchase_orders FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.purchase_requests TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.purchase_orders TO authenticated;

DROP POLICY IF EXISTS "members read purchase requests" ON public.purchase_requests;
CREATE POLICY "members read purchase requests" ON public.purchase_requests
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_requests.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

DROP POLICY IF EXISTS "procurement roles create purchase requests" ON public.purchase_requests;
CREATE POLICY "procurement roles create purchase requests" ON public.purchase_requests
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_requests.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));

DROP POLICY IF EXISTS "procurement roles update purchase requests" ON public.purchase_requests;
CREATE POLICY "procurement roles update purchase requests" ON public.purchase_requests
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_requests.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_requests.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));

DROP POLICY IF EXISTS "members read purchase orders" ON public.purchase_orders;
CREATE POLICY "members read purchase orders" ON public.purchase_orders
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_orders.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

DROP POLICY IF EXISTS "procurement roles insert purchase orders" ON public.purchase_orders;
CREATE POLICY "procurement roles insert purchase orders" ON public.purchase_orders
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_orders.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));

DROP POLICY IF EXISTS "procurement roles update purchase orders" ON public.purchase_orders;
CREATE POLICY "procurement roles update purchase orders" ON public.purchase_orders
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_orders.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=purchase_orders.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));
