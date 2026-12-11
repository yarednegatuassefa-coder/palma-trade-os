-- Supplier invoice intake, strict three-way matching, AP proposals and
-- inventory freight-valuation proposals. Nothing in this migration posts a
-- journal, recognises a payable, initiates payment or mutates posted inventory.

CREATE TABLE public.supplier_invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  supplier_id uuid NOT NULL,
  purchase_order_id uuid NOT NULL,
  invoice_number text NOT NULL,
  invoice_date date NOT NULL,
  due_date date NOT NULL,
  currency char(3) NOT NULL DEFAULT 'ETB',
  subtotal_minor bigint NOT NULL CHECK(subtotal_minor>0),
  tax_minor bigint NOT NULL DEFAULT 0 CHECK(tax_minor>=0),
  freight_minor bigint NOT NULL DEFAULT 0 CHECK(freight_minor>=0),
  total_minor bigint NOT NULL CHECK(total_minor>0),
  status text NOT NULL DEFAULT 'draft',
  source_document_ref text,
  source_document_sha256 text,
  revision_reason text,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  submitted_by uuid REFERENCES auth.users(id),
  submitted_at timestamptz,
  matched_by uuid REFERENCES auth.users(id),
  matched_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT supplier_invoices_currency_etb CHECK(currency='ETB'),
  CONSTRAINT supplier_invoices_total_check CHECK(total_minor=subtotal_minor+tax_minor+freight_minor),
  CONSTRAINT supplier_invoices_due_date_check CHECK(due_date>=invoice_date),
  CONSTRAINT supplier_invoices_status_check CHECK(status IN('draft','submitted','matched','exception','approved','posted','void')),
  CONSTRAINT supplier_invoices_number_check CHECK(length(trim(invoice_number)) BETWEEN 1 AND 100),
  CONSTRAINT supplier_invoices_source_hash_check CHECK(source_document_sha256 IS NULL OR source_document_sha256 ~ '^[0-9a-f]{64}$'),
  CONSTRAINT supplier_invoices_supplier_company_fk FOREIGN KEY(supplier_id,company_id) REFERENCES public.suppliers(id,company_id),
  CONSTRAINT supplier_invoices_po_company_fk FOREIGN KEY(purchase_order_id,company_id) REFERENCES public.purchase_orders(id,company_id),
  CONSTRAINT supplier_invoices_id_company_unique UNIQUE(id,company_id),
  CONSTRAINT supplier_invoices_supplier_number_unique UNIQUE(company_id,supplier_id,invoice_number)
);
CREATE INDEX supplier_invoices_company_status_due_idx
  ON public.supplier_invoices(company_id,status,due_date);
CREATE INDEX supplier_invoices_company_po_idx
  ON public.supplier_invoices(company_id,purchase_order_id);

CREATE TABLE public.supplier_invoice_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  supplier_invoice_id uuid NOT NULL,
  line_number integer NOT NULL CHECK(line_number>0),
  product_id uuid NOT NULL,
  description text NOT NULL,
  invoiced_quantity_milli bigint NOT NULL CHECK(invoiced_quantity_milli>0),
  unit_price_minor bigint NOT NULL CHECK(unit_price_minor>0),
  line_subtotal_minor bigint GENERATED ALWAYS AS
    (round(invoiced_quantity_milli::numeric*unit_price_minor::numeric/1000)::bigint) STORED,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT supplier_invoice_lines_invoice_company_fk FOREIGN KEY(supplier_invoice_id,company_id)
    REFERENCES public.supplier_invoices(id,company_id),
  CONSTRAINT supplier_invoice_lines_product_company_fk FOREIGN KEY(product_id,company_id)
    REFERENCES public.products(id,company_id),
  CONSTRAINT supplier_invoice_lines_number_unique UNIQUE(supplier_invoice_id,line_number),
  CONSTRAINT supplier_invoice_lines_product_unique UNIQUE(supplier_invoice_id,product_id),
  CONSTRAINT supplier_invoice_lines_id_company_unique UNIQUE(id,company_id)
);
CREATE INDEX supplier_invoice_lines_company_invoice_idx
  ON public.supplier_invoice_lines(company_id,supplier_invoice_id);

-- A two-column unique key is required for tenant-safe composite foreign keys.
CREATE UNIQUE INDEX IF NOT EXISTS purchase_order_lines_id_company_uidx
  ON public.purchase_order_lines(id,company_id);

