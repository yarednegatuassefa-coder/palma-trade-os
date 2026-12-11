-- Runs against the finance-core and maker-checker migrations in disposable PostgreSQL.
\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

INSERT INTO public.accounting_periods(company_id,period_name,starts_on,ends_on)
VALUES ('22222222-2222-4222-8222-222222222222','CI test period','2026-01-01','2026-12-31');

-- Overlapping periods are rejected by the database.
DO $period_overlap$
BEGIN
  BEGIN
    INSERT INTO public.accounting_periods(company_id,period_name,starts_on,ends_on)
    VALUES ('22222222-2222-4222-8222-222222222222','Overlapping period','2026-06-01','2027-01-31');
    RAISE EXCEPTION 'TEST FAILURE: overlapping accounting period was created';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: overlapping accounting period was created' THEN RAISE; END IF;
  END;
END $period_overlap$;

-- An unbalanced journal cannot be approved by a separate finance reviewer.
INSERT INTO public.journal_entries(company_id,entry_number,entry_date,description)
VALUES ('22222222-2222-4222-8222-222222222222','CI-UNBALANCED','2026-02-01','Expected rejection');
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit)
SELECT e.company_id,e.id,1,a.id,10.00
FROM public.journal_entries e JOIN public.chart_of_accounts a
 ON a.company_id=e.company_id AND a.code='4000'
WHERE e.entry_number='CI-UNBALANCED';
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,credit)
SELECT e.company_id,e.id,2,a.id,9.00
FROM public.journal_entries e JOIN public.chart_of_accounts a
 ON a.company_id=e.company_id AND a.code='5000'
WHERE e.entry_number='CI-UNBALANCED';

SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
DO $unbalanced$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET status='approved' WHERE entry_number='CI-UNBALANCED';
    RAISE EXCEPTION 'TEST FAILURE: unbalanced journal was approved';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: unbalanced journal was approved' THEN RAISE; END IF;
  END;
END $unbalanced$;

-- A balanced journal still requires a different preparer and approver.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.journal_entries(company_id,entry_number,entry_date,description)
VALUES ('22222222-2222-4222-8222-222222222222','CI-BALANCED','2026-02-02','Balanced test journal');
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit)
SELECT e.company_id,e.id,1,a.id,10.00
FROM public.journal_entries e JOIN public.chart_of_accounts a
 ON a.company_id=e.company_id AND a.code='4000'
WHERE e.entry_number='CI-BALANCED';
INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,credit)
SELECT e.company_id,e.id,2,a.id,10.00
FROM public.journal_entries e JOIN public.chart_of_accounts a
 ON a.company_id=e.company_id AND a.code='5000'
WHERE e.entry_number='CI-BALANCED';

DO $self_approval$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET status='approved' WHERE entry_number='CI-BALANCED';
    RAISE EXCEPTION 'TEST FAILURE: journal preparer approved their own entry';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: journal preparer approved their own entry' THEN RAISE; END IF;
  END;
END $self_approval$;

SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
UPDATE public.journal_entries SET status='approved' WHERE entry_number='CI-BALANCED';

-- Manual journal source classification cannot be changed to bypass subledger controls.
DO $source_immutability$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET source_module='inventory' WHERE entry_number='CI-BALANCED';
    RAISE EXCEPTION 'TEST FAILURE: manual journal source was mutable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: manual journal source was mutable' THEN RAISE; END IF;
  END;
END $source_immutability$;

-- Approved lines cannot be changed, even by Finance.
DO $approved_lines$
BEGIN
  BEGIN
    UPDATE public.journal_lines SET debit=11.00
    WHERE journal_entry_id=(SELECT id FROM public.journal_entries WHERE entry_number='CI-BALANCED')
      AND line_number=1;
    RAISE EXCEPTION 'TEST FAILURE: approved journal line was mutable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: approved journal line was mutable' THEN RAISE; END IF;
  END;
END $approved_lines$;

