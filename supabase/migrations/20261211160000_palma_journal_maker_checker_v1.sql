-- Controlled journal creation and independent maker-checker posting.
-- Manual journals are created atomically; direct client writes are removed.
CREATE TABLE public.journal_posting_approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  journal_entry_id uuid NOT NULL,
  maker_user_id uuid NOT NULL REFERENCES auth.users(id),
  approver_user_id uuid NOT NULL REFERENCES auth.users(id),
  approval_note text NOT NULL,
  approved_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT journal_posting_approvals_journal_fk
    FOREIGN KEY(company_id,journal_entry_id)
    REFERENCES public.journal_entries(company_id,id) ON DELETE RESTRICT,
  CONSTRAINT journal_posting_approvals_one_per_journal UNIQUE(company_id,journal_entry_id),
  CONSTRAINT journal_posting_approvals_distinct_users CHECK(maker_user_id<>approver_user_id),
  CONSTRAINT journal_posting_approvals_note_length CHECK(length(trim(approval_note)) BETWEEN 5 AND 1000)
);
CREATE INDEX journal_posting_approvals_company_date_idx
  ON public.journal_posting_approvals(company_id,approved_at DESC);

ALTER TABLE public.journal_posting_approvals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.journal_posting_approvals FROM anon,authenticated;
GRANT SELECT ON public.journal_posting_approvals TO authenticated;
CREATE POLICY journal_posting_approvals_member_read
ON public.journal_posting_approvals FOR SELECT TO authenticated
USING(EXISTS(
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=journal_posting_approvals.company_id
    AND m.user_id=(SELECT auth.uid()) AND m.active
));

CREATE OR REPLACE FUNCTION public.reject_journal_approval_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN
  RAISE EXCEPTION 'Journal posting approvals are immutable';
END; $$;
CREATE TRIGGER journal_posting_approvals_immutable
BEFORE UPDATE OR DELETE ON public.journal_posting_approvals
FOR EACH ROW EXECUTE FUNCTION public.reject_journal_approval_mutation();
CREATE TRIGGER journal_posting_approvals_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.journal_posting_approvals
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

-- Prevent client-side writes from bypassing the two controlled RPCs below.
REVOKE INSERT,UPDATE,DELETE ON public.journal_entries,public.journal_lines FROM anon,authenticated;
GRANT SELECT ON public.journal_entries,public.journal_lines TO authenticated;

CREATE OR REPLACE FUNCTION public.create_journal_entry_with_lines(
  p_company_id uuid,
  p_entry_number text,
  p_entry_date date,
  p_description text,
  p_lines jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_uid uuid:=auth.uid();
  v_role text;
  v_item jsonb;
  v_account uuid;
  v_debit numeric(18,2);
  v_credit numeric(18,2);
  v_debits numeric(18,2):=0;
  v_credits numeric(18,2):=0;
  v_line_count integer:=0;
  v_entry_id uuid;
  v_line_number integer:=0;
  v_memo text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Journal creation requires an authenticated user'; END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=p_company_id AND m.user_id=v_uid AND m.active
  LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance') THEN RAISE EXCEPTION 'Only Founder A or Finance may create manual journals'; END IF;
  IF p_entry_date IS NULL OR length(trim(coalesce(p_entry_number,''))) NOT BETWEEN 1 AND 80
    OR length(trim(coalesce(p_description,''))) NOT BETWEEN 5 AND 500
    THEN RAISE EXCEPTION 'Journal number, date or description is invalid'; END IF;
  IF jsonb_typeof(p_lines) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Journal lines must be a JSON array'; END IF;
  IF jsonb_array_length(p_lines)<2 OR jsonb_array_length(p_lines)>100
    THEN RAISE EXCEPTION 'A journal requires between 2 and 100 lines'; END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.accounting_periods p
    WHERE p.company_id=p_company_id AND p.status='open'
      AND p_entry_date BETWEEN p.starts_on AND p.ends_on
  ) THEN RAISE EXCEPTION 'Journal date must fall within an open accounting period'; END IF;

  INSERT INTO public.journal_entries(company_id,entry_number,entry_date,description,source_module,status,created_by)
  VALUES(p_company_id,upper(trim(p_entry_number)),p_entry_date,trim(p_description),'manual','draft',v_uid)
  RETURNING id INTO v_entry_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    BEGIN
      v_account:=(v_item->>'account_id')::uuid;
      v_debit:=coalesce((v_item->>'debit')::numeric,0);
      v_credit:=coalesce((v_item->>'credit')::numeric,0);
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'Journal line % has invalid account or amount',v_line_number;
    END;
    v_memo:=nullif(trim(coalesce(v_item->>'memo','')),'');
    IF v_debit<0 OR v_credit<0 OR v_debit>1000000000000000 OR v_credit>1000000000000000
      OR v_debit<>round(v_debit,2) OR v_credit<>round(v_credit,2)
      OR ((v_debit>0)::integer+(v_credit>0)::integer)<>1
      THEN RAISE EXCEPTION 'Journal line % must contain exactly one positive ETB amount with at most two decimals',v_line_number; END IF;
    IF NOT EXISTS(
      SELECT 1 FROM public.chart_of_accounts a
      WHERE a.id=v_account AND a.company_id=p_company_id AND a.active AND NOT a.is_control_account
    ) THEN RAISE EXCEPTION 'Journal line % must use an active same-company non-control account',v_line_number; END IF;
    INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit,credit,memo)
    VALUES(p_company_id,v_entry_id,v_line_number,v_account,v_debit,v_credit,v_memo);
    v_debits:=v_debits+v_debit;
    v_credits:=v_credits+v_credit;
    v_line_count:=v_line_count+1;
  END LOOP;
  IF v_line_count<2 OR v_debits<=0 OR v_debits<>v_credits
    THEN RAISE EXCEPTION 'Journal must balance before it can be submitted (debits %, credits %)',v_debits,v_credits; END IF;
  RETURN v_entry_id;
