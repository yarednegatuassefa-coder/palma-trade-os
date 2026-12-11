\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);

-- A maker creates a balanced journal atomically. The API exposes no direct table writes.
DO $journal_maker$
DECLARE v_journal uuid;
BEGIN
  SELECT public.create_journal_entry_with_lines(
    '22222222-2222-4222-8222-222222222222',
    'CI-MAKER-CHECKER','2026-03-15','Maker-checker utility accrual',
    jsonb_build_array(
      jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='6200'),'debit',125.50,'credit',0,'memo','Utility expense'),
      jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='22222222-2222-4222-8222-222222222222' AND code='1400'),'debit',0,'credit',125.50,'memo','Prepayment release')
    )
  ) INTO v_journal;
  IF NOT EXISTS(SELECT 1 FROM public.journal_entries WHERE id=v_journal AND status='draft' AND created_by=auth.uid())
    THEN RAISE EXCEPTION 'Atomic journal draft was not created for the authenticated maker'; END IF;
  BEGIN
    PERFORM public.approve_and_post_journal('22222222-2222-4222-8222-222222222222',v_journal,'Maker cannot approve own journal');
    RAISE EXCEPTION 'TEST FAILURE: maker approved their own journal';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: maker approved their own journal' THEN RAISE; END IF;
  END;
END $journal_maker$;

-- An independent Finance user approves and posts the journal.
RESET ROLE;
SELECT id AS journal_id FROM public.journal_entries
WHERE company_id='22222222-2222-4222-8222-222222222222' AND entry_number='CI-MAKER-CHECKER' \gset
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
SELECT public.approve_and_post_journal(
  '22222222-2222-4222-8222-222222222222',
  :'journal_id',
  'Reviewed source document and balanced accounting treatment.'
);

DO $journal_approval$
DECLARE v_entry public.journal_entries%ROWTYPE; v_approval public.journal_posting_approvals%ROWTYPE;
BEGIN
  SELECT * INTO v_entry FROM public.journal_entries WHERE entry_number='CI-MAKER-CHECKER';
  SELECT * INTO v_approval FROM public.journal_posting_approvals WHERE journal_entry_id=v_entry.id;
  IF v_entry.status<>'posted' OR v_entry.posted_by<>'44444444-4444-4444-8444-444444444444'
    OR v_approval.maker_user_id<>'11111111-1111-4111-8111-111111111111'
    OR v_approval.approver_user_id<>'44444444-4444-4444-8444-444444444444'
    THEN RAISE EXCEPTION 'Independent journal approval and posting provenance was not retained'; END IF;
END $journal_approval$;

-- Direct client mutation is denied; approved entries remain immutable.
DO $journal_direct_write$
BEGIN
  BEGIN
    UPDATE public.journal_entries SET description='tampered' WHERE entry_number='CI-MAKER-CHECKER';
    RAISE EXCEPTION 'TEST FAILURE: direct journal mutation was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO public.journal_lines(company_id,journal_entry_id,line_number,account_id,debit,credit)
    SELECT e.company_id,e.id,3,a.id,1,0 FROM public.journal_entries e
    JOIN public.chart_of_accounts a ON a.company_id=e.company_id AND a.code='6200'
    WHERE e.entry_number='CI-MAKER-CHECKER';
    RAISE EXCEPTION 'TEST FAILURE: direct journal line insert was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $journal_direct_write$;

-- A user cannot create a journal in a company where they have no active membership.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $journal_tenant$
BEGIN
  BEGIN
    PERFORM public.create_journal_entry_with_lines(
      '55555555-5555-4555-8555-555555555555',
      'CI-CROSS-TENANT','2026-03-15','Cross tenant journal attempt',
      jsonb_build_array(
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='55555555-5555-4555-8555-555555555555' AND code='6200'),'debit',1,'credit',0),
        jsonb_build_object('account_id',(SELECT id FROM public.chart_of_accounts WHERE company_id='55555555-5555-4555-8555-555555555555' AND code='1400'),'debit',0,'credit',1)
      )
    );
    RAISE EXCEPTION 'TEST FAILURE: cross-tenant journal creation was allowed';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: cross-tenant journal creation was allowed' THEN RAISE; END IF;
  END;
END $journal_tenant$;

RESET ROLE;
