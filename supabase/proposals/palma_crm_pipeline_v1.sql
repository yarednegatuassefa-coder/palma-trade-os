-- PALMA CRM lead, opportunity and activity foundation v1.
-- PROPOSAL ONLY: apply only after palma_crm_customer_360_v1.sql in disposable PostgreSQL.
-- Does not create Commerce quotations/orders or Finance records.
BEGIN;

ALTER TABLE public.crm_duplicate_candidates
  DROP CONSTRAINT IF EXISTS crm_duplicate_candidates_left_record_type_check,
  DROP CONSTRAINT IF EXISTS crm_duplicate_candidates_right_record_type_check;
ALTER TABLE public.crm_duplicate_candidates
  ADD CONSTRAINT crm_duplicate_candidates_left_record_type_check
    CHECK (left_record_type IN ('account','contact','lead')),
  ADD CONSTRAINT crm_duplicate_candidates_right_record_type_check
    CHECK (right_record_type IN ('account','contact','lead'));

CREATE TABLE public.crm_pipelines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 2 AND 120),
  is_default boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, company_id)
);
CREATE UNIQUE INDEX crm_one_default_pipeline_per_company
  ON public.crm_pipelines(company_id) WHERE is_default AND active;

CREATE TABLE public.crm_pipeline_stages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  pipeline_id uuid NOT NULL,
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 2 AND 80),
  stage_order integer NOT NULL CHECK (stage_order > 0),
  probability numeric(5,2) NOT NULL DEFAULT 0 CHECK (probability BETWEEN 0 AND 100),
  forecast_category text NOT NULL DEFAULT 'pipeline'
    CHECK (forecast_category IN ('pipeline','best_case','commit','closed')),
  is_terminal boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, company_id),
  UNIQUE (pipeline_id, stage_order),
  FOREIGN KEY (pipeline_id, company_id) REFERENCES public.crm_pipelines(id, company_id)
);

CREATE TABLE public.crm_leads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  account_id uuid,
  contact_id uuid,
  full_name text NOT NULL CHECK (length(trim(full_name)) BETWEEN 2 AND 240),
  organisation_name text,
  email text,
  email_normalized text GENERATED ALWAYS AS (nullif(lower(trim(email)), '')) STORED,
  phone text,
  phone_normalized text GENERATED ALWAYS AS (nullif(regexp_replace(phone, '[^0-9+]', '', 'g'), '')) STORED,
  source text NOT NULL DEFAULT 'manual' CHECK (source IN ('manual','web_form','referral','event','import','integration')),
  status text NOT NULL DEFAULT 'new' CHECK (status IN ('new','working','qualified','disqualified','converted')),
  qualification_notes text,
  disposition_reason text,
  owner_user_id uuid REFERENCES auth.users(id),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  qualified_at timestamptz,
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  UNIQUE (id, company_id),
  FOREIGN KEY (account_id, company_id) REFERENCES public.crm_accounts(id, company_id),
  FOREIGN KEY (contact_id, company_id) REFERENCES public.crm_contacts(id, company_id),
  CHECK ((status = 'qualified' AND qualified_at IS NOT NULL) OR status <> 'qualified')
);

CREATE TABLE public.crm_opportunities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  pipeline_id uuid NOT NULL,
  stage_id uuid NOT NULL,
  account_id uuid NOT NULL,
  primary_contact_id uuid,
  lead_id uuid,
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 240),
  description text,
  expected_value numeric(18,2) NOT NULL CHECK (expected_value >= 0),
  currency char(3) NOT NULL,
  probability numeric(5,2) NOT NULL DEFAULT 0 CHECK (probability BETWEEN 0 AND 100),
  target_close_date date,
  forecast_category text NOT NULL DEFAULT 'pipeline'
    CHECK (forecast_category IN ('pipeline','best_case','commit','closed')),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','won','lost')),
  loss_reason text,
  owner_user_id uuid REFERENCES auth.users(id),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  UNIQUE (id, company_id),
  FOREIGN KEY (pipeline_id, company_id) REFERENCES public.crm_pipelines(id, company_id),
  FOREIGN KEY (stage_id, company_id) REFERENCES public.crm_pipeline_stages(id, company_id),
  FOREIGN KEY (account_id, company_id) REFERENCES public.crm_accounts(id, company_id),
  FOREIGN KEY (primary_contact_id, company_id) REFERENCES public.crm_contacts(id, company_id),
  FOREIGN KEY (lead_id, company_id) REFERENCES public.crm_leads(id, company_id),
  CHECK ((status = 'lost' AND nullif(trim(loss_reason), '') IS NOT NULL) OR status <> 'lost')
);