CREATE TABLE public.supplier_invoice_match_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  supplier_invoice_id uuid NOT NULL,
  purchase_order_id uuid NOT NULL,
  run_number integer NOT NULL CHECK(run_number>0),
  idempotency_key text NOT NULL CHECK(length(trim(idempotency_key)) BETWEEN 8 AND 128),
  status text NOT NULL CHECK(status IN('matched','exception')),
  exception_codes text[] NOT NULL DEFAULT '{}',
  result_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
  matched_by uuid NOT NULL REFERENCES auth.users(id),
  matched_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT supplier_invoice_match_run_invoice_fk FOREIGN KEY(supplier_invoice_id,company_id)
    REFERENCES public.supplier_invoices(id,company_id),
  CONSTRAINT supplier_invoice_match_run_po_fk FOREIGN KEY(purchase_order_id,company_id)
    REFERENCES public.purchase_orders(id,company_id),
  CONSTRAINT supplier_invoice_match_run_number_unique UNIQUE(supplier_invoice_id,run_number),
  CONSTRAINT supplier_invoice_match_run_idempotency_unique UNIQUE(company_id,idempotency_key),
  CONSTRAINT supplier_invoice_match_run_id_company_unique UNIQUE(id,company_id)
);
CREATE INDEX supplier_invoice_match_runs_company_invoice_idx
  ON public.supplier_invoice_match_runs(company_id,supplier_invoice_id,matched_at DESC);

CREATE TABLE public.supplier_invoice_match_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  match_run_id uuid NOT NULL,
  supplier_invoice_line_id uuid NOT NULL,
  purchase_order_line_id uuid,
  invoiced_quantity_milli bigint NOT NULL CHECK(invoiced_quantity_milli>0),
  accepted_quantity_milli bigint NOT NULL DEFAULT 0 CHECK(accepted_quantity_milli>=0),
  invoice_unit_price_minor bigint NOT NULL CHECK(invoice_unit_price_minor>0),
  po_unit_price_minor bigint,
  line_status text NOT NULL CHECK(line_status IN('matched','exception')),
  exception_codes text[] NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT supplier_invoice_match_line_run_fk FOREIGN KEY(match_run_id,company_id)
    REFERENCES public.supplier_invoice_match_runs(id,company_id),
  CONSTRAINT supplier_invoice_match_line_invoice_fk FOREIGN KEY(supplier_invoice_line_id,company_id)
    REFERENCES public.supplier_invoice_lines(id,company_id),
  CONSTRAINT supplier_invoice_match_line_po_fk FOREIGN KEY(purchase_order_line_id,company_id)
    REFERENCES public.purchase_order_lines(id,company_id),
  CONSTRAINT supplier_invoice_match_line_unique UNIQUE(match_run_id,supplier_invoice_line_id)
);
CREATE INDEX supplier_invoice_match_lines_company_run_idx
  ON public.supplier_invoice_match_lines(company_id,match_run_id);

CREATE TABLE public.accounts_payable_proposals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  supplier_invoice_id uuid NOT NULL,
  supplier_id uuid NOT NULL,
  match_run_id uuid NOT NULL,
  invoice_number text NOT NULL,
  invoice_date date NOT NULL,
  due_date date NOT NULL,
  currency char(3) NOT NULL DEFAULT 'ETB',
  amount_minor bigint NOT NULL CHECK(amount_minor>0),
  status text NOT NULL DEFAULT 'pending_approval' CHECK(status='pending_approval'),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ap_proposal_invoice_unique UNIQUE(supplier_invoice_id),
  CONSTRAINT ap_proposal_invoice_fk FOREIGN KEY(supplier_invoice_id,company_id)
    REFERENCES public.supplier_invoices(id,company_id),
  CONSTRAINT ap_proposal_supplier_fk FOREIGN KEY(supplier_id,company_id)
    REFERENCES public.suppliers(id,company_id),
  CONSTRAINT ap_proposal_match_fk FOREIGN KEY(match_run_id,company_id)
    REFERENCES public.supplier_invoice_match_runs(id,company_id),
  CONSTRAINT ap_proposal_id_company_unique UNIQUE(id,company_id)
);
CREATE INDEX ap_proposals_company_due_idx
  ON public.accounts_payable_proposals(company_id,status,due_date);

CREATE TABLE public.inventory_valuation_proposals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  supplier_invoice_id uuid NOT NULL,
  match_run_id uuid NOT NULL,
  freight_minor bigint NOT NULL CHECK(freight_minor>=0),
  allocation_method text NOT NULL DEFAULT 'pro_rata_by_base_value'
    CHECK(allocation_method='pro_rata_by_base_value'),
  status text NOT NULL DEFAULT 'pending_review' CHECK(status='pending_review'),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT inventory_valuation_proposal_invoice_unique UNIQUE(supplier_invoice_id),
  CONSTRAINT inventory_valuation_proposal_invoice_fk FOREIGN KEY(supplier_invoice_id,company_id)
    REFERENCES public.supplier_invoices(id,company_id),
  CONSTRAINT inventory_valuation_proposal_match_fk FOREIGN KEY(match_run_id,company_id)
    REFERENCES public.supplier_invoice_match_runs(id,company_id),
  CONSTRAINT inventory_valuation_proposal_id_company_unique UNIQUE(id,company_id)
);

