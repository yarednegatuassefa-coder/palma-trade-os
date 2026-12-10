-- Runs against the actual finance-core migration in disposable PostgreSQL.
\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

INSERT INTO public.accounting_periods(company_id, period_name, starts_on, ends_on)
VALUES ('22222222-2222-4222-8222-222222222222', 'CI test period', '2026-01-01', '2026-12-31');

-- An unbalanced journal must be rejected at the database boundary.
INSERT INTO public.journal_entries(company_id, entry_number, entry_date, description)
VALUES ('22222222-2222-4222-8222-222222222222', 'CI-UNBALANCED', '2026-02-01', 'Expected rejection');
INSERT INTO public.journal_lines(company_id, journal_entry_id, line_number, account_id, debit)
SELECT e.company_id, e.id, 1, a.id, 10.00
FROM public.journal_entries e
JOIN public.chart_of_accounts a ON a.company_id=e.company_id AND a.code='1000'
WHERE e.entry_number='CI-UNBALANCED';
INSERT INTO public.journal_lines(company_id, journal_entry_id, line_number, account_id, credit)
SELECT e.company_id, e.id, 2, a.id, 9.00
FROM public.journal_entries e
JOIN public.chart_of_accounts a ON a.company_id=e.company_id AND a.code='4000'
WHERE e.entry_number='CI-UNBALANCED';

DO $$
BEGIN
  UPDATE public.journal_entries SET status='posted'
  WHERE entry_number='CI-UNBALANCED';
  RAISE EXCEPTION 'TEST FAILURE: unbalanced journal was posted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM = 'TEST FAILURE: unbalanced journal was posted' THEN RAISE; END IF;
END $$;

-- A balanced journal must post, and a posted journal must be immutable.
INSERT INTO public.journal_entries(company_id, entry_number, entry_date, description)
VALUES ('22222222-2222-4222-8222-222222222222', 'CI-BALANCED', '2026-02-02', 'Balanced test journal');
INSERT INTO public.journal_lines(company_id, journal_entry_id, line_number, account_id, debit)
SELECT e.company_id, e.id, 1, a.id, 10.00
FROM public.journal_entries e
JOIN public.chart_of_accounts a ON a.company_id=e.company_id AND a.code='1000'
WHERE e.entry_number='CI-BALANCED';
INSERT INTO public.journal_lines(company_id, journal_entry_id, line_number, account_id, credit)
SELECT e.company_id, e.id, 2, a.id, 10.00
FROM public.journal_entries e
JOIN public.chart_of_accounts a ON a.company_id=e.company_id AND a.code='4000'
WHERE e.entry_number='CI-BALANCED';
UPDATE public.journal_entries SET status='posted'
WHERE entry_number='CI-BALANCED';

DO $$
BEGIN
  UPDATE public.journal_entries SET description='tampered'
  WHERE entry_number='CI-BALANCED';
  RAISE EXCEPTION 'TEST FAILURE: posted journal was mutable';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM = 'TEST FAILURE: posted journal was mutable' THEN RAISE; END IF;
END $$;

RESET ROLE;