CREATE TABLE public.crm_opportunity_stage_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  opportunity_id uuid NOT NULL,
  from_stage_id uuid,
  to_stage_id uuid NOT NULL,
  from_status text,
  to_status text NOT NULL,
  reason text,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (opportunity_id, company_id) REFERENCES public.crm_opportunities(id, company_id),
  FOREIGN KEY (from_stage_id, company_id) REFERENCES public.crm_pipeline_stages(id, company_id),
  FOREIGN KEY (to_stage_id, company_id) REFERENCES public.crm_pipeline_stages(id, company_id)
);

CREATE TABLE public.crm_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  activity_type text NOT NULL CHECK (activity_type IN ('call','meeting','email','message','task','note')),
  subject text NOT NULL CHECK (length(trim(subject)) BETWEEN 2 AND 240),
  body text,
  account_id uuid,
  contact_id uuid,
  lead_id uuid,
  opportunity_id uuid,
  owner_user_id uuid REFERENCES auth.users(id),
  due_at timestamptz,
  completed_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (account_id, company_id) REFERENCES public.crm_accounts(id, company_id),
  FOREIGN KEY (contact_id, company_id) REFERENCES public.crm_contacts(id, company_id),
  FOREIGN KEY (lead_id, company_id) REFERENCES public.crm_leads(id, company_id),
  FOREIGN KEY (opportunity_id, company_id) REFERENCES public.crm_opportunities(id, company_id),
  CHECK (num_nonnulls(account_id,contact_id,lead_id,opportunity_id) > 0)
);

CREATE INDEX crm_leads_company_status_idx ON public.crm_leads(company_id,status,created_at DESC);
CREATE INDEX crm_leads_company_email_idx ON public.crm_leads(company_id,email_normalized) WHERE email_normalized IS NOT NULL;
CREATE INDEX crm_opportunities_company_pipeline_idx ON public.crm_opportunities(company_id,pipeline_id,stage_id,status);
CREATE INDEX crm_activities_company_due_idx ON public.crm_activities(company_id,due_at) WHERE completed_at IS NULL;
CREATE INDEX crm_opportunity_stage_events_idx ON public.crm_opportunity_stage_events(company_id,opportunity_id,occurred_at DESC);

-- RLS helper is read-only and returns false for missing/denied permission.
CREATE OR REPLACE FUNCTION public.palma_crm_can_read(p_company_id uuid, p_permission_id text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog','public'
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.company_memberships m
      WHERE m.company_id=p_company_id AND m.user_id=auth.uid() AND m.active)
    AND EXISTS (
      SELECT 1 FROM public.palma_permission_grants g
      JOIN public.company_memberships m ON m.company_id=g.company_id AND m.user_id=auth.uid() AND m.active
      WHERE g.company_id=p_company_id AND g.permission_id=p_permission_id AND g.effect='allow'
        AND (g.valid_from IS NULL OR g.valid_from<=now())
        AND (g.valid_until IS NULL OR g.valid_until>now())
        AND ((g.subject_type='user' AND g.subject_user_id=auth.uid())
          OR (g.subject_type='role' AND g.subject_role=m.role))
        AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r
          WHERE r.grant_id=g.grant_id AND r.company_id=g.company_id)
        AND NOT EXISTS (SELECT 1 FROM public.palma_permission_grants d
          WHERE d.company_id=g.company_id AND d.permission_id=g.permission_id AND d.effect='deny'
            AND ((d.subject_type='user' AND d.subject_user_id=auth.uid())
              OR (d.subject_type='role' AND d.subject_role=m.role))
            AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r
              WHERE r.grant_id=d.grant_id AND r.company_id=d.company_id))
    );
