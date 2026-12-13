-- Disposable application-schema replay smoke tests. Never run against production.
DO $$
DECLARE
  table_count integer;
  constraint_count integer;
  index_count integer;
  policy_count integer;
  trigger_count integer;
  function_count integer;
  rls_count integer;
  default_acl_count integer;
BEGIN
  SELECT count(*) INTO table_count FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r';
  SELECT count(*) INTO constraint_count FROM pg_constraint c JOIN pg_class t ON t.oid=c.conrelid JOIN pg_namespace n ON n.oid=t.relnamespace WHERE n.nspname='public';
  SELECT count(*) INTO index_count FROM pg_indexes WHERE schemaname='public';
  SELECT count(*) INTO policy_count FROM pg_policies WHERE schemaname='public';
  SELECT count(*) INTO trigger_count FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND NOT t.tgisinternal;
  SELECT count(*) INTO function_count FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public';
  SELECT count(*) INTO rls_count FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r' AND c.relrowsecurity;
  SELECT count(*) INTO default_acl_count FROM pg_default_acl WHERE defaclnamespace='public'::regnamespace;
  IF table_count <> 25 OR constraint_count <> 160 OR index_count <> 102 OR policy_count <> 85 OR trigger_count <> 6 OR function_count <> 6 OR rls_count <> 25 OR default_acl_count <> 6 THEN
    RAISE EXCEPTION 'Baseline count mismatch: tables %, constraints %, indexes %, policies %, triggers %, functions %, RLS tables %, default ACLs %',
      table_count, constraint_count, index_count, policy_count, trigger_count, function_count, rls_count, default_acl_count;
  END IF;
END $$;

INSERT INTO auth.users (id) VALUES
  ('10000000-0000-4000-8000-000000000001'),
  ('20000000-0000-4000-8000-000000000002'),
  ('30000000-0000-4000-8000-000000000003');
INSERT INTO public.companies (id, legal_name) VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'PALMA Replay Tenant A'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'PALMA Replay Tenant B');
INSERT INTO public.company_memberships (company_id, user_id, role, active) VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-000000000001', 'founder_a', true),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '20000000-0000-4000-8000-000000000002', 'founder_a', true),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-000000000003', 'founder_a', true);

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
DECLARE visible_companies integer; visible_memberships integer;
BEGIN
  SELECT count(*) INTO visible_companies FROM public.companies;
  SELECT count(*) INTO visible_memberships FROM public.company_memberships;
  IF visible_companies <> 1 OR visible_memberships <> 1 THEN
    RAISE EXCEPTION 'Tenant isolation failed for authenticated user: companies %, memberships %', visible_companies, visible_memberships;
  END IF;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE service_role;
DO $$
DECLARE visible_companies integer;
BEGIN
  SELECT count(*) INTO visible_companies FROM public.companies;
  IF visible_companies <> 2 THEN
    RAISE EXCEPTION 'Expected service_role BYPASSRLS in disposable Supabase-role model; saw % companies', visible_companies;
  END IF;
END $$;
RESET ROLE;
