-- Maker-checker controls for the general ledger.
-- Draft -> approved -> posted. The preparer cannot approve or post their own journal.
ALTER TABLE public.journal_entries
  ADD COLUMN approved_by uuid REFERENCES auth.users(id),
  ADD COLUMN approved_at timestamptz;

ALTER TABLE public.journal_entries
  DROP CONSTRAINT IF EXISTS journal_entries_status_check;
ALTER TABLE public.journal_entries
  ADD CONSTRAINT journal_entries_status_check
  CHECK(status IN('draft','approved','posted'));

-- The original finance-core check allowed only draft/posted. Preserve historical
-- posted rows without fabricated approver metadata; new transitions are enforced
-- by guard_journal_entry().
ALTER TABLE public.journal_entries
  DROP CONSTRAINT IF EXISTS journal_entries_check;
ALTER TABLE public.journal_entries
  ADD CONSTRAINT journal_entries_workflow_identity_check
  CHECK(
    (status='draft' AND approved_by IS NULL AND approved_at IS NULL AND posted_by IS NULL AND posted_at IS NULL)
    OR
    (status='approved' AND approved_by IS NOT NULL AND approved_at IS NOT NULL AND posted_by IS NULL AND posted_at IS NULL)
    OR
    (status='posted' AND posted_by IS NOT NULL AND posted_at IS NOT NULL
      AND ((approved_by IS NULL AND approved_at IS NULL) OR (approved_by IS NOT NULL AND approved_at IS NOT NULL)))
  );

REVOKE DELETE ON public.journal_entries FROM authenticated;

CREATE OR REPLACE FUNCTION public.guard_journal_entry()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_role text;
  v_period_id uuid;
  v_count integer;
  v_debits numeric(18,2);
  v_credits numeric(18,2);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Journal actions require an authenticated user'; END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance')
    THEN RAISE EXCEPTION 'Only Founder A or Finance may prepare, approve or post journals'; END IF;

  IF TG_OP='INSERT' THEN
    IF NEW.status<>'draft' THEN RAISE EXCEPTION 'Journal entries must begin as drafts'; END IF;
    IF NEW.source_module<>'manual' THEN RAISE EXCEPTION 'Client-created journals must use the manual source; system journals require a trusted integration'; END IF;
    NEW.created_by:=auth.uid();
    NEW.approved_by:=NULL;
    NEW.approved_at:=NULL;
    NEW.posted_by:=NULL;
    NEW.posted_at:=NULL;
    RETURN NEW;
  END IF;

  IF OLD.status='posted' THEN
    RAISE EXCEPTION 'Posted journals are immutable; create a linked reversing journal';
  END IF;
  IF NEW.id IS DISTINCT FROM OLD.id OR NEW.company_id IS DISTINCT FROM OLD.company_id
    OR NEW.entry_number IS DISTINCT FROM OLD.entry_number OR NEW.currency IS DISTINCT FROM OLD.currency
    OR NEW.source_module IS DISTINCT FROM OLD.source_module OR NEW.created_by IS DISTINCT FROM OLD.created_by
    THEN RAISE EXCEPTION 'Journal identity and preparer are immutable'; END IF;

  IF OLD.status='draft' AND NEW.status='draft' THEN
    IF NEW.approved_by IS NOT NULL OR NEW.approved_at IS NOT NULL
      OR NEW.posted_by IS NOT NULL OR NEW.posted_at IS NOT NULL
      THEN RAISE EXCEPTION 'Draft journals cannot carry approval or posting identities'; END IF;
    RETURN NEW;
  END IF;

  SELECT count(*),coalesce(sum(debit),0),coalesce(sum(credit),0)
  INTO v_count,v_debits,v_credits
  FROM public.journal_lines
  WHERE company_id=NEW.company_id AND journal_entry_id=NEW.id;
  IF v_count<2 OR v_debits<=0 OR v_debits<>v_credits
    THEN RAISE EXCEPTION 'Journal must contain at least two balanced lines (debits %, credits %)',v_debits,v_credits; END IF;
  -- Lock the covering period so a concurrent close cannot pass while this
  -- journal is being approved or posted.
  SELECT p.id INTO v_period_id
  FROM public.accounting_periods p
  WHERE p.company_id=NEW.company_id AND NEW.entry_date BETWEEN p.starts_on AND p.ends_on AND p.status='open'
  FOR UPDATE;
  IF v_period_id IS NULL THEN RAISE EXCEPTION 'An open accounting period must cover the journal date'; END IF;

  IF OLD.status='draft' AND NEW.status='approved' THEN
    IF OLD.created_by IS NULL OR OLD.created_by=auth.uid()
      THEN RAISE EXCEPTION 'A journal preparer cannot approve their own entry'; END IF;
    IF NEW.approved_by IS NOT NULL AND NEW.approved_by<>auth.uid()
      THEN RAISE EXCEPTION 'Approver identity must match the authenticated reviewer'; END IF;
    NEW.approved_by:=auth.uid();
    NEW.approved_at:=now();
    NEW.posted_by:=NULL;
    NEW.posted_at:=NULL;
    RETURN NEW;
  END IF;

  IF OLD.status='approved' AND NEW.status='posted' THEN
    IF OLD.approved_by IS NULL OR OLD.approved_at IS NULL
      OR NEW.approved_by IS DISTINCT FROM OLD.approved_by
      OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
      THEN RAISE EXCEPTION 'Journal approval identity and timestamp are immutable'; END IF;
    IF OLD.created_by IS NULL OR OLD.created_by=auth.uid()
      THEN RAISE EXCEPTION 'A journal preparer cannot post their own entry'; END IF;
    IF (NEW.entry_date,NEW.description,NEW.source_module,NEW.source_reference)
      IS DISTINCT FROM (OLD.entry_date,OLD.description,OLD.source_module,OLD.source_reference)
      THEN RAISE EXCEPTION 'An approved journal cannot be edited before posting'; END IF;
    IF NEW.posted_by IS NOT NULL AND NEW.posted_by<>auth.uid()
      THEN RAISE EXCEPTION 'Poster identity must match the authenticated user'; END IF;
    NEW.posted_by:=auth.uid();
    NEW.posted_at:=now();
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Invalid journal transition: only draft -> approved -> posted is permitted';
END;
$$;