END; $$;

CREATE OR REPLACE FUNCTION public.approve_and_post_journal(
  p_company_id uuid,
  p_journal_entry_id uuid,
  p_approval_note text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_uid uuid:=auth.uid();
  v_role text;
  v_entry public.journal_entries%ROWTYPE;
  v_debits numeric(18,2);
  v_credits numeric(18,2);
  v_count integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Journal approval requires an authenticated user'; END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=p_company_id AND m.user_id=v_uid AND m.active
  LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance') THEN RAISE EXCEPTION 'Only Founder A or Finance may approve journals'; END IF;
  SELECT * INTO v_entry FROM public.journal_entries e
  WHERE e.company_id=p_company_id AND e.id=p_journal_entry_id FOR UPDATE;
  IF NOT FOUND OR v_entry.status<>'draft' THEN RAISE EXCEPTION 'Journal does not exist or is not a draft'; END IF;
  IF v_entry.created_by=v_uid THEN RAISE EXCEPTION 'Journal maker cannot approve their own journal'; END IF;
  IF length(trim(coalesce(p_approval_note,''))) NOT BETWEEN 5 AND 1000
    THEN RAISE EXCEPTION 'Approval note must contain 5 to 1,000 characters'; END IF;
  SELECT count(*),coalesce(sum(l.debit),0),coalesce(sum(l.credit),0)
  INTO v_count,v_debits,v_credits
  FROM public.journal_lines l
  WHERE l.company_id=p_company_id AND l.journal_entry_id=p_journal_entry_id;
  IF v_count<2 OR v_debits<=0 OR v_debits<>v_credits
    THEN RAISE EXCEPTION 'Journal is not balanced and cannot be approved'; END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.accounting_periods p
    WHERE p.company_id=p_company_id AND p.status='open'
      AND v_entry.entry_date BETWEEN p.starts_on AND p.ends_on
  ) THEN RAISE EXCEPTION 'Journal date is not in an open accounting period'; END IF;
  INSERT INTO public.journal_posting_approvals(company_id,journal_entry_id,maker_user_id,approver_user_id,approval_note)
  VALUES(p_company_id,p_journal_entry_id,v_entry.created_by,v_uid,trim(p_approval_note));
  UPDATE public.journal_entries SET status='posted',posted_by=v_uid,posted_at=now()
  WHERE company_id=p_company_id AND id=p_journal_entry_id;
  RETURN p_journal_entry_id;
END; $$;

REVOKE ALL ON FUNCTION public.create_journal_entry_with_lines(uuid,text,date,text,jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.approve_and_post_journal(uuid,uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_journal_entry_with_lines(uuid,text,date,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_and_post_journal(uuid,uuid,text) TO authenticated;
