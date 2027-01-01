-- Disposable baseline fixture for the finance migration integration test.
-- This is deliberately minimal and is NOT a production bootstrap.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA auth;
GRANT USAGE ON SCHEMA auth TO authenticated;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;

CREATE TABLE public.companies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  trading_name text NOT NULL,
  country_code char(2) NOT NULL
);
CREATE TABLE public.company_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  active boolean NOT NULL DEFAULT true,
  role text NOT NULL,
  UNIQUE(company_id, user_id)
);

INSERT INTO auth.users(id) VALUES
 ('11111111-1111-4111-8111-111111111111'),
 ('44444444-4444-4444-8444-444444444444'),
 ('88888888-8888-4888-8888-888888888888');
INSERT INTO public.companies(id, trading_name, country_code)
VALUES
 ('22222222-2222-4222-8222-222222222222', 'Palma', 'ET'),
 ('55555555-5555-4555-8555-555555555555', 'Other Company', 'ET');
INSERT INTO public.company_memberships(company_id, user_id, active, role)
VALUES
 ('22222222-2222-4222-8222-222222222222','11111111-1111-4111-8111-111111111111',true,'founder_a'),
 ('55555555-5555-4555-8555-555555555555','44444444-4444-4444-8444-444444444444',true,'founder_a'),
 ('22222222-2222-4222-8222-222222222222','88888888-8888-4888-8888-888888888888',true,'finance');

ALTER TABLE public.company_memberships ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.company_memberships TO authenticated;
CREATE POLICY "membership own row read" ON public.company_memberships
FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()));