-- Manual journals cannot bypass subledgers by posting directly to control accounts.
CREATE OR REPLACE FUNCTION public.guard_journal_line_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_status text;
  v_source text;
  v_company uuid;
  v_entry uuid;
  v_account uuid;
  v_control boolean;
  v_active boolean;
BEGIN
  IF TG_OP='DELETE' THEN
    v_company:=OLD.company_id;v_entry:=OLD.journal_entry_id;v_account:=OLD.account_id;
  ELSIF TG_OP='UPDATE' THEN
    IF NEW.company_id IS DISTINCT FROM OLD.company_id
      OR NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id
      OR NEW.line_number IS DISTINCT FROM OLD.line_number
      THEN RAISE EXCEPTION 'Journal line identity cannot be moved between entries or companies'; END IF;
    v_company:=OLD.company_id;v_entry:=OLD.journal_entry_id;v_account:=NEW.account_id;
  ELSE
    v_company:=NEW.company_id;v_entry:=NEW.journal_entry_id;v_account:=NEW.account_id;
  END IF;
  SELECT status,source_module INTO v_status,v_source
  FROM public.journal_entries WHERE company_id=v_company AND id=v_entry FOR UPDATE;
  IF v_status IS DISTINCT FROM 'draft' THEN RAISE EXCEPTION 'Journal lines can only change while parent entry is draft'; END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  IF v_source='manual' THEN
    SELECT is_control_account,active INTO v_control,v_active FROM public.chart_of_accounts
    WHERE company_id=v_company AND id=v_account;
    IF v_control IS DISTINCT FROM false OR v_active IS DISTINCT FROM true
      THEN RAISE EXCEPTION 'Manual journals cannot post directly to control or inactive accounts; use the originating subledger workflow'; END IF;
  END IF;
  RETURN NEW;
END;
$$;