CREATE TABLE public.inventory_valuation_proposal_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  proposal_id uuid NOT NULL,
  purchase_order_line_id uuid NOT NULL,
  invoiced_quantity_milli bigint NOT NULL CHECK(invoiced_quantity_milli>0),
  base_value_minor bigint NOT NULL CHECK(base_value_minor>0),
  freight_allocated_minor bigint NOT NULL CHECK(freight_allocated_minor>=0),
  total_value_minor bigint NOT NULL CHECK(total_value_minor=base_value_minor+freight_allocated_minor),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT inventory_valuation_proposal_line_proposal_fk FOREIGN KEY(proposal_id,company_id)
    REFERENCES public.inventory_valuation_proposals(id,company_id),
  CONSTRAINT inventory_valuation_proposal_line_po_fk FOREIGN KEY(purchase_order_line_id,company_id)
    REFERENCES public.purchase_order_lines(id,company_id),
  CONSTRAINT inventory_valuation_proposal_line_unique UNIQUE(proposal_id,purchase_order_line_id)
);

-- Supplier invoice header authorization and state transitions.
CREATE OR REPLACE FUNCTION public.guard_supplier_invoice()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_role text;
  v_supplier_status text;
  v_po_supplier uuid;
  v_line_count integer;
  v_line_subtotal bigint;
BEGIN
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_role IS NULL OR v_role NOT IN('founder_a','founder_b','finance','operations')
    THEN RAISE EXCEPTION 'User is not authorised to manage supplier invoices'; END IF;

  IF TG_OP='INSERT' THEN
    IF NEW.status<>'draft' THEN RAISE EXCEPTION 'Supplier invoices must begin in draft'; END IF;
    NEW.created_by:=auth.uid();
    NEW.invoice_number:=upper(trim(NEW.invoice_number));
    SELECT s.status INTO v_supplier_status FROM public.suppliers s
    WHERE s.id=NEW.supplier_id AND s.company_id=NEW.company_id;
    IF v_supplier_status IS DISTINCT FROM 'active' THEN
      RAISE EXCEPTION 'Supplier invoice requires an active company supplier';
    END IF;
    SELECT po.supplier_id INTO v_po_supplier FROM public.purchase_orders po
    WHERE po.id=NEW.purchase_order_id AND po.company_id=NEW.company_id;
    IF v_po_supplier IS NULL OR v_po_supplier<>NEW.supplier_id THEN
      RAISE EXCEPTION 'Supplier invoice supplier must match its purchase order';
    END IF;
    IF NEW.source_document_sha256 IS NOT NULL THEN NEW.source_document_sha256:=lower(NEW.source_document_sha256); END IF;
    NEW.submitted_by:=NULL;
    NEW.submitted_at:=NULL;
    NEW.matched_by:=NULL;
    NEW.matched_at:=NULL;
  ELSE
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.company_id IS DISTINCT FROM OLD.company_id
      OR NEW.supplier_id IS DISTINCT FROM OLD.supplier_id
      OR NEW.purchase_order_id IS DISTINCT FROM OLD.purchase_order_id
      OR NEW.invoice_number IS DISTINCT FROM OLD.invoice_number
      OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
      RAISE EXCEPTION 'Supplier invoice identity and creator are immutable';
    END IF;

    IF OLD.status='draft' AND NEW.status='submitted' THEN
      SELECT count(*),coalesce(sum(l.line_subtotal_minor),0)
      INTO v_line_count,v_line_subtotal
      FROM public.supplier_invoice_lines l
      WHERE l.supplier_invoice_id=NEW.id AND l.company_id=NEW.company_id;
      IF v_line_count=0 THEN RAISE EXCEPTION 'Supplier invoice requires at least one line before submission'; END IF;
      IF v_line_subtotal<>NEW.subtotal_minor THEN RAISE EXCEPTION 'Invoice subtotal does not equal its line total'; END IF;
      NEW.submitted_by:=auth.uid();
      NEW.submitted_at:=now();
      NEW.matched_by:=NULL;
      NEW.matched_at:=NULL;
    ELSIF OLD.status='exception' AND NEW.status='draft' THEN
      IF length(trim(coalesce(NEW.revision_reason,'')))<5 THEN
        RAISE EXCEPTION 'A reason is required to revise an exception invoice';
      END IF;
      NEW.submitted_by:=NULL;
      NEW.submitted_at:=NULL;
      NEW.matched_by:=NULL;
      NEW.matched_at:=NULL;
    ELSIF OLD.status='submitted' AND NEW.status IN('matched','exception') THEN
      IF NEW.matched_by IS DISTINCT FROM auth.uid() OR NEW.matched_at IS NULL
        OR NEW.subtotal_minor IS DISTINCT FROM OLD.subtotal_minor
        OR NEW.tax_minor IS DISTINCT FROM OLD.tax_minor
        OR NEW.freight_minor IS DISTINCT FROM OLD.freight_minor
        OR NEW.total_minor IS DISTINCT FROM OLD.total_minor
        OR NEW.invoice_date IS DISTINCT FROM OLD.invoice_date
        OR NEW.due_date IS DISTINCT FROM OLD.due_date
        OR NEW.source_document_ref IS DISTINCT FROM OLD.source_document_ref
        OR NEW.source_document_sha256 IS DISTINCT FROM OLD.source_document_sha256
        OR NEW.submitted_by IS DISTINCT FROM OLD.submitted_by
        OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at
        OR NEW.revision_reason IS DISTINCT FROM OLD.revision_reason THEN
        RAISE EXCEPTION 'Only the matching workflow may transition a submitted invoice';
      END IF;
    ELSIF OLD.status='draft' AND NEW.status='draft' THEN
      NULL;
    ELSE
      RAISE EXCEPTION 'Supplier invoice is locked in its current state';
    END IF;
    IF NEW.source_document_sha256 IS NOT NULL THEN NEW.source_document_sha256:=lower(NEW.source_document_sha256); END IF;
    NEW.updated_at:=now();
  END IF;

  IF length(trim(NEW.invoice_number))<1 OR length(trim(NEW.invoice_number))>100
    THEN RAISE EXCEPTION 'Supplier invoice number must contain 1 to 100 characters'; END IF;
  IF NEW.currency<>'ETB' OR NEW.total_minor<>NEW.subtotal_minor+NEW.tax_minor+NEW.freight_minor
    THEN RAISE EXCEPTION 'Supplier invoice currency or total is invalid'; END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER supplier_invoices_guard