-- Moving a line from an approved journal into a draft journal must not bypass immutability.
INSERT INTO public.journal_entries(company_id,entry_number,entry_date,description)
VALUES ('22222222-2222-4222-8222-222222222222','CI-TARGET-DRAFT','2026-02-03','Target draft for immutability test');

DO $approved_line_move$
BEGIN
  BEGIN
    UPDATE public.journal_lines
    SET journal_entry_id=(SELECT id FROM public.journal_entries WHERE entry_number='CI-TARGET-DRAFT')
    WHERE journal_entry_id=(SELECT id FROM public.journal_entries WHERE entry_number='CI-BALANCED')
      AND line_number=1;
    RAISE EXCEPTION 'TEST FAILURE: approved journal line was moved into a draft journal';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: approved journal line was moved into a draft journal' THEN RAISE; END IF;
  END;
END $approved_line_move$;

-- The preparer cannot post; a distinct Finance user can post the approved entry.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $preparer_post$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET status='posted' WHERE entry_number='CI-BALANCED';
    RAISE EXCEPTION 'TEST FAILURE: journal preparer posted their own entry';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: journal preparer posted their own entry' THEN RAISE; END IF;
  END;
END $preparer_post$;

SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
UPDATE public.journal_entries SET status='posted' WHERE entry_number='CI-BALANCED';

DO $posted_immutable$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET description='tampered' WHERE entry_number='CI-BALANCED';
    RAISE EXCEPTION 'TEST FAILURE: posted journal was mutable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: posted journal was mutable' THEN RAISE; END IF;
  END;
END $posted_immutable$;

-- Trial balance is calculated from all posted lines, not the page's recent-entry window.
DO $trial_balance$
DECLARE v_debit numeric; v_credit numeric; v_total_debit numeric; v_total_credit numeric;
BEGIN
  SELECT debit_balance INTO v_debit FROM public.get_trial_balance(
    '22222222-2222-4222-8222-222222222222','2026-12-31'
  ) WHERE account_code='4000';
  SELECT credit_balance INTO v_credit FROM public.get_trial_balance(
    '22222222-2222-4222-8222-222222222222','2026-12-31'
  ) WHERE account_code='5000';
  SELECT sum(debit_balance),sum(credit_balance) INTO v_total_debit,v_total_credit
  FROM public.get_trial_balance('22222222-2222-4222-8222-222222222222','2026-12-31');
  IF v_debit<>10 OR v_credit<>10 OR v_total_debit<>v_total_credit
    THEN RAISE EXCEPTION 'Posted-ledger trial balance failed: debit %, credit %, totals % / %',v_debit,v_credit,v_total_debit,v_total_credit; END IF;
END $trial_balance$;

-- Atomic draft RPC creates a reconciled header and all lines.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
SELECT public.create_journal_draft(
  '22222222-2222-4222-8222-222222222222','CI-ATOMIC-JE','2026-03-01',
  'Atomic journal draft test','manual','ci-atomic-journal',
  jsonb_build_array(
    jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='4000'),'debit',25.00,'credit',0,'memo','Debit fixture'),
    jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='5000'),'debit',0,'credit',25.00,'memo','Credit fixture')
  )
);

DO $atomic_journal$
DECLARE v_lines integer; v_debits numeric; v_credits numeric; v_status text;
BEGIN
  SELECT status INTO v_status FROM public.journal_entries WHERE entry_number='CI-ATOMIC-JE';
  SELECT count(*),sum(debit),sum(credit) INTO v_lines,v_debits,v_credits
  FROM public.journal_lines WHERE journal_entry_id=(SELECT id FROM public.journal_entries WHERE entry_number='CI-ATOMIC-JE');
  IF v_status<>'draft' OR v_lines<>2 OR v_debits<>25 OR v_credits<>25
    THEN RAISE EXCEPTION 'Atomic journal draft did not reconcile: status %, lines %, debit %, credit %',v_status,v_lines,v_debits,v_credits; END IF;