-- Accounting periods cannot overlap or be silently rewritten.
CREATE OR REPLACE FUNCTION public.guard_accounting_period_window()
RETURNS trigger
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE v_role text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accounting-period actions require an authenticated user'; END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=NEW.company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance')
    THEN RAISE EXCEPTION 'Only Founder A or Finance may manage accounting periods'; END IF;

  IF NEW.starts_on IS NULL OR NEW.ends_on IS NULL OR NEW.starts_on>NEW.ends_on
    OR length(trim(coalesce(NEW.period_name,'')))<3 OR length(trim(NEW.period_name))>80
    THEN RAISE EXCEPTION 'Accounting period name and date range are invalid'; END IF;

  IF TG_OP='INSERT' THEN
    IF NEW.status<>'open' OR NEW.closed_at IS NOT NULL OR NEW.closed_by IS NOT NULL
      THEN RAISE EXCEPTION 'Accounting periods must begin open'; END IF;
  ELSE
    IF OLD.status='closed' THEN RAISE EXCEPTION 'Closed accounting periods are immutable'; END IF;
    IF (NEW.company_id,NEW.period_name,NEW.starts_on,NEW.ends_on,NEW.created_at)
      IS DISTINCT FROM (OLD.company_id,OLD.period_name,OLD.starts_on,OLD.ends_on,OLD.created_at)
      THEN RAISE EXCEPTION 'Accounting-period identity and dates are immutable'; END IF;
    IF NEW.status='closed' THEN
      IF EXISTS(
        SELECT 1 FROM public.journal_entries e
        WHERE e.company_id=NEW.company_id AND e.entry_date BETWEEN NEW.starts_on AND NEW.ends_on
          AND e.status IN('draft','approved')
      ) THEN RAISE EXCEPTION 'Cannot close a period while draft or approved journals remain'; END IF;
      NEW.closed_at:=now();
      NEW.closed_by:=auth.uid();
    ELSIF NEW.status='open' THEN
      IF NEW.closed_at IS NOT NULL OR NEW.closed_by IS NOT NULL
        THEN RAISE EXCEPTION 'Open accounting periods cannot carry closure identity'; END IF;
    ELSE
      RAISE EXCEPTION 'Invalid accounting-period status transition';
    END IF;
  END IF;

  -- Serialize period-window changes per company; otherwise concurrent inserts
  -- could both pass the overlap check before either transaction commits.
  PERFORM 1 FROM public.companies c WHERE c.id=NEW.company_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Accounting period company does not exist'; END IF;

  IF EXISTS(
    SELECT 1 FROM public.accounting_periods p
    WHERE p.company_id=NEW.company_id
      AND p.id IS DISTINCT FROM NEW.id
      AND NEW.starts_on<=p.ends_on AND NEW.ends_on>=p.starts_on
  ) THEN RAISE EXCEPTION 'Accounting periods for one company cannot overlap'; END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS accounting_period_close_guard ON public.accounting_periods;
CREATE TRIGGER accounting_period_window_guard
BEFORE INSERT OR UPDATE ON public.accounting_periods
FOR EACH ROW EXECUTE FUNCTION public.guard_accounting_period_window();