BEFORE INSERT OR UPDATE ON public.supplier_invoices
FOR EACH ROW EXECUTE FUNCTION public.guard_supplier_invoice();

CREATE OR REPLACE FUNCTION public.guard_supplier_invoice_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE v_status text; v_role text; v_company uuid; v_invoice_id uuid;
BEGIN
  IF TG_OP='DELETE' THEN
    v_company:=OLD.company_id; v_invoice_id:=OLD.supplier_invoice_id;
  ELSE
    v_company:=NEW.company_id; v_invoice_id:=NEW.supplier_invoice_id;
  END IF;
  SELECT i.status INTO v_status FROM public.supplier_invoices i
  WHERE i.id=v_invoice_id AND i.company_id=v_company;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=v_company AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF auth.uid() IS NULL OR v_status IS DISTINCT FROM 'draft' OR v_role IS NULL
    OR v_role NOT IN('founder_a','founder_b','finance','operations') THEN
    RAISE EXCEPTION 'Invoice lines may only be changed by authorised staff while the invoice is draft';
  END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  IF v_status IS DISTINCT FROM 'draft' OR v_role IS NULL OR v_role NOT IN('founder_a','founder_b','finance','operations')
    THEN RAISE EXCEPTION 'Invoice lines may only be changed by authorised staff while the invoice is draft'; END IF;
  IF TG_OP='UPDATE' AND (NEW.id IS DISTINCT FROM OLD.id OR NEW.company_id IS DISTINCT FROM OLD.company_id
    OR NEW.supplier_invoice_id IS DISTINCT FROM OLD.supplier_invoice_id) THEN
    RAISE EXCEPTION 'Invoice line identity is immutable';
  END IF;
  NEW.description:=trim(NEW.description);
  IF length(NEW.description)<1 OR length(NEW.description)>500
    THEN RAISE EXCEPTION 'Invoice line description is invalid'; END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER supplier_invoice_lines_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.supplier_invoice_lines
FOR EACH ROW EXECUTE FUNCTION public.guard_supplier_invoice_line();

CREATE OR REPLACE FUNCTION public.reject_supplier_match_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
BEGIN
  RAISE EXCEPTION 'Supplier match and proposal records are immutable; create a new controlled revision';
END;
$$;

