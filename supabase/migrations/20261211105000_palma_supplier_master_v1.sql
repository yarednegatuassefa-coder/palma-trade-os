-- Company-scoped supplier master for controlled procurement and accounts payable.
-- Requires the append-only audit function from palma_append_only_governance_v1.

CREATE TABLE public.suppliers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  supplier_code text NOT NULL,
  legal_name text NOT NULL,
  trading_name text,
  tax_identifier text,
  contact_name text,
  email text,
  phone text,
  address text,
  default_payment_terms_days integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending_review',
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT suppliers_code_format CHECK(supplier_code ~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'),
  CONSTRAINT suppliers_legal_name CHECK(length(trim(legal_name)) BETWEEN 2 AND 200),
  CONSTRAINT suppliers_payment_terms CHECK(default_payment_terms_days BETWEEN 0 AND 365),
  CONSTRAINT suppliers_status CHECK(status IN('pending_review','active','inactive','blocked')),
  CONSTRAINT suppliers_company_code_unique UNIQUE(company_id,supplier_code),
  CONSTRAINT suppliers_id_company_unique UNIQUE(id,company_id)
);

CREATE UNIQUE INDEX suppliers_company_tax_identifier_uidx
  ON public.suppliers(company_id,tax_identifier)
  WHERE tax_identifier IS NOT NULL AND length(trim(tax_identifier))>0;
CREATE INDEX suppliers_company_status_name_idx
  ON public.suppliers(company_id,status,legal_name);

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.suppliers FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.suppliers TO authenticated;

CREATE POLICY "members read suppliers" ON public.suppliers
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=suppliers.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY "procurement roles create suppliers" ON public.suppliers
FOR INSERT TO authenticated WITH CHECK(
  created_by=(SELECT auth.uid()) AND EXISTS(
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id=suppliers.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
      AND m.role IN('founder_a','founder_b','finance','operations')
  )
);
CREATE POLICY "procurement roles update suppliers" ON public.suppliers
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=suppliers.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=suppliers.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));

CREATE OR REPLACE FUNCTION public.guard_supplier_master()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE v_role text;
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS NULL OR v_role NOT IN('founder_a','founder_b','finance','operations')
    THEN RAISE EXCEPTION 'User is not authorised to manage suppliers'; END IF;
  IF TG_OP='INSERT' THEN
    NEW.created_by:=auth.uid();
    NEW.supplier_code:=upper(trim(NEW.supplier_code));
    NEW.legal_name:=trim(NEW.legal_name);
    IF NEW.trading_name IS NOT NULL THEN NEW.trading_name:=nullif(trim(NEW.trading_name),''); END IF;
    IF NEW.tax_identifier IS NOT NULL THEN NEW.tax_identifier:=nullif(trim(NEW.tax_identifier),''); END IF;
    IF NEW.status<>'pending_review' THEN RAISE EXCEPTION 'New suppliers must start pending review'; END IF;
  ELSE
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.company_id IS DISTINCT FROM OLD.company_id
      OR NEW.supplier_code IS DISTINCT FROM OLD.supplier_code OR NEW.created_by IS DISTINCT FROM OLD.created_by
      THEN RAISE EXCEPTION 'Supplier identity and creator are immutable'; END IF;
    IF NEW.status IS DISTINCT FROM OLD.status AND v_role NOT IN('founder_a','finance')
      THEN RAISE EXCEPTION 'Only Founder A or Finance may change supplier status'; END IF;
    NEW.legal_name:=trim(NEW.legal_name);
    IF NEW.trading_name IS NOT NULL THEN NEW.trading_name:=nullif(trim(NEW.trading_name),''); END IF;
    IF NEW.tax_identifier IS NOT NULL THEN NEW.tax_identifier:=nullif(trim(NEW.tax_identifier),''); END IF;
    NEW.updated_at:=now();
  END IF;
  IF length(NEW.legal_name)<2 OR length(NEW.legal_name)>200
    THEN RAISE EXCEPTION 'Supplier legal name must contain 2 to 200 characters'; END IF;
  IF NEW.default_payment_terms_days<0 OR NEW.default_payment_terms_days>365
    THEN RAISE EXCEPTION 'Supplier payment terms must be between 0 and 365 days'; END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER suppliers_guard
BEFORE INSERT OR UPDATE ON public.suppliers
FOR EACH ROW EXECUTE FUNCTION public.guard_supplier_master();

CREATE TRIGGER suppliers_audit_event
AFTER INSERT OR UPDATE ON public.suppliers
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE INDEX purchase_orders_company_supplier_idx
  ON public.purchase_orders(company_id,supplier_id);

ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_supplier_company_fk
  FOREIGN KEY(supplier_id,company_id) REFERENCES public.suppliers(id,company_id);

CREATE OR REPLACE FUNCTION public.guard_purchase_order_supplier()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE v_supplier_status text;
BEGIN
  IF TG_OP='INSERT' OR NEW.supplier_id IS DISTINCT FROM OLD.supplier_id
     OR (NEW.status='approved' AND OLD.status IS DISTINCT FROM 'approved') THEN
    SELECT s.status INTO v_supplier_status
    FROM public.suppliers s
    WHERE s.id=NEW.supplier_id AND s.company_id=NEW.company_id;
    IF v_supplier_status IS DISTINCT FROM 'active'
      THEN RAISE EXCEPTION 'Purchase orders require an active supplier in the same company'; END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER purchase_order_supplier_guard
BEFORE INSERT OR UPDATE OF supplier_id,status ON public.purchase_orders
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_supplier();