-- Atomic draft creation: header and all balanced lines commit or roll back together.
CREATE OR REPLACE FUNCTION public.create_journal_draft(
  p_company_id uuid,
  p_entry_number text,
  p_entry_date date,
  p_description text,
  p_source_module text,
  p_source_reference text,
  p_lines jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_role text;
  v_period_id uuid;
  v_item jsonb;
  v_account_id uuid;
  v_debit numeric;
  v_credit numeric;
  v_memo text;
  v_debits numeric(18,2):=0;
  v_credits numeric(18,2):=0;
  v_entry_id uuid;
  v_line_number integer:=0;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Journal creation requires an authenticated user'; END IF;
  SELECT m.role INTO v_role FROM public.company_memberships m
  WHERE m.company_id=p_company_id AND m.user_id=auth.uid() AND m.active LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN('founder_a','finance')
    THEN RAISE EXCEPTION 'Only Founder A or Finance may prepare journals'; END IF;
  IF length(trim(coalesce(p_entry_number,''))) NOT BETWEEN 1 AND 80
    OR length(trim(coalesce(p_description,''))) NOT BETWEEN 3 AND 500
    OR lower(trim(coalesce(p_source_module,'')))<>'manual'
    OR (p_source_reference IS NOT NULL AND length(trim(p_source_reference))>200)
    OR p_entry_date IS NULL
    THEN RAISE EXCEPTION 'Journal header fields are invalid'; END IF;
  -- Hold the period row until the journal draft commits. A concurrent period
  -- close then waits and rechecks for the newly-created draft.
  SELECT p.id INTO v_period_id
  FROM public.accounting_periods p
  WHERE p.company_id=p_company_id AND p.starts_on<=p_entry_date AND p.ends_on>=p_entry_date AND p.status='open'
  FOR UPDATE;
  IF v_period_id IS NULL THEN RAISE EXCEPTION 'An open accounting period must cover the journal date'; END IF;
  IF jsonb_typeof(p_lines) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lines)<2 OR jsonb_array_length(p_lines)>200
    THEN RAISE EXCEPTION 'A journal requires between two and 200 lines'; END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    BEGIN
      v_account_id:=(v_item->>'account_id')::uuid;
      v_debit:=coalesce((v_item->>'debit')::numeric,0);
      v_credit:=coalesce((v_item->>'credit')::numeric,0);
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'Journal line % has invalid account or amounts',v_line_number;
    END;
    v_memo:=nullif(trim(coalesce(v_item->>'memo','')),'');
    IF v_debit<0 OR v_credit<0 OR v_debit>100000000000000 OR v_credit>100000000000000
      OR round(v_debit,2)<>v_debit OR round(v_credit,2)<>v_credit
      OR ((CASE WHEN v_debit>0 THEN 1 ELSE 0 END)+(CASE WHEN v_credit>0 THEN 1 ELSE 0 END))<>1
      THEN RAISE EXCEPTION 'Journal line % must contain one positive debit or credit amount',v_line_number; END IF;
    IF NOT EXISTS(
      SELECT 1 FROM public.chart_of_accounts a
      WHERE a.id=v_account_id AND a.company_id=p_company_id AND a.active AND NOT a.is_control_account
    ) THEN RAISE EXCEPTION 'Journal line % requires an active same-company account',v_line_number; END IF;
    v_debits:=v_debits+v_debit;
    v_credits:=v_credits+v_credit;
  END LOOP;
  IF v_debits<=0 OR v_debits<>v_credits
    THEN RAISE EXCEPTION 'Journal must balance exactly (debits %, credits %)',v_debits,v_credits; END IF;

  INSERT INTO public.journal_entries(
    company_id,entry_number,entry_date,description,source_module,source_reference,currency,status,created_by
  ) VALUES (
    p_company_id,upper(trim(p_entry_number)),p_entry_date,trim(p_description),lower(trim(p_source_module)),
    nullif(trim(coalesce(p_source_reference,'')),''),'ETB','draft',auth.uid()
  ) RETURNING id INTO v_entry_id;

  v_line_number:=0;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number:=v_line_number+1;
    INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit,credit,memo)
    VALUES (
      p_company_id,v_entry_id,v_line_number,(v_item->>'account_id')::uuid,
      coalesce((v_item->>'debit')::numeric,0),coalesce((v_item->>'credit')::numeric,0),
      nullif(trim(coalesce(v_item->>'memo','')),'')
    );
  END LOOP;
  RETURN v_entry_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_journal_draft(uuid,text,date,text,text,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_journal_draft(uuid,text,date,text,text,text,jsonb) TO authenticated;

-- Full-company trial balance from posted journal lines, never from a UI-limited page.
CREATE OR REPLACE FUNCTION public.get_trial_balance(
  p_company_id uuid,
  p_as_of date
)
RETURNS TABLE(
  account_id uuid,
  account_code text,
  account_name text,
  account_type text,
  normal_balance text,
  debit_balance numeric,
  credit_balance numeric
)
LANGUAGE plpgsql
STABLE
SET search_path=pg_catalog,public
AS $$
BEGIN
  IF auth.uid() IS NULL OR p_as_of IS NULL OR NOT EXISTS(
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id=p_company_id AND m.user_id=auth.uid() AND m.active AND m.role IN('founder_a','finance')
  ) THEN RAISE EXCEPTION 'Trial balance requires an authorised finance user and an as-of date'; END IF;
  RETURN QUERY
  WITH posted_totals AS (
    SELECT jl.account_id,sum(jl.debit)::numeric AS debits,sum(jl.credit)::numeric AS credits
    FROM public.journal_lines jl
    JOIN public.journal_entries je ON je.id=jl.journal_entry_id AND je.company_id=jl.company_id
    WHERE jl.company_id=p_company_id AND je.status='posted' AND je.entry_date<=p_as_of
    GROUP BY jl.account_id
  )
  SELECT a.id,a.code,a.account_name,a.account_type,a.normal_balance,
    greatest(coalesce(t.debits,0)-coalesce(t.credits,0),0)::numeric AS debit_balance,
    greatest(coalesce(t.credits,0)-coalesce(t.debits,0),0)::numeric AS credit_balance
  FROM public.chart_of_accounts a
  LEFT JOIN posted_totals t ON t.account_id=a.id
  WHERE a.company_id=p_company_id
  ORDER BY a.code;
END;
$$;

REVOKE ALL ON FUNCTION public.get_trial_balance(uuid,date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_trial_balance(uuid,date) TO authenticated;

-- Journal lines are part of the evidence trail too.
DROP TRIGGER IF EXISTS journal_lines_audit_event ON public.journal_lines;
CREATE TRIGGER journal_lines_audit_event
AFTER INSERT OR UPDATE OR DELETE ON public.journal_lines
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();
