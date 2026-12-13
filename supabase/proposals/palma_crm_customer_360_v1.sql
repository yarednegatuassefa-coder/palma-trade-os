-- PALMA CRM functional foundation v1.
-- PROPOSAL ONLY: do not place in supabase/migrations or apply to production.
-- Requires the reviewed PALMA Core permission-registry proposal to exist first.
BEGIN;

CREATE TABLE public.crm_accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  account_type text NOT NULL CHECK (account_type IN ('organization','individual')),
  legal_name text,
  display_name text NOT NULL CHECK (length(trim(display_name)) BETWEEN 2 AND 240),
  lifecycle_status text NOT NULL DEFAULT 'prospect'
    CHECK (lifecycle_status IN ('prospect','customer','inactive','archived')),
  owner_user_id uuid REFERENCES auth.users(id),
  source text NOT NULL DEFAULT 'manual' CHECK (source IN ('manual','import','web_form','integration')),
  external_reference text,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  updated_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  UNIQUE (id, company_id),
  CHECK (account_type <> 'organization' OR nullif(trim(legal_name), '') IS NOT NULL)
);

CREATE TABLE public.crm_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  full_name text NOT NULL CHECK (length(trim(full_name)) BETWEEN 2 AND 240),
  job_title text,
  email text,
  email_normalized text GENERATED ALWAYS AS (nullif(lower(trim(email)), '')) STORED,
  phone text,
  phone_normalized text GENERATED ALWAYS AS (nullif(regexp_replace(phone, '[^0-9+]', '', 'g'), '')) STORED,
  preferred_channel text CHECK (preferred_channel IN ('email','phone','sms','whatsapp','none')),
  lifecycle_status text NOT NULL DEFAULT 'active' CHECK (lifecycle_status IN ('active','inactive','do_not_contact')),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  updated_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  UNIQUE (id, company_id)
);

CREATE TABLE public.crm_account_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  account_id uuid NOT NULL,
  contact_id uuid NOT NULL,
  relationship_role text,
  is_primary boolean NOT NULL DEFAULT false,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, account_id, contact_id),
  FOREIGN KEY (account_id, company_id) REFERENCES public.crm_accounts(id, company_id),
  FOREIGN KEY (contact_id, company_id) REFERENCES public.crm_contacts(id, company_id)
);
CREATE UNIQUE INDEX crm_one_primary_contact_per_account
  ON public.crm_account_contacts(company_id, account_id) WHERE is_primary;

CREATE TABLE public.crm_duplicate_candidates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  left_record_type text NOT NULL CHECK (left_record_type IN ('account','contact')),
  left_record_id uuid NOT NULL,
  right_record_type text NOT NULL CHECK (right_record_type IN ('account','contact')),
  right_record_id uuid NOT NULL,
  match_reasons jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(match_reasons) = 'array'),
  confidence numeric(5,4) CHECK (confidence BETWEEN 0 AND 1),
  status text NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review','confirmed_duplicate','not_duplicate','resolved')),
  reviewed_by uuid REFERENCES auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (left_record_id <> right_record_id),
  CHECK ((status = 'pending_review' AND reviewed_by IS NULL AND reviewed_at IS NULL)
      OR (status <> 'pending_review' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
);

CREATE TABLE public.crm_audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  aggregate_type text NOT NULL,
  aggregate_id uuid NOT NULL,
  event_type text NOT NULL,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  command_id uuid NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(payload) = 'object'),
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.crm_command_receipts (
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  command_name text NOT NULL,
  idempotency_key text NOT NULL CHECK (length(idempotency_key) BETWEEN 8 AND 160),
  payload_sha256 text NOT NULL CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  result_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, actor_id, command_name, idempotency_key)
);

CREATE INDEX crm_accounts_company_name_idx ON public.crm_accounts(company_id, lower(display_name));
CREATE INDEX crm_contacts_company_email_idx ON public.crm_contacts(company_id, email_normalized) WHERE email_normalized IS NOT NULL;
CREATE INDEX crm_contacts_company_phone_idx ON public.crm_contacts(company_id, phone_normalized) WHERE phone_normalized IS NOT NULL;
CREATE INDEX crm_audit_events_company_aggregate_idx ON public.crm_audit_events(company_id, aggregate_type, aggregate_id, occurred_at DESC);
CREATE INDEX crm_duplicate_candidates_review_idx ON public.crm_duplicate_candidates(company_id, status, created_at);