CREATE TRIGGER supplier_invoice_match_runs_immutable
BEFORE UPDATE OR DELETE ON public.supplier_invoice_match_runs
FOR EACH ROW EXECUTE FUNCTION public.reject_supplier_match_mutation();
CREATE TRIGGER supplier_invoice_match_lines_immutable
BEFORE UPDATE OR DELETE ON public.supplier_invoice_match_lines
FOR EACH ROW EXECUTE FUNCTION public.reject_supplier_match_mutation();
CREATE TRIGGER ap_proposals_immutable
BEFORE UPDATE OR DELETE ON public.accounts_payable_proposals
FOR EACH ROW EXECUTE FUNCTION public.reject_supplier_match_mutation();
CREATE TRIGGER inventory_valuation_proposals_immutable
BEFORE UPDATE OR DELETE ON public.inventory_valuation_proposals
FOR EACH ROW EXECUTE FUNCTION public.reject_supplier_match_mutation();
CREATE TRIGGER inventory_valuation_proposal_lines_immutable
BEFORE UPDATE OR DELETE ON public.inventory_valuation_proposal_lines
FOR EACH ROW EXECUTE FUNCTION public.reject_supplier_match_mutation();

-- Tenant-scoped RLS and narrow grants.
ALTER TABLE public.supplier_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.supplier_invoice_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.supplier_invoice_match_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.supplier_invoice_match_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts_payable_proposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_valuation_proposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_valuation_proposal_lines ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.supplier_invoices,public.supplier_invoice_lines,public.supplier_invoice_match_runs,
  public.supplier_invoice_match_lines,public.accounts_payable_proposals,public.inventory_valuation_proposals,
  public.inventory_valuation_proposal_lines FROM anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON public.supplier_invoices TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.supplier_invoice_lines TO authenticated;
GRANT SELECT,INSERT ON public.supplier_invoice_match_runs,public.supplier_invoice_match_lines,
  public.accounts_payable_proposals,public.inventory_valuation_proposals,
  public.inventory_valuation_proposal_lines TO authenticated;

CREATE POLICY supplier_invoices_member_read ON public.supplier_invoices
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=supplier_invoices.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY supplier_invoices_staff_create ON public.supplier_invoices
FOR INSERT TO authenticated WITH CHECK(created_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoices.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')
));
CREATE POLICY supplier_invoices_staff_update ON public.supplier_invoices
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoices.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoices.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','founder_b','finance','operations')
));

CREATE POLICY supplier_invoice_lines_member_read ON public.supplier_invoice_lines
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoice_lines.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY supplier_invoice_lines_draft_insert ON public.supplier_invoice_lines
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.supplier_invoices i JOIN public.company_memberships m ON m.company_id=i.company_id
  WHERE i.id=supplier_invoice_lines.supplier_invoice_id AND i.company_id=supplier_invoice_lines.company_id
    AND i.status='draft' AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));
CREATE POLICY supplier_invoice_lines_draft_update ON public.supplier_invoice_lines
FOR UPDATE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.supplier_invoices i JOIN public.company_memberships m ON m.company_id=i.company_id
  WHERE i.id=supplier_invoice_lines.supplier_invoice_id AND i.company_id=supplier_invoice_lines.company_id
    AND i.status='draft' AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
)) WITH CHECK(EXISTS(
  SELECT 1 FROM public.supplier_invoices i JOIN public.company_memberships m ON m.company_id=i.company_id
  WHERE i.id=supplier_invoice_lines.supplier_invoice_id AND i.company_id=supplier_invoice_lines.company_id
    AND i.status='draft' AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));
CREATE POLICY supplier_invoice_lines_draft_delete ON public.supplier_invoice_lines
FOR DELETE TO authenticated USING(EXISTS(
  SELECT 1 FROM public.supplier_invoices i JOIN public.company_memberships m ON m.company_id=i.company_id
  WHERE i.id=supplier_invoice_lines.supplier_invoice_id AND i.company_id=supplier_invoice_lines.company_id
    AND i.status='draft' AND m.user_id=(SELECT auth.uid()) AND m.active
    AND m.role IN('founder_a','founder_b','finance','operations')
));

CREATE POLICY supplier_invoice_match_runs_member_read ON public.supplier_invoice_match_runs
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoice_match_runs.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY supplier_invoice_match_runs_finance_insert ON public.supplier_invoice_match_runs
FOR INSERT TO authenticated WITH CHECK(matched_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoice_match_runs.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')
));
CREATE POLICY supplier_invoice_match_lines_member_read ON public.supplier_invoice_match_lines
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=supplier_invoice_match_lines.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY supplier_invoice_match_lines_finance_insert ON public.supplier_invoice_match_lines
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.supplier_invoice_match_runs r JOIN public.company_memberships m ON m.company_id=r.company_id
  WHERE r.id=supplier_invoice_match_lines.match_run_id AND r.company_id=supplier_invoice_match_lines.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')
));

CREATE POLICY ap_proposals_member_read ON public.accounts_payable_proposals
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounts_payable_proposals.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY ap_proposals_finance_insert ON public.accounts_payable_proposals
FOR INSERT TO authenticated WITH CHECK(created_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounts_payable_proposals.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')
));