END $atomic_journal$;

-- Manual journal RPC cannot write to control accounts such as cash.
DO $manual_control_account$
DECLARE v_failed boolean:=false;
BEGIN
  BEGIN
    PERFORM public.create_journal_draft(
      '22222222-2222-4222-8222-222222222222','CI-MANUAL-CONTROL-FAIL','2026-03-03',
      'Manual control account rejection','manual',NULL,
      jsonb_build_array(
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='1000'),'debit',25.00,'credit',0),
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='4000'),'debit',0,'credit',25.00)
      )
    );
    RAISE EXCEPTION 'TEST FAILURE: manual journal used a control account';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: manual journal used a control account' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Manual control-account posting was not rejected'; END IF;
  IF EXISTS(SELECT 1 FROM public.journal_entries WHERE entry_number='CI-MANUAL-CONTROL-FAIL')
    THEN RAISE EXCEPTION 'Rejected control-account journal left an orphan header'; END IF;
END $manual_control_account$;

-- Invalid line totals roll back the complete journal draft.
DO $atomic_journal_rollback$
DECLARE v_failed boolean:=false;
BEGIN
  BEGIN
    PERFORM public.create_journal_draft(
      '22222222-2222-4222-8222-222222222222','CI-ATOMIC-JE-FAIL','2026-03-02',
      'Invalid atomic journal test','manual',NULL,
      jsonb_build_array(
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='4000'),'debit',25.00,'credit',0),
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='5000'),'debit',0,'credit',24.00)
      )
    );
    RAISE EXCEPTION 'TEST FAILURE: unbalanced atomic journal was created';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: unbalanced atomic journal was created' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Invalid atomic journal did not fail'; END IF;
  IF EXISTS(SELECT 1 FROM public.journal_entries WHERE entry_number='CI-ATOMIC-JE-FAIL')
    THEN RAISE EXCEPTION 'Failed atomic journal creation left an orphan header'; END IF;
END $atomic_journal_rollback$;

-- Period closure is blocked while draft journals remain.
DO $period_close_guard$
BEGIN
  BEGIN
    UPDATE public.accounting_periods SET status='closed'
    WHERE period_name='CI test period';
    RAISE EXCEPTION 'TEST FAILURE: period closed with draft journals';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: period closed with draft journals' THEN RAISE; END IF;
  END;
END $period_close_guard$;


-- Trial balance access is company-scoped; an authorised user in one tenant
-- cannot query another company's ledger through the reporting RPC.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $trial_balance_tenant$
BEGIN
  BEGIN
    PERFORM 1 FROM public.get_trial_balance(
      '55555555-5555-4555-8555-555555555555','2026-12-31'
    );
    RAISE EXCEPTION 'TEST FAILURE: trial balance exposed another company';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: trial balance exposed another company' THEN RAISE; END IF;
  END;
END $trial_balance_tenant$;


-- Inventory valuation decisions are append-only and callable only through the
-- validated maker-checker RPC. Authenticated clients cannot write decision rows.
DO $valuation_review_schema$
BEGIN
  IF to_regclass('public.inventory_valuation_proposal_decisions') IS NULL THEN
    RAISE EXCEPTION 'Inventory valuation decision evidence table is missing';
  END IF;
  IF to_regprocedure('public.decide_inventory_valuation_proposal(uuid,text,text)') IS NULL THEN
    RAISE EXCEPTION 'Inventory valuation maker-checker RPC is missing';
  END IF;
  IF has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','INSERT')
    OR has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','UPDATE')
    OR has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','DELETE') THEN
    RAISE EXCEPTION 'Authenticated clients must not directly mutate valuation decisions';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.inventory_valuation_proposal_decisions'::regclass
      AND tgname='inventory_valuation_decisions_immutable' AND NOT tgisinternal
  ) THEN RAISE EXCEPTION 'Inventory valuation decisions must have an immutability trigger'; END IF;
END $valuation_review_schema$;

RESET ROLE;
