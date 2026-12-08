-- Applied to Supabase project qodqyexodksalsvfcxey as migration palma_finance_core_v1.
-- ETB-only accounting foundation. No tax rates or opening balances are seeded.

REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon, authenticated;

CREATE TABLE public.accounting_periods (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 company_id uuid NOT NULL REFERENCES public.companies(id),
 period_name text NOT NULL,
 starts_on date NOT NULL,
 ends_on date NOT NULL,
 status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed')),
 closed_at timestamptz,
 closed_by uuid REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(company_id,starts_on,ends_on),
 UNIQUE(company_id,id),
 CHECK(ends_on>=starts_on),
 CHECK((status='open' AND closed_at IS NULL AND closed_by IS NULL) OR
       (status='closed' AND closed_at IS NOT NULL AND closed_by IS NOT NULL))
);

CREATE TABLE public.chart_of_accounts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 company_id uuid NOT NULL REFERENCES public.companies(id),
 code text NOT NULL,
 account_name text NOT NULL,
 account_type text NOT NULL CHECK(account_type IN ('asset','liability','equity','revenue','contra_revenue','cost_of_sales','expense')),
 normal_balance text NOT NULL CHECK(normal_balance IN ('debit','credit')),
 is_control_account boolean NOT NULL DEFAULT false,
 is_system_account boolean NOT NULL DEFAULT false,
 active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(company_id,code),
 UNIQUE(company_id,id)
);

CREATE TABLE public.journal_entries (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 company_id uuid NOT NULL REFERENCES public.companies(id),
 entry_number text NOT NULL,
 entry_date date NOT NULL,
 description text NOT NULL,
 source_module text NOT NULL DEFAULT 'manual',
 source_reference text,
 currency char(3) NOT NULL DEFAULT 'ETB' CHECK(currency='ETB'),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','posted')),
 created_by uuid REFERENCES auth.users(id),
 posted_by uuid REFERENCES auth.users(id),
 posted_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(company_id,entry_number),
 UNIQUE(company_id,id),
 CHECK((status='draft' AND posted_at IS NULL AND posted_by IS NULL) OR
       (status='posted' AND posted_at IS NOT NULL AND posted_by IS NOT NULL))
);

CREATE TABLE public.journal_lines (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 company_id uuid NOT NULL,
 journal_entry_id uuid NOT NULL,
 line_number integer NOT NULL CHECK(line_number>0),
 account_id uuid NOT NULL,
 debit numeric(18,2) NOT NULL DEFAULT 0 CHECK(debit>=0),
 credit numeric(18,2) NOT NULL DEFAULT 0 CHECK(credit>=0),
 memo text,
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(company_id,journal_entry_id) REFERENCES public.journal_entries(company_id,id) ON DELETE RESTRICT,
 FOREIGN KEY(company_id,account_id) REFERENCES public.chart_of_accounts(company_id,id) ON DELETE RESTRICT,
 UNIQUE(company_id,journal_entry_id,line_number),
 CHECK((debit>0 AND credit=0) OR (credit>0 AND debit=0))
);

CREATE INDEX journal_entries_company_date_idx ON public.journal_entries(company_id,entry_date DESC);
CREATE INDEX journal_lines_company_account_idx ON public.journal_lines(company_id,account_id);
CREATE INDEX accounting_periods_company_status_idx ON public.accounting_periods(company_id,status);

CREATE OR REPLACE FUNCTION public.guard_journal_entry()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE n integer; d numeric(18,2); c numeric(18,2);
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.status<>'draft' THEN RAISE EXCEPTION 'Create journal entries as drafts first'; END IF;
  NEW.created_by:=coalesce(NEW.created_by,auth.uid());
  RETURN NEW;
 END IF;
 IF OLD.status='posted' THEN RAISE EXCEPTION 'Posted journal entries are immutable; create a reversing entry'; END IF;
 IF NEW.status='posted' AND OLD.status<>'posted' THEN
  IF NEW.posted_by IS NOT NULL AND NEW.posted_by<>auth.uid() THEN RAISE EXCEPTION 'posted_by must match authenticated user'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.accounting_periods p WHERE p.company_id=NEW.company_id AND NEW.entry_date BETWEEN p.starts_on AND p.ends_on AND p.status='open')
   THEN RAISE EXCEPTION 'No open accounting period covers this journal date'; END IF;
  SELECT count(*),coalesce(sum(debit),0),coalesce(sum(credit),0) INTO n,d,c
   FROM public.journal_lines WHERE company_id=NEW.company_id AND journal_entry_id=NEW.id;
  IF n<2 OR d<=0 OR d<>c THEN RAISE EXCEPTION 'Journal must contain at least two lines and balance exactly (debits %, credits %)',d,c; END IF;
  NEW.posted_by:=coalesce(NEW.posted_by,auth.uid());
  NEW.posted_at:=coalesce(NEW.posted_at,now());
  IF NEW.posted_by IS NULL THEN RAISE EXCEPTION 'An authenticated poster is required'; END IF;
 ELSIF NEW.status<>'draft' THEN RAISE EXCEPTION 'Invalid journal status transition';
 END IF;
 RETURN NEW;
END; $$;

CREATE TRIGGER journal_entry_guard BEFORE INSERT OR UPDATE ON public.journal_entries
FOR EACH ROW EXECUTE FUNCTION public.guard_journal_entry();

CREATE OR REPLACE FUNCTION public.guard_journal_line_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
DECLARE s text; co uuid; je uuid;
BEGIN
 IF TG_OP='DELETE' THEN co:=OLD.company_id; je:=OLD.journal_entry_id;
 ELSE co:=NEW.company_id; je:=NEW.journal_entry_id; END IF;
 SELECT status INTO s FROM public.journal_entries WHERE company_id=co AND id=je FOR UPDATE;
 IF s IS DISTINCT FROM 'draft' THEN RAISE EXCEPTION 'Journal lines can only change while parent entry is draft'; END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END; $$;