$$;
GRANT EXECUTE ON FUNCTION public.palma_crm_can_read(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.palma_crm_can_read(uuid,text) FROM PUBLIC, anon;

ALTER TABLE public.crm_pipelines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_pipeline_stages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_leads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_opportunities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_opportunity_stage_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_activities ENABLE ROW LEVEL SECURITY;

CREATE POLICY crm_pipelines_read ON public.crm_pipelines FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.pipeline.read'));
CREATE POLICY crm_pipeline_stages_read ON public.crm_pipeline_stages FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.pipeline.read'));
CREATE POLICY crm_leads_read ON public.crm_leads FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.lead.read'));
CREATE POLICY crm_opportunities_read ON public.crm_opportunities FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.opportunity.read'));
CREATE POLICY crm_opportunity_stage_events_read ON public.crm_opportunity_stage_events FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.opportunity.read'));
CREATE POLICY crm_activities_read ON public.crm_activities FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.activity.read'));

REVOKE ALL ON public.crm_pipelines,public.crm_pipeline_stages,public.crm_leads,
  public.crm_opportunities,public.crm_opportunity_stage_events,public.crm_activities FROM anon,authenticated;
GRANT SELECT ON public.crm_pipelines,public.crm_pipeline_stages,public.crm_leads,
  public.crm_opportunities,public.crm_opportunity_stage_events,public.crm_activities TO authenticated;

CREATE OR REPLACE FUNCTION public.palma_crm_create_lead(
  p_company_id uuid,p_idempotency_key text,p_full_name text,
  p_organisation_name text DEFAULT NULL,p_email text DEFAULT NULL,p_phone text DEFAULT NULL,
  p_source text DEFAULT 'manual',p_owner_user_id uuid DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid; v_id uuid; v_hash text; v_existing public.crm_command_receipts%ROWTYPE; v_command uuid:=gen_random_uuid();
BEGIN
  v_actor:=public.palma_crm_assert_permission(p_company_id,'crm.lead.create');
  v_hash:=encode(extensions.digest(jsonb_build_object('full_name',trim(p_full_name),'organisation_name',nullif(trim(p_organisation_name),''),'email',nullif(trim(p_email),''),'phone',nullif(trim(p_phone),''),'source',p_source,'owner_user_id',p_owner_user_id)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.lead.create',p_idempotency_key,v_hash) ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.lead.create' AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF v_existing.payload_sha256<>v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;
  IF p_owner_user_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.company_memberships WHERE company_id=p_company_id AND user_id=p_owner_user_id AND active) THEN RAISE EXCEPTION 'Lead owner must be an active company member'; END IF;
  INSERT INTO public.crm_leads(company_id,full_name,organisation_name,email,phone,source,owner_user_id,created_by)
  VALUES(p_company_id,trim(p_full_name),nullif(trim(p_organisation_name),''),nullif(trim(p_email),''),nullif(trim(p_phone),''),p_source,p_owner_user_id,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.lead.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'lead',v_id,'crm.lead.created',v_actor,v_command,jsonb_build_object('source',p_source,'email_present',p_email IS NOT NULL,'phone_present',p_phone IS NOT NULL));
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.palma_crm_qualify_lead(
  p_company_id uuid,p_lead_id uuid,p_expected_version integer,p_qualification_notes text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid:=public.palma_crm_assert_permission(p_company_id,'crm.lead.qualify'); v_rows integer; v_command uuid:=gen_random_uuid();
BEGIN
  UPDATE public.crm_leads SET status='qualified',qualified_at=now(),qualification_notes=nullif(trim(p_qualification_notes),''),updated_at=now(),version=version+1
   WHERE id=p_lead_id AND company_id=p_company_id AND version=p_expected_version AND status IN ('new','working');
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  IF v_rows<>1 THEN RAISE EXCEPTION 'Lead changed or is not eligible for qualification'; END IF;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'lead',p_lead_id,'crm.lead.qualified',v_actor,v_command,jsonb_build_object('qualification_notes',p_qualification_notes,'expected_version',p_expected_version));
END; $$;

CREATE OR REPLACE FUNCTION public.palma_crm_create_opportunity(
  p_company_id uuid,p_idempotency_key text,p_pipeline_id uuid,p_stage_id uuid,
  p_account_id uuid,p_title text,p_expected_value numeric,p_currency text,
  p_primary_contact_id uuid DEFAULT NULL,p_lead_id uuid DEFAULT NULL,
  p_target_close_date date DEFAULT NULL,p_owner_user_id uuid DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid; v_id uuid; v_hash text; v_existing public.crm_command_receipts%ROWTYPE; v_command uuid:=gen_random_uuid(); v_probability numeric; v_forecast text;
BEGIN
  v_actor:=public.palma_crm_assert_permission(p_company_id,'crm.opportunity.create');
  v_hash:=encode(extensions.digest(jsonb_build_object('pipeline_id',p_pipeline_id,'stage_id',p_stage_id,'account_id',p_account_id,'title',trim(p_title),'expected_value',p_expected_value,'currency',upper(p_currency),'primary_contact_id',p_primary_contact_id,'lead_id',p_lead_id,'target_close_date',p_target_close_date,'owner_user_id',p_owner_user_id)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.opportunity.create',p_idempotency_key,v_hash) ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.opportunity.create' AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF v_existing.payload_sha256<>v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;
  IF p_owner_user_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.company_memberships WHERE company_id=p_company_id AND user_id=p_owner_user_id AND active) THEN RAISE EXCEPTION 'Opportunity owner must be an active company member'; END IF;
  SELECT probability,forecast_category INTO v_probability,v_forecast FROM public.crm_pipeline_stages
   WHERE id=p_stage_id AND pipeline_id=p_pipeline_id AND company_id=p_company_id AND active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Selected stage is not active in the selected company pipeline'; END IF;
  INSERT INTO public.crm_opportunities(company_id,pipeline_id,stage_id,account_id,primary_contact_id,lead_id,title,expected_value,currency,probability,forecast_category,target_close_date,owner_user_id,created_by)
  VALUES(p_company_id,p_pipeline_id,p_stage_id,p_account_id,p_primary_contact_id,p_lead_id,trim(p_title),p_expected_value,upper(p_currency),v_probability,v_forecast,p_target_close_date,p_owner_user_id,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.opportunity.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_opportunity_stage_events(company_id,opportunity_id,from_stage_id,to_stage_id,from_status,to_status,reason,actor_id)
  VALUES(p_company_id,v_id,NULL,p_stage_id,NULL,'open','Opportunity created',v_actor);
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'opportunity',v_id,'crm.opportunity.created',v_actor,v_command,jsonb_build_object('pipeline_id',p_pipeline_id,'stage_id',p_stage_id,'account_id',p_account_id,'expected_value',p_expected_value,'currency',upper(p_currency)));
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.palma_crm_create_activity(
  p_company_id uuid,p_idempotency_key text,p_activity_type text,p_subject text,
  p_account_id uuid DEFAULT NULL,p_contact_id uuid DEFAULT NULL,p_lead_id uuid DEFAULT NULL,
  p_opportunity_id uuid DEFAULT NULL,p_body text DEFAULT NULL,p_due_at timestamptz DEFAULT NULL,
  p_owner_user_id uuid DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid; v_id uuid; v_hash text; v_existing public.crm_command_receipts%ROWTYPE; v_command uuid:=gen_random_uuid();
BEGIN
  v_actor:=public.palma_crm_assert_permission(p_company_id,'crm.activity.create');
  v_hash:=encode(extensions.digest(jsonb_build_object('activity_type',p_activity_type,'subject',trim(p_subject),'account_id',p_account_id,'contact_id',p_contact_id,'lead_id',p_lead_id,'opportunity_id',p_opportunity_id,'body',p_body,'due_at',p_due_at,'owner_user_id',p_owner_user_id)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.activity.create',p_idempotency_key,v_hash) ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.activity.create' AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF v_existing.payload_sha256<>v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;
  IF p_owner_user_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.company_memberships WHERE company_id=p_company_id AND user_id=p_owner_user_id AND active) THEN RAISE EXCEPTION 'Activity owner must be an active company member'; END IF;
  INSERT INTO public.crm_activities(company_id,activity_type,subject,body,account_id,contact_id,lead_id,opportunity_id,due_at,owner_user_id,created_by)
  VALUES(p_company_id,p_activity_type,trim(p_subject),p_body,p_account_id,p_contact_id,p_lead_id,p_opportunity_id,p_due_at,p_owner_user_id,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.activity.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'activity',v_id,'crm.activity.created',v_actor,v_command,jsonb_build_object('activity_type',p_activity_type,'subject',trim(p_subject)));
  RETURN v_id;
END; $$;

REVOKE ALL ON FUNCTION public.palma_crm_create_lead(uuid,text,text,text,text,text,text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.palma_crm_qualify_lead(uuid,uuid,integer,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.palma_crm_create_opportunity(uuid,text,uuid,uuid,uuid,text,numeric,text,uuid,uuid,date,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.palma_crm_create_activity(uuid,text,text,text,uuid,uuid,uuid,uuid,text,timestamptz,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_lead(uuid,text,text,text,text,text,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_qualify_lead(uuid,uuid,integer,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_opportunity(uuid,text,uuid,uuid,uuid,text,numeric,text,uuid,uuid,date,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_activity(uuid,text,text,text,uuid,uuid,uuid,uuid,text,timestamptz,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.palma_crm_reject_pipeline_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog','public' AS $$
BEGIN RAISE EXCEPTION 'CRM opportunity stage history is append-only'; END; $$;
CREATE TRIGGER crm_opportunity_stage_events_immutable
BEFORE UPDATE OR DELETE ON public.crm_opportunity_stage_events
FOR EACH ROW EXECUTE FUNCTION public.palma_crm_reject_pipeline_history_mutation();
REVOKE ALL ON FUNCTION public.palma_crm_reject_pipeline_history_mutation() FROM PUBLIC,anon,authenticated;

COMMIT;
