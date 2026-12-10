-- Minimal disposable fixtures for governance migration integration tests.
CREATE TABLE public.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  actor_user_id uuid,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id uuid,
  before_data jsonb,
  after_data jsonb,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.inventory_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  product_id uuid NOT NULL DEFAULT gen_random_uuid(),
  location_id uuid NOT NULL DEFAULT gen_random_uuid(),
  movement_type text NOT NULL DEFAULT 'receipt',
  quantity_delta numeric NOT NULL,
  unit_cost numeric,
  batch_code text,
  reference_type text,
  reference_id uuid,
  reason text,
  recorded_by uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.inventory_movements ENABLE ROW LEVEL SECURITY;
CREATE POLICY "authorized roles insert inventory_movements"
ON public.inventory_movements FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=inventory_movements.company_id
    AND m.user_id=auth.uid() AND m.active
));
GRANT SELECT, INSERT, UPDATE, DELETE ON public.inventory_movements TO authenticated;

CREATE TABLE public.purchase_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  requested_by uuid,
  purpose text NOT NULL DEFAULT 'CI request',
  estimated_total numeric NOT NULL DEFAULT 1,
  currency char(3) NOT NULL DEFAULT 'ETB',
  status text NOT NULL DEFAULT 'draft',
  approved_by uuid,
  approved_at timestamptz,
  approval_notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.purchase_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  order_number text NOT NULL DEFAULT 'CI-PO-1',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.approval_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  requested_by uuid,
  request_type text NOT NULL DEFAULT 'purchase',
  entity_type text NOT NULL DEFAULT 'purchase_request',
  entity_id uuid,
  amount numeric,
  currency char(3) NOT NULL DEFAULT 'ETB',
  justification text NOT NULL DEFAULT 'CI approval test',
  status text NOT NULL DEFAULT 'pending',
  decided_by uuid,
  decision_note text,
  decided_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.purchase_requests, public.purchase_orders, public.approval_requests TO authenticated;