CREATE TRIGGER journal_line_guard BEFORE INSERT OR UPDATE OR DELETE ON public.journal_lines
FOR EACH ROW EXECUTE FUNCTION public.guard_journal_line_mutation();

CREATE OR REPLACE FUNCTION public.guard_accounting_period_close()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN
 IF OLD.status='closed' AND NEW.status<>'closed' THEN RAISE EXCEPTION 'Closed periods cannot be reopened through the application'; END IF;
 IF NEW.status='closed' AND OLD.status='open' THEN
  IF EXISTS(SELECT 1 FROM public.journal_entries e WHERE e.company_id=NEW.company_id AND e.entry_date BETWEEN NEW.starts_on AND NEW.ends_on AND e.status='draft')
   THEN RAISE EXCEPTION 'Cannot close a period while draft journal entries remain'; END IF;
  NEW.closed_at:=coalesce(NEW.closed_at,now());
  NEW.closed_by:=coalesce(NEW.closed_by,auth.uid());
  IF NEW.closed_by IS NULL THEN RAISE EXCEPTION 'An authenticated closer is required'; END IF;
 END IF;
 RETURN NEW;
END; $$;

CREATE TRIGGER accounting_period_close_guard BEFORE UPDATE ON public.accounting_periods
FOR EACH ROW EXECUTE FUNCTION public.guard_accounting_period_close();

ALTER TABLE public.accounting_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chart_of_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_lines ENABLE ROW LEVEL SECURITY;

CREATE POLICY "members read accounting periods" ON public.accounting_periods FOR SELECT TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounting_periods.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "finance roles manage accounting periods" ON public.accounting_periods FOR INSERT TO authenticated
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounting_periods.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "finance roles update accounting periods" ON public.accounting_periods FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounting_periods.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=accounting_periods.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));

CREATE POLICY "members read chart of accounts" ON public.chart_of_accounts FOR SELECT TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=chart_of_accounts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "finance roles insert chart of accounts" ON public.chart_of_accounts FOR INSERT TO authenticated
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=chart_of_accounts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "finance roles update chart of accounts" ON public.chart_of_accounts FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=chart_of_accounts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=chart_of_accounts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));

CREATE POLICY "members read journal entries" ON public.journal_entries FOR SELECT TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_entries.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "finance roles insert journal entries" ON public.journal_entries FOR INSERT TO authenticated
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_entries.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "finance roles update journal entries" ON public.journal_entries FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_entries.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_entries.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "founder_a delete draft journal entries" ON public.journal_entries FOR DELETE TO authenticated
USING(status='draft' AND EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_entries.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role='founder_a'));

CREATE POLICY "members read journal lines" ON public.journal_lines FOR SELECT TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active));
CREATE POLICY "finance roles insert journal lines" ON public.journal_lines FOR INSERT TO authenticated
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "finance roles update journal lines" ON public.journal_lines FOR UPDATE TO authenticated
USING(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')))
WITH CHECK(EXISTS(SELECT 1 FROM public.company_memberships m WHERE m.company_id=journal_lines.company_id AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));
CREATE POLICY "finance roles delete draft journal lines" ON public.journal_lines FOR DELETE TO authenticated
USING(EXISTS(SELECT 1 FROM public.journal_entries e JOIN public.company_memberships m ON m.company_id=e.company_id
 WHERE e.company_id=journal_lines.company_id AND e.id=journal_lines.journal_entry_id AND e.status='draft'
 AND m.user_id=(SELECT auth.uid()) AND m.active AND m.role IN('founder_a','finance')));

INSERT INTO public.chart_of_accounts(company_id,code,account_name,account_type,normal_balance,is_control_account,is_system_account)
SELECT c.id,v.code,v.account_name,v.account_type,v.normal_balance,v.is_control,true
FROM public.companies c CROSS JOIN (VALUES
 ('1000','Cash on hand','asset','debit',true),('1010','Bank accounts','asset','debit',true),
 ('1100','Trade receivables','asset','debit',true),('1200','Inventory','asset','debit',true),
 ('1300','Recoverable input tax - subject to verification','asset','debit',true),
 ('1400','Prepayments and supplier advances','asset','debit',false),('2000','Trade payables','liability','credit',true),
 ('2100','Output tax payable - subject to verification','liability','credit',true),
 ('2110','Withholding tax payable - subject to verification','liability','credit',true),
 ('2200','Other taxes and statutory liabilities','liability','credit',true),
 ('3000','Issued share capital','equity','credit',true),('3100','Retained earnings','equity','credit',false),
 ('4000','Trading revenue','revenue','credit',false),('4100','Sales returns and allowances','contra_revenue','debit',false),
 ('5000','Cost of goods sold','cost_of_sales','debit',false),('5100','Inbound freight and handling','cost_of_sales','debit',false),
 ('6000','Delivery and distribution expense','expense','debit',false),('6100','Rent and premises','expense','debit',false),
 ('6200','Utilities','expense','debit',false),('6300','Communications','expense','debit',false),
 ('6400','Bank and payment charges','expense','debit',false),('6500','Administrative and professional fees','expense','debit',false),
 ('6600','Inventory damage, expiry and shrinkage','expense','debit',false),
 ('6700','Income tax expense - subject to current law','expense','debit',false)
) AS v(code,account_name,account_type,normal_balance,is_control)
WHERE c.trading_name='Palma' AND c.country_code='ET'
ON CONFLICT(company_id,code) DO NOTHING;
