-- Independent review for landed-cost / inventory freight allocations.
-- This records approval evidence only; it does not change stock quantity,
-- inventory cost layers or the general ledger.
CREATE TABLE public.inventory_valuation_proposal_decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  proposal_id uuid NOT NULL,
  decision text NOT NULL CHECK(decision IN('approved','rejected')),
  reason text NOT NULL CHECK(length(trim(reason)) BETWEEN 5 AND 1000),
  decided_by uuid NOT NULL REFERENCES auth.users(id),
  decided_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT inventory_valuation_decision_once UNIQUE(proposal_id),
  CONSTRAINT inventory_valuation_decision_proposal_fk
    FOREIGN KEY(proposal_id,company_id)
    REFERENCES public.inventory_valuation_proposals(id,company_id),
  CONSTRAINT inventory_valuation_decision_company_fk
    FOREIGN KEY(company_id) REFERENCES public.companies(id),
  CONSTRAINT inventory_valuation_decision_id_company_unique UNIQUE(id,company_id)
);
CREATE INDEX inventory_valuation_decisions_company_date_idx
  ON public.inventory_valuation_proposal_decisions(company_id,decided_at DESC);

ALTER TABLE public.inventory_valuation_proposal_decisions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.inventory_valuation_proposal_decisions FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.inventory_valuation_proposal_decisions TO authenticated;
CREATE POLICY "company members read inventory valuation decisions"
ON public.inventory_valuation_proposal_decisions
FOR SELECT TO authenticated
USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=inventory_valuation_proposal_decisions.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

CREATE OR REPLACE FUNCTION public.reject_inventory_valuation_decision_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN
  RAISE EXCEPTION 'Inventory valuation decisions are immutable';
END;
$$;
CREATE TRIGGER inventory_valuation_decisions_immutable
BEFORE UPDATE OR DELETE ON public.inventory_valuation_proposal_decisions
FOR EACH ROW EXECUTE FUNCTION public.reject_inventory_valuation_decision_mutation();
CREATE TRIGGER inventory_valuation_decisions_audit_event
AFTER INSERT ON public.inventory_valuation_proposal_decisions
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE OR REPLACE FUNCTION public.decide_inventory_valuation_proposal(
  p_proposal_id uuid,
  p_decision text,
  p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_proposal public.inventory_valuation_proposals%ROWTYPE;
  v_role text;
  v_match_status text;
  v_decision_id uuid;
  v_line_count integer;
  v_allocated bigint;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Inventory valuation review requires an authenticated user'; END IF;
  IF p_proposal_id IS NULL OR p_decision NOT IN('approved','rejected')
    OR length(trim(coalesce(p_reason,''))) NOT BETWEEN 5 AND 1000
    THEN RAISE EXCEPTION 'A proposal, valid decision and reason of 5 to 1000 characters are required'; END IF;

  SELECT * INTO v_proposal FROM public.inventory_valuation_proposals
  WHERE id=p_proposal_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Inventory valuation proposal was not found'; END IF;

  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=v_proposal.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance')
    THEN RAISE EXCEPTION 'Only Founder A or Finance may decide inventory valuation proposals'; END IF;
  IF v_proposal.created_by=auth.uid()
    THEN RAISE EXCEPTION 'The person who prepared the valuation proposal cannot decide it'; END IF;
  IF v_proposal.status<>'pending_review'
    THEN RAISE EXCEPTION 'Only pending inventory valuation proposals may be decided'; END IF;

  SELECT r.status INTO v_match_status FROM public.supplier_invoice_match_runs r
  WHERE r.id=v_proposal.match_run_id AND r.company_id=v_proposal.company_id
    AND r.supplier_invoice_id=v_proposal.supplier_invoice_id;
  IF v_match_status IS DISTINCT FROM 'matched'
    THEN RAISE EXCEPTION 'Inventory valuation requires a successful three-way match'; END IF;

  SELECT count(*),coalesce(sum(l.freight_allocated_minor),0)
  INTO v_line_count,v_allocated
  FROM public.inventory_valuation_proposal_lines l
  WHERE l.proposal_id=v_proposal.id AND l.company_id=v_proposal.company_id;
  IF v_line_count=0 OR v_allocated<>v_proposal.freight_minor
    THEN RAISE EXCEPTION 'Freight allocation lines must reconcile exactly to the proposal total'; END IF;

  INSERT INTO public.inventory_valuation_proposal_decisions(
    company_id,proposal_id,decision,reason,decided_by
  ) VALUES(v_proposal.company_id,v_proposal.id,p_decision,trim(p_reason),auth.uid())
  RETURNING id INTO v_decision_id;
  RETURN v_decision_id;
END;
$$;
REVOKE ALL ON FUNCTION public.decide_inventory_valuation_proposal(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.decide_inventory_valuation_proposal(uuid,text,text) TO authenticated;