-- This helper is the database authority for CRM commands. It accepts no actor ID
-- from the caller; auth.uid() is the only human identity source.
CREATE OR REPLACE FUNCTION public.palma_crm_assert_permission(p_company_id uuid, p_permission_id text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_role text;
  v_policy_version integer;
  v_allowed boolean;
  v_denied boolean;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT role INTO v_role FROM public.company_memberships
   WHERE company_id = p_company_id AND user_id = v_actor AND active = true;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Active company membership required'; END IF;

  -- Shared lock serializes the command with permission-registry version changes.
  SELECT policy_version INTO v_policy_version
    FROM public.palma_company_policy_versions
   WHERE company_id = p_company_id FOR SHARE;
  IF v_policy_version IS NULL THEN RAISE EXCEPTION 'Company permission policy unavailable'; END IF;

  SELECT
    coalesce(bool_or(g.effect = 'allow'), false),
    coalesce(bool_or(g.effect = 'deny'), false)
  INTO v_allowed, v_denied
  FROM public.palma_permission_grants g
  WHERE g.company_id = p_company_id
    AND g.permission_id = p_permission_id
    AND (g.valid_from IS NULL OR g.valid_from <= now())
    AND (g.valid_until IS NULL OR g.valid_until > now())
    AND ((g.subject_type = 'user' AND g.subject_user_id = v_actor)
      OR (g.subject_type = 'role' AND g.subject_role = v_role))
    AND NOT EXISTS (
      SELECT 1 FROM public.palma_permission_revocations r
       WHERE r.grant_id = g.grant_id AND r.company_id = g.company_id
    );
  IF v_denied THEN RAISE EXCEPTION 'Explicit CRM permission denial'; END IF;
  IF NOT v_allowed THEN RAISE EXCEPTION 'Explicit CRM permission grant required'; END IF;
  RETURN v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_crm_create_account(
  p_company_id uuid,
  p_idempotency_key text,
  p_account_type text,
  p_display_name text,
  p_legal_name text DEFAULT NULL,
  p_owner_user_id uuid DEFAULT NULL,
  p_source text DEFAULT 'manual'
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_actor uuid;
  v_id uuid;
  v_command uuid := gen_random_uuid();
  v_hash text;
  v_existing public.crm_command_receipts%ROWTYPE;
BEGIN
  v_actor := public.palma_crm_assert_permission(p_company_id, 'crm.account.create');
  v_hash := encode(digest(jsonb_build_object('account_type',p_account_type,'display_name',trim(p_display_name),'legal_name',nullif(trim(p_legal_name),''),'owner_user_id',p_owner_user_id,'source',p_source)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.account.create',p_idempotency_key,v_hash)
  ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts
   WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.account.create' AND idempotency_key=p_idempotency_key
   FOR UPDATE;
  IF v_existing.payload_sha256 <> v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;

  IF p_owner_user_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.company_memberships WHERE company_id=p_company_id AND user_id=p_owner_user_id AND active
  ) THEN RAISE EXCEPTION 'Account owner must be an active member of this company'; END IF;

  INSERT INTO public.crm_accounts(company_id,account_type,display_name,legal_name,owner_user_id,source,created_by,updated_by)
  VALUES(p_company_id,p_account_type,trim(p_display_name),nullif(trim(p_legal_name),''),p_owner_user_id,p_source,v_actor,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id
   WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.account.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'account',v_id,'crm.account.created',v_actor,v_command,
    jsonb_build_object('account_type',p_account_type,'display_name',trim(p_display_name),'source',p_source));
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_crm_create_contact(
  p_company_id uuid,
  p_idempotency_key text,
  p_full_name text,
  p_email text DEFAULT NULL,
  p_phone text DEFAULT NULL,
  p_job_title text DEFAULT NULL,
  p_preferred_channel text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_actor uuid;
  v_id uuid;
  v_command uuid := gen_random_uuid();
  v_hash text;
  v_existing public.crm_command_receipts%ROWTYPE;
BEGIN
  v_actor := public.palma_crm_assert_permission(p_company_id, 'crm.contact.create');
  v_hash := encode(digest(jsonb_build_object('full_name',trim(p_full_name),'email',nullif(trim(p_email),''),'phone',nullif(trim(p_phone),''),'job_title',nullif(trim(p_job_title),''),'preferred_channel',p_preferred_channel)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.contact.create',p_idempotency_key,v_hash)
  ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts
   WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.contact.create' AND idempotency_key=p_idempotency_key
   FOR UPDATE;
  IF v_existing.payload_sha256 <> v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;

  INSERT INTO public.crm_contacts(company_id,full_name,email,phone,job_title,preferred_channel,created_by,updated_by)
  VALUES(p_company_id,trim(p_full_name),nullif(trim(p_email),''),nullif(trim(p_phone),''),nullif(trim(p_job_title),''),p_preferred_channel,v_actor,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id
   WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.contact.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'contact',v_id,'crm.contact.created',v_actor,v_command,
    jsonb_build_object('full_name',trim(p_full_name),'email_present',p_email IS NOT NULL,'phone_present',p_phone IS NOT NULL));
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_crm_link_contact(
  p_company_id uuid,
  p_idempotency_key text,
  p_account_id uuid,
  p_contact_id uuid,
  p_relationship_role text DEFAULT NULL,
  p_is_primary boolean DEFAULT false
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_actor uuid;
  v_id uuid;
  v_command uuid := gen_random_uuid();
  v_hash text;
BEGIN
  v_actor := public.palma_crm_assert_permission(p_company_id, 'crm.relationship.manage');
  v_hash := encode(digest(jsonb_build_object('account_id',p_account_id,'contact_id',p_contact_id,'relationship_role',p_relationship_role,'is_primary',p_is_primary)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.relationship.manage',p_idempotency_key,v_hash)
  ON CONFLICT DO NOTHING;
  PERFORM 1 FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.relationship.manage' AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF EXISTS (SELECT 1 FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.relationship.manage' AND idempotency_key=p_idempotency_key AND payload_sha256<>v_hash) THEN
    RAISE EXCEPTION 'Idempotency key reused with different payload';
  END IF;
  SELECT result_id INTO v_id FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.relationship.manage' AND idempotency_key=p_idempotency_key;
  IF v_id IS NOT NULL THEN RETURN v_id; END IF;

  INSERT INTO public.crm_account_contacts(company_id,account_id,contact_id,relationship_role,is_primary,created_by)
  VALUES(p_company_id,p_account_id,p_contact_id,nullif(trim(p_relationship_role),''),p_is_primary,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.relationship.manage' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'account',p_account_id,'crm.contact.linked',v_actor,v_command,jsonb_build_object('contact_id',p_contact_id,'relationship_role',p_relationship_role,'is_primary',p_is_primary));
  RETURN v_id;
END;
$$;

-- Read policies require explicit grants too; no membership-role fallback.
ALTER TABLE public.crm_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_account_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_duplicate_candidates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_command_receipts ENABLE ROW LEVEL SECURITY;

CREATE POLICY crm_accounts_read ON public.crm_accounts FOR SELECT TO authenticated
USING (company_id IN (SELECT company_id FROM public.company_memberships WHERE user_id=auth.uid() AND active)
  AND EXISTS (SELECT 1 FROM public.palma_permission_grants g
    JOIN public.company_memberships m ON m.company_id=g.company_id AND m.user_id=auth.uid() AND m.active
    WHERE g.company_id=crm_accounts.company_id AND g.permission_id='crm.account.read'
      AND (g.valid_from IS NULL OR g.valid_from<=now()) AND (g.valid_until IS NULL OR g.valid_until>now())
      AND ((g.subject_type='user' AND g.subject_user_id=auth.uid()) OR (g.subject_type='role' AND g.subject_role=m.role))
      AND g.effect='allow' AND NOT EXISTS(SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=g.grant_id) AND NOT EXISTS (SELECT 1 FROM public.palma_permission_grants d
        WHERE d.company_id=g.company_id AND d.permission_id=g.permission_id AND d.effect='deny'
          AND ((d.subject_type='user' AND d.subject_user_id=auth.uid()) OR (d.subject_type='role' AND d.subject_role=m.role))
          AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=d.grant_id AND r.company_id=d.company_id)));
CREATE POLICY crm_contacts_read ON public.crm_contacts FOR SELECT TO authenticated
USING (company_id IN (SELECT company_id FROM public.company_memberships WHERE user_id=auth.uid() AND active)
  AND EXISTS (SELECT 1 FROM public.palma_permission_grants g
    JOIN public.company_memberships m ON m.company_id=g.company_id AND m.user_id=auth.uid() AND m.active
    WHERE g.company_id=crm_contacts.company_id AND g.permission_id='crm.contact.read'
      AND (g.valid_from IS NULL OR g.valid_from<=now()) AND (g.valid_until IS NULL OR g.valid_until>now())
      AND ((g.subject_type='user' AND g.subject_user_id=auth.uid()) OR (g.subject_type='role' AND g.subject_role=m.role))
      AND g.effect='allow' AND NOT EXISTS(SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=g.grant_id)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_grants d
        WHERE d.company_id=g.company_id AND d.permission_id=g.permission_id AND d.effect='deny'
          AND ((d.subject_type='user' AND d.subject_user_id=auth.uid()) OR (d.subject_type='role' AND d.subject_role=m.role))
          AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=d.grant_id AND r.company_id=d.company_id)));
CREATE POLICY crm_account_contacts_read ON public.crm_account_contacts FOR SELECT TO authenticated
USING (
  company_id IN (SELECT company_id FROM public.company_memberships WHERE user_id=auth.uid() AND active)
  AND EXISTS (
    SELECT 1 FROM public.palma_permission_grants g
    JOIN public.company_memberships m ON m.company_id=g.company_id AND m.user_id=auth.uid() AND m.active
    WHERE g.company_id=crm_account_contacts.company_id
      AND g.permission_id='crm.relationship.read'
      AND ((g.subject_type='user' AND g.subject_user_id=auth.uid()) OR (g.subject_type='role' AND g.subject_role=m.role))
      AND (g.valid_from IS NULL OR g.valid_from<=now()) AND (g.valid_until IS NULL OR g.valid_until>now())
      AND g.effect='allow'
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=g.grant_id AND r.company_id=g.company_id)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_grants d
        WHERE d.company_id=g.company_id AND d.permission_id=g.permission_id AND d.effect='deny'
          AND ((d.subject_type='user' AND d.subject_user_id=auth.uid()) OR (d.subject_type='role' AND d.subject_role=m.role))
          AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=d.grant_id AND r.company_id=d.company_id))
  )
);
CREATE POLICY crm_audit_read ON public.crm_audit_events FOR SELECT TO authenticated
USING (company_id IN (SELECT company_id FROM public.company_memberships WHERE user_id=auth.uid() AND active)
  AND EXISTS (SELECT 1 FROM public.palma_permission_grants g
    JOIN public.company_memberships m ON m.company_id=g.company_id AND m.user_id=auth.uid() AND m.active
    WHERE g.company_id=crm_audit_events.company_id AND g.permission_id='audit.events.read'
      AND ((g.subject_type='user' AND g.subject_user_id=auth.uid()) OR (g.subject_type='role' AND g.subject_role=m.role))
      AND g.effect='allow' AND NOT EXISTS(SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=g.grant_id)
      AND NOT EXISTS (SELECT 1 FROM public.palma_permission_grants d
        WHERE d.company_id=g.company_id AND d.permission_id=g.permission_id AND d.effect='deny'
          AND ((d.subject_type='user' AND d.subject_user_id=auth.uid()) OR (d.subject_type='role' AND d.subject_role=m.role))
          AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id=d.grant_id AND r.company_id=d.company_id)));
-- No browser-side INSERT/UPDATE/DELETE policies are created.
REVOKE ALL ON public.crm_accounts, public.crm_contacts, public.crm_account_contacts,
  public.crm_duplicate_candidates, public.crm_audit_events, public.crm_command_receipts FROM anon, authenticated;
GRANT SELECT ON public.crm_accounts, public.crm_contacts, public.crm_account_contacts, public.crm_audit_events TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_account(uuid,text,text,text,text,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_contact(uuid,text,text,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_link_contact(uuid,text,uuid,uuid,text,boolean) TO authenticated;
REVOKE ALL ON FUNCTION public.palma_crm_assert_permission(uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_crm_create_account(uuid,text,text,text,text,uuid,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.palma_crm_create_contact(uuid,text,text,text,text,text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.palma_crm_link_contact(uuid,text,uuid,uuid,text,boolean) FROM PUBLIC, anon;

CREATE OR REPLACE FUNCTION public.palma_crm_reject_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog','public' AS $$
BEGIN RAISE EXCEPTION 'CRM audit history is append-only'; END; $$;
CREATE TRIGGER crm_audit_events_immutable BEFORE UPDATE OR DELETE ON public.crm_audit_events
FOR EACH ROW EXECUTE FUNCTION public.palma_crm_reject_mutation();

COMMIT;