CREATE POLICY inventory_valuation_proposals_member_read ON public.inventory_valuation_proposals
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=inventory_valuation_proposals.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY inventory_valuation_proposals_finance_insert ON public.inventory_valuation_proposals
FOR INSERT TO authenticated WITH CHECK(created_by=(SELECT auth.uid()) AND EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=inventory_valuation_proposals.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')
));
CREATE POLICY inventory_valuation_proposal_lines_member_read ON public.inventory_valuation_proposal_lines
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.company_memberships m WHERE m.company_id=inventory_valuation_proposal_lines.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY inventory_valuation_proposal_lines_finance_insert ON public.inventory_valuation_proposal_lines
FOR INSERT TO authenticated WITH CHECK(EXISTS(
  SELECT 1 FROM public.inventory_valuation_proposals p JOIN public.company_memberships m ON m.company_id=p.company_id
  WHERE p.id=inventory_valuation_proposal_lines.proposal_id AND p.company_id=inventory_valuation_proposal_lines.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')
));

CREATE OR REPLACE FUNCTION public.match_supplier_invoice(p_supplier_invoice_id uuid,p_idempotency_key text)
RETURNS uuid
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_invoice public.supplier_invoices%ROWTYPE;
  v_po public.purchase_orders%ROWTYPE;
  v_role text;
  v_existing public.supplier_invoice_match_runs%ROWTYPE;
  v_run_id uuid;
  v_run_number integer;
  v_po_line public.purchase_order_lines%ROWTYPE;
  v_po_line_id uuid;
  v_po_price bigint;
  v_accepted bigint;
  v_line_count integer;
  v_line record;
  v_line_codes text[];
  v_global_codes text[] := '{}';
  v_line_results jsonb := '[]'::jsonb;
  v_run_status text;
  v_line_subtotal bigint;
  v_valuation_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_supplier_invoice_id IS NULL
    OR p_idempotency_key IS NULL OR length(trim(p_idempotency_key))<8 OR length(trim(p_idempotency_key))>128
    THEN RAISE EXCEPTION 'Valid authenticated invoice and idempotency key are required'; END IF;

  SELECT * INTO v_invoice FROM public.supplier_invoices
  WHERE id=p_supplier_invoice_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Supplier invoice was not found in this company'; END IF;

  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=v_invoice.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance') THEN RAISE EXCEPTION 'Only Founder A or Finance may perform three-way matching'; END IF;

  SELECT * INTO v_existing FROM public.supplier_invoice_match_runs
  WHERE company_id=v_invoice.company_id AND idempotency_key=trim(p_idempotency_key);
  IF FOUND THEN
    IF v_existing.supplier_invoice_id<>v_invoice.id THEN RAISE EXCEPTION 'Idempotency key was already used for another invoice'; END IF;
    RETURN v_existing.id;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_invoice.company_id::text||':supplier-invoice:'||v_invoice.id::text,0));
  SELECT * INTO v_existing FROM public.supplier_invoice_match_runs
  WHERE company_id=v_invoice.company_id AND idempotency_key=trim(p_idempotency_key);
  IF FOUND THEN
    IF v_existing.supplier_invoice_id<>v_invoice.id THEN RAISE EXCEPTION 'Idempotency key was already used for another invoice'; END IF;
    RETURN v_existing.id;
  END IF;

  IF v_invoice.status<>'submitted' THEN RAISE EXCEPTION 'Only submitted supplier invoices may be matched'; END IF;
  SELECT * INTO v_po FROM public.purchase_orders
  WHERE id=v_invoice.purchase_order_id AND company_id=v_invoice.company_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Linked purchase order is not available in this company'; END IF;

  IF v_po.supplier_id<>v_invoice.supplier_id THEN v_global_codes:=array_append(v_global_codes,'SUPPLIER_MISMATCH'); END IF;
  IF v_po.status NOT IN('part_received','received') THEN v_global_codes:=array_append(v_global_codes,'PURCHASE_ORDER_NOT_RECEIVED'); END IF;

  -- Serialize invoice matching per purchase order. This prevents two different
  -- invoices from concurrently consuming the same accepted receipt quantity.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    v_invoice.company_id::text||':purchase-order-invoice-match:'||v_po.id::text,0
  ));

  SELECT count(*),coalesce(sum(l.line_subtotal_minor),0)
  INTO v_line_count,v_line_subtotal
  FROM public.supplier_invoice_lines l
  WHERE l.supplier_invoice_id=v_invoice.id AND l.company_id=v_invoice.company_id;
  IF v_line_count=0 THEN v_global_codes:=array_append(v_global_codes,'INVOICE_HAS_NO_LINES'); END IF;
  IF v_line_subtotal<>v_invoice.subtotal_minor THEN v_global_codes:=array_append(v_global_codes,'INVOICE_SUBTOTAL_MISMATCH'); END IF;

  FOR v_line IN
    SELECT l.* FROM public.supplier_invoice_lines l
    WHERE l.supplier_invoice_id=v_invoice.id AND l.company_id=v_invoice.company_id
    ORDER BY l.line_number
  LOOP
    v_line_codes:=ARRAY[]::text[];
    v_po_line_id:=NULL;
    v_po_price:=NULL;
    v_accepted:=0;

    SELECT count(*) INTO v_line_count FROM public.purchase_order_lines pol
    WHERE pol.company_id=v_invoice.company_id AND pol.purchase_order_id=v_po.id AND pol.product_id=v_line.product_id;

    IF v_line_count=0 THEN
      v_line_codes:=array_append(v_line_codes,'PRODUCT_NOT_ON_PURCHASE_ORDER');
    ELSIF v_line_count>1 THEN
      v_line_codes:=array_append(v_line_codes,'AMBIGUOUS_PURCHASE_ORDER_PRODUCT');
    ELSE
      SELECT * INTO v_po_line FROM public.purchase_order_lines pol
      WHERE pol.company_id=v_invoice.company_id AND pol.purchase_order_id=v_po.id AND pol.product_id=v_line.product_id;
      v_po_line_id:=v_po_line.id;
      v_po_price:=round(v_po_line.unit_price*100)::bigint;
      SELECT greatest(
        coalesce(round(sum(grl.accepted_quantity)*1000),0)::bigint
        - coalesce((
          SELECT sum(previous_line.invoiced_quantity_milli)::bigint
          FROM public.supplier_invoice_match_lines previous_line
          JOIN public.supplier_invoice_match_runs previous_run
            ON previous_run.id=previous_line.match_run_id
            AND previous_run.company_id=previous_line.company_id
          WHERE previous_line.company_id=v_invoice.company_id
            AND previous_line.purchase_order_line_id=v_po_line.id
            AND previous_run.status='matched'
            AND previous_run.supplier_invoice_id<>v_invoice.id
        ),0),
        0
      ) INTO v_accepted
      FROM public.goods_receipt_lines grl
      JOIN public.goods_receipts gr ON gr.id=grl.goods_receipt_id AND gr.company_id=grl.company_id
      WHERE gr.company_id=v_invoice.company_id AND gr.purchase_order_id=v_po.id
        AND gr.status='posted' AND grl.purchase_order_line_id=v_po_line.id;
      IF v_accepted=0 THEN v_line_codes:=array_append(v_line_codes,'NO_ACCEPTED_RECEIPT'); END IF;
      IF v_line.invoiced_quantity_milli>v_accepted THEN
        v_line_codes:=array_append(v_line_codes,'INVOICE_QUANTITY_EXCEEDS_ACCEPTED_RECEIPT');
      END IF;
      IF v_line.unit_price_minor<>v_po_price THEN v_line_codes:=array_append(v_line_codes,'UNIT_PRICE_MISMATCH'); END IF;
    END IF;

    v_global_codes:=v_global_codes||v_line_codes;
    v_line_results:=v_line_results||jsonb_build_array(jsonb_build_object(
      'supplier_invoice_line_id',v_line.id,
      'purchase_order_line_id',v_po_line_id,
      'invoiced_quantity_milli',v_line.invoiced_quantity_milli,
      'accepted_quantity_milli',v_accepted,
      'invoice_unit_price_minor',v_line.unit_price_minor,
      'po_unit_price_minor',v_po_price,
      'line_status',CASE WHEN cardinality(v_line_codes)=0 THEN 'matched' ELSE 'exception' END,
      'exception_codes',to_jsonb(v_line_codes)
    ));
  END LOOP;

  v_run_status:=CASE WHEN cardinality(v_global_codes)=0 THEN 'matched' ELSE 'exception' END;
  SELECT coalesce(max(r.run_number),0)+1 INTO v_run_number
  FROM public.supplier_invoice_match_runs r WHERE r.supplier_invoice_id=v_invoice.id;

  INSERT INTO public.supplier_invoice_match_runs(
    company_id,supplier_invoice_id,purchase_order_id,run_number,idempotency_key,status,
    exception_codes,result_snapshot,matched_by
  ) VALUES (
    v_invoice.company_id,v_invoice.id,v_po.id,v_run_number,trim(p_idempotency_key),v_run_status,
    v_global_codes,jsonb_build_object('invoice_id',v_invoice.id,'purchase_order_id',v_po.id,
      'line_count',jsonb_array_length(v_line_results),'status',v_run_status),auth.uid()
  ) RETURNING id INTO v_run_id;

  INSERT INTO public.supplier_invoice_match_lines(
    company_id,match_run_id,supplier_invoice_line_id,purchase_order_line_id,
    invoiced_quantity_milli,accepted_quantity_milli,invoice_unit_price_minor,po_unit_price_minor,
    line_status,exception_codes
  )
  SELECT v_invoice.company_id,v_run_id,(x->>'supplier_invoice_line_id')::uuid,
    NULLIF(x->>'purchase_order_line_id','')::uuid,
    (x->>'invoiced_quantity_milli')::bigint,(x->>'accepted_quantity_milli')::bigint,
    (x->>'invoice_unit_price_minor')::bigint,NULLIF(x->>'po_unit_price_minor','')::bigint,
    x->>'line_status',ARRAY(SELECT jsonb_array_elements_text(x->'exception_codes'))
  FROM jsonb_array_elements(v_line_results) x;

  UPDATE public.supplier_invoices
  SET status=v_run_status,matched_by=auth.uid(),matched_at=now()
  WHERE id=v_invoice.id AND company_id=v_invoice.company_id;

  IF v_run_status='matched' THEN
    INSERT INTO public.accounts_payable_proposals(
      company_id,supplier_invoice_id,supplier_id,match_run_id,invoice_number,invoice_date,due_date,
      currency,amount_minor,status,created_by
    ) VALUES (
      v_invoice.company_id,v_invoice.id,v_invoice.supplier_id,v_run_id,v_invoice.invoice_number,
      v_invoice.invoice_date,v_invoice.due_date,v_invoice.currency,v_invoice.total_minor,
      'pending_approval',auth.uid()
    );

    INSERT INTO public.inventory_valuation_proposals(
      company_id,supplier_invoice_id,match_run_id,freight_minor,allocation_method,status,created_by
    ) VALUES (
      v_invoice.company_id,v_invoice.id,v_run_id,v_invoice.freight_minor,
      'pro_rata_by_base_value','pending_review',auth.uid()
    ) RETURNING id INTO v_valuation_id;

    WITH matched_base AS (
      SELECT ml.purchase_order_line_id,
        sum(ml.invoiced_quantity_milli)::bigint AS quantity_milli,
        sum(round(ml.invoiced_quantity_milli::numeric*ml.invoice_unit_price_minor::numeric/1000)::bigint) AS base_minor
      FROM public.supplier_invoice_match_lines ml
      WHERE ml.match_run_id=v_run_id AND ml.line_status='matched'
      GROUP BY ml.purchase_order_line_id
    ), totals AS (
      SELECT sum(base_minor)::numeric AS total_base FROM matched_base
    ), raw_shares AS (
      SELECT b.*,CASE WHEN t.total_base>0
        THEN v_invoice.freight_minor::numeric*b.base_minor/t.total_base ELSE 0 END AS raw_share
      FROM matched_base b CROSS JOIN totals t
    ), floors AS (
      SELECT r.*,floor(r.raw_share)::bigint AS floor_minor,
        r.raw_share-floor(r.raw_share) AS fraction
      FROM raw_shares r
    ), ranked AS (
      SELECT f.*,row_number() OVER(ORDER BY f.fraction DESC,f.purchase_order_line_id) AS allocation_rank,
        v_invoice.freight_minor-sum(f.floor_minor) OVER() AS remaining_minor
      FROM floors f
    )
    INSERT INTO public.inventory_valuation_proposal_lines(
      company_id,proposal_id,purchase_order_line_id,invoiced_quantity_milli,
      base_value_minor,freight_allocated_minor,total_value_minor
    )
    SELECT v_invoice.company_id,v_valuation_id,purchase_order_line_id,quantity_milli,base_minor,
      floor_minor+CASE WHEN allocation_rank<=remaining_minor THEN 1 ELSE 0 END,
      base_minor+floor_minor+CASE WHEN allocation_rank<=remaining_minor THEN 1 ELSE 0 END
    FROM ranked;
  END IF;

  RETURN v_run_id;
END;
$$;

REVOKE ALL ON FUNCTION public.match_supplier_invoice(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.match_supplier_invoice(uuid,text) TO authenticated;

CREATE TRIGGER supplier_invoices_audit_event
AFTER INSERT OR UPDATE ON public.supplier_invoices
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER supplier_invoice_lines_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.supplier_invoice_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER supplier_invoice_match_runs_audit_event
AFTER INSERT ON public.supplier_invoice_match_runs
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER supplier_invoice_match_lines_audit_event
AFTER INSERT ON public.supplier_invoice_match_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER ap_proposals_audit_event
AFTER INSERT ON public.accounts_payable_proposals
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER inventory_valuation_proposals_audit_event
AFTER INSERT ON public.inventory_valuation_proposals
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
CREATE TRIGGER inventory_valuation_proposal_lines_audit_event
AFTER INSERT ON public.inventory_valuation_proposal_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
