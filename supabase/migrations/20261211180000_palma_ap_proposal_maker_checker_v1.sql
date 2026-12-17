-- Maker-checker approval for matched accounts-payable proposals.
-- Approval is evidence only: it does not post a GL journal or execute a payment.
CREATE TABLE public.accounts_payable_proposal_decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  proposal_id uuid NOT NULL,
  decision text NOT NULL CHECK (decision IN ('approved','rejected')),
  reason text NOT NULL CHECK (length(trim(reason)) BETWEEN 5 AND 1000),
  decided_by uuid NOT NULL REFERENCES auth.users(id),
  decided_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ap_proposal_decision_once UNIQUE (proposal_id),
  CONSTRAINT ap_proposal_decision_proposal_fk
    FOREIGN KEY (proposal_id,company_id)
    REFERENCES public.accounts_payable_proposals(id,company_id),
  CONSTRAINT ap_proposal_decision_company_fk
    FOREIGN KEY (company_id) REFERENCES public.companies(id),
  CONSTRAINT ap_proposal_decision_id_company_unique UNIQUE (id,company_id)
);

CREATE INDEX ap_proposal_decisions_company_date_idx
  ON public.accounts_payable_proposal_decisions(company_id,decided_at DESC);

ALTER TABLE public.accounts_payable_proposal_decisions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "company members read AP proposal decisions"
ON public.accounts_payable_proposal_decisions
FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=accounts_payable_proposal_decisions.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

REVOKE ALL ON public.accounts_payable_proposal_decisions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.accounts_payable_proposal_decisions TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_ap_proposal_decision_immutable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
BEGIN
  RAISE EXCEPTION 'Accounts-payable decisions are immutable; create a superseding controlled workflow instead';
END;
$$;

CREATE TRIGGER ap_proposal_decisions_immutable
BEFORE UPDATE OR DELETE ON public.accounts_payable_proposal_decisions
FOR EACH ROW EXECUTE FUNCTION public.guard_ap_proposal_decision_immutable();

CREATE TRIGGER ap_proposal_decisions_audit_event
AFTER INSERT ON public.accounts_payable_proposal_decisions
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE OR REPLACE FUNCTION public.decide_accounts_payable_proposal(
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
  v_proposal public.accounts_payable_proposals%ROWTYPE;
  v_role text;
  v_match_status text;
  v_decision_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Accounts-payable approval requires an authenticated user';
  END IF;
  IF p_proposal_id IS NULL
    OR p_decision NOT IN ('approved','rejected')
    OR length(trim(coalesce(p_reason,''))) NOT BETWEEN 5 AND 1000
  THEN
    RAISE EXCEPTION 'A proposal, valid decision and reason of 5 to 1000 characters are required';
  END IF;

  SELECT p.* INTO v_proposal
  FROM public.accounts_payable_proposals p
  WHERE p.id=p_proposal_id
    AND EXISTS (
      SELECT 1 FROM public.company_memberships m
      WHERE m.company_id=p.company_id
        AND m.user_id=auth.uid() AND m.active
    )
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Accounts-payable proposal was not found';
  END IF;

  SELECT m.role INTO v_role
  FROM public.company_memberships m
  WHERE m.company_id=v_proposal.company_id
    AND m.user_id=auth.uid() AND m.active
  LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN ('founder_a','finance') THEN
    RAISE EXCEPTION 'Only Founder A or Finance may decide an accounts-payable proposal';
  END IF;
  IF v_proposal.created_by=auth.uid() THEN
    RAISE EXCEPTION 'The person who prepared the payable proposal cannot approve or reject it';
  END IF;
  IF v_proposal.status<>'pending_approval' THEN
    RAISE EXCEPTION 'Only pending accounts-payable proposals may be decided';
  END IF;

  SELECT r.status INTO v_match_status
  FROM public.supplier_invoice_match_runs r
  WHERE r.id=v_proposal.match_run_id
    AND r.company_id=v_proposal.company_id
    AND r.supplier_invoice_id=v_proposal.supplier_invoice_id;
  IF v_match_status IS DISTINCT FROM 'matched' THEN
    RAISE EXCEPTION 'A payable proposal requires a successful three-way match';
  END IF;

  INSERT INTO public.accounts_payable_proposal_decisions(
    company_id,proposal_id,decision,reason,decided_by
  ) VALUES (
    v_proposal.company_id,v_proposal.id,p_decision,trim(p_reason),auth.uid()
  ) RETURNING id INTO v_decision_id;

  RETURN v_decision_id;
END;
$$;

REVOKE ALL ON FUNCTION public.decide_accounts_payable_proposal(uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_accounts_payable_proposal(uuid,text,text) TO authenticated;
