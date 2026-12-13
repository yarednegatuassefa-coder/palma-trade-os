-- PALMA CRM service, consent and marketing foundation v1.
-- PROPOSAL ONLY: apply only after customer 360 and pipeline proposals in disposable PostgreSQL.
-- No consent write command or campaign-send command is exposed in this phase.
BEGIN;

CREATE TABLE public.crm_cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  case_number text NOT NULL,
  account_id uuid,
  contact_id uuid,
  commerce_order_reference text,
  finance_invoice_reference text,
  subject text NOT NULL CHECK (length(trim(subject)) BETWEEN 2 AND 240),
  description text,
  category text NOT NULL DEFAULT 'general',
  priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','urgent')),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','waiting_customer','resolved','closed')),
  owner_user_id uuid REFERENCES auth.users(id),
  sla_due_at timestamptz,
  resolution_code text,
  resolution_note text,
  resolved_by uuid REFERENCES auth.users(id),
  resolved_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  UNIQUE (id,company_id),
  UNIQUE (company_id,case_number),
  FOREIGN KEY (account_id,company_id) REFERENCES public.crm_accounts(id,company_id),
  FOREIGN KEY (contact_id,company_id) REFERENCES public.crm_contacts(id,company_id),
  CHECK ((status IN ('resolved','closed') AND resolved_by IS NOT NULL AND resolved_at IS NOT NULL AND nullif(trim(resolution_code),'') IS NOT NULL)
      OR (status NOT IN ('resolved','closed') AND resolved_by IS NULL AND resolved_at IS NULL))
);

CREATE TABLE public.crm_case_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  case_id uuid NOT NULL,
  event_type text NOT NULL,
  from_status text,
  to_status text,
  reason text,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (case_id,company_id) REFERENCES public.crm_cases(id,company_id)
);

CREATE TABLE public.crm_consent_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  contact_id uuid NOT NULL,
  purpose text NOT NULL CHECK (length(trim(purpose)) BETWEEN 2 AND 160),
  channel text NOT NULL CHECK (channel IN ('email','phone','sms','whatsapp','post','all')),
  action text NOT NULL CHECK (action IN ('granted','withdrawn','restricted')),
  lawful_basis text NOT NULL,
  jurisdiction text NOT NULL,
  policy_version text NOT NULL,
  evidence_source text NOT NULL,
  evidence_reference text,
  recorded_by uuid NOT NULL REFERENCES auth.users(id),
  recorded_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id,company_id),
  FOREIGN KEY (contact_id,company_id) REFERENCES public.crm_contacts(id,company_id),
  CHECK (length(trim(lawful_basis))>0 AND length(trim(jurisdiction))>0 AND length(trim(policy_version))>0 AND length(trim(evidence_source))>0)
);
CREATE INDEX crm_consent_current_lookup_idx
  ON public.crm_consent_records(company_id,contact_id,purpose,channel,recorded_at DESC);

CREATE TABLE public.crm_campaigns (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 2 AND 200),
  purpose text NOT NULL CHECK (length(trim(purpose)) BETWEEN 2 AND 500),
  channels text[] NOT NULL CHECK (cardinality(channels)>0 AND channels <@ ARRAY['email','sms','whatsapp','phone']::text[]),
  audience_filter jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(audience_filter)='object'),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','ready_for_review','paused','archived')),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id,company_id)
);

CREATE TABLE public.crm_campaign_audience (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  campaign_id uuid NOT NULL,
  contact_id uuid NOT NULL,
  consent_record_id uuid,
  eligibility_status text NOT NULL DEFAULT 'pending_review'
    CHECK (eligibility_status IN ('pending_review','eligible','suppressed','excluded')),
  evaluated_at timestamptz,
  FOREIGN KEY (campaign_id,company_id) REFERENCES public.crm_campaigns(id,company_id),
  FOREIGN KEY (contact_id,company_id) REFERENCES public.crm_contacts(id,company_id),
  FOREIGN KEY (consent_record_id,company_id) REFERENCES public.crm_consent_records(id,company_id),
  UNIQUE (company_id,campaign_id,contact_id)
);

CREATE INDEX crm_cases_company_status_idx ON public.crm_cases(company_id,status,priority,created_at DESC);
CREATE INDEX crm_cases_company_sla_idx ON public.crm_cases(company_id,sla_due_at) WHERE status NOT IN ('resolved','closed');

ALTER TABLE public.crm_cases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_case_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_consent_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_campaigns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_campaign_audience ENABLE ROW LEVEL SECURITY;

CREATE POLICY crm_cases_read ON public.crm_cases FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.case.read'));
CREATE POLICY crm_case_events_read ON public.crm_case_events FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.case.read'));
CREATE POLICY crm_consent_read ON public.crm_consent_records FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.consent.read'));
CREATE POLICY crm_campaigns_read ON public.crm_campaigns FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.campaign.read'));
CREATE POLICY crm_campaign_audience_read ON public.crm_campaign_audience FOR SELECT TO authenticated
USING (public.palma_crm_can_read(company_id,'crm.campaign.read'));

REVOKE ALL ON public.crm_cases,public.crm_case_events,public.crm_consent_records,
  public.crm_campaigns,public.crm_campaign_audience FROM anon,authenticated;
GRANT SELECT ON public.crm_cases,public.crm_case_events,public.crm_consent_records,
  public.crm_campaigns,public.crm_campaign_audience TO authenticated;

CREATE OR REPLACE FUNCTION public.palma_crm_create_case(
  p_company_id uuid,p_idempotency_key text,p_case_number text,p_subject text,
  p_account_id uuid DEFAULT NULL,p_contact_id uuid DEFAULT NULL,
  p_description text DEFAULT NULL,p_category text DEFAULT 'general',
  p_priority text DEFAULT 'normal',p_owner_user_id uuid DEFAULT NULL,
  p_sla_due_at timestamptz DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid; v_id uuid; v_hash text; v_existing public.crm_command_receipts%ROWTYPE; v_command uuid:=gen_random_uuid();
BEGIN
  v_actor:=public.palma_crm_assert_permission(p_company_id,'crm.case.create');
  v_hash:=encode(extensions.digest(jsonb_build_object('case_number',trim(p_case_number),'subject',trim(p_subject),'account_id',p_account_id,'contact_id',p_contact_id,'description',p_description,'category',p_category,'priority',p_priority,'owner_user_id',p_owner_user_id,'sla_due_at',p_sla_due_at)::text,'sha256'),'hex');
  INSERT INTO public.crm_command_receipts(company_id,actor_id,command_name,idempotency_key,payload_sha256)
  VALUES(p_company_id,v_actor,'crm.case.create',p_idempotency_key,v_hash) ON CONFLICT DO NOTHING;
  SELECT * INTO v_existing FROM public.crm_command_receipts WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.case.create' AND idempotency_key=p_idempotency_key FOR UPDATE;
  IF v_existing.payload_sha256<>v_hash THEN RAISE EXCEPTION 'Idempotency key reused with different payload'; END IF;
  IF v_existing.result_id IS NOT NULL THEN RETURN v_existing.result_id; END IF;
  IF p_owner_user_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.company_memberships WHERE company_id=p_company_id AND user_id=p_owner_user_id AND active) THEN RAISE EXCEPTION 'Case owner must be an active company member'; END IF;
  INSERT INTO public.crm_cases(company_id,case_number,account_id,contact_id,subject,description,category,priority,owner_user_id,sla_due_at,created_by)
  VALUES(p_company_id,trim(p_case_number),p_account_id,p_contact_id,trim(p_subject),p_description,p_category,p_priority,p_owner_user_id,p_sla_due_at,v_actor)
  RETURNING id INTO v_id;
  UPDATE public.crm_command_receipts SET result_id=v_id WHERE company_id=p_company_id AND actor_id=v_actor AND command_name='crm.case.create' AND idempotency_key=p_idempotency_key;
  INSERT INTO public.crm_case_events(company_id,case_id,event_type,to_status,reason,actor_id)
  VALUES(p_company_id,v_id,'case_opened','open','Case created',v_actor);
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'case',v_id,'crm.case.created',v_actor,v_command,jsonb_build_object('case_number',trim(p_case_number),'priority',p_priority));
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.palma_crm_resolve_case(
  p_company_id uuid,p_case_id uuid,p_expected_version integer,
  p_resolution_code text,p_resolution_note text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog','public'
AS $$
DECLARE v_actor uuid:=public.palma_crm_assert_permission(p_company_id,'crm.case.resolve'); v_old_status text; v_rows integer; v_command uuid:=gen_random_uuid();
BEGIN
  IF nullif(trim(p_resolution_code),'') IS NULL THEN RAISE EXCEPTION 'Resolution code is required'; END IF;
  SELECT status INTO v_old_status FROM public.crm_cases WHERE id=p_case_id AND company_id=p_company_id FOR UPDATE;
  IF v_old_status IS NULL OR v_old_status IN ('resolved','closed') THEN RAISE EXCEPTION 'Case is not eligible for resolution'; END IF;
  UPDATE public.crm_cases SET status='resolved',resolution_code=trim(p_resolution_code),resolution_note=nullif(trim(p_resolution_note),''),resolved_by=v_actor,resolved_at=now(),updated_at=now(),version=version+1
   WHERE id=p_case_id AND company_id=p_company_id AND version=p_expected_version;
  GET DIAGNOSTICS v_rows=ROW_COUNT;
  IF v_rows<>1 THEN RAISE EXCEPTION 'Case changed; refresh before resolving'; END IF;
  INSERT INTO public.crm_case_events(company_id,case_id,event_type,from_status,to_status,reason,actor_id)
  VALUES(p_company_id,p_case_id,'case_resolved',v_old_status,'resolved',trim(p_resolution_code),v_actor);
  INSERT INTO public.crm_audit_events(company_id,aggregate_type,aggregate_id,event_type,actor_id,command_id,payload)
  VALUES(p_company_id,'case',p_case_id,'crm.case.resolved',v_actor,v_command,jsonb_build_object('resolution_code',trim(p_resolution_code),'expected_version',p_expected_version));
END; $$;

REVOKE ALL ON FUNCTION public.palma_crm_create_case(uuid,text,text,text,uuid,uuid,text,text,text,uuid,timestamptz) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.palma_crm_resolve_case(uuid,uuid,integer,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.palma_crm_create_case(uuid,text,text,text,uuid,uuid,text,text,text,uuid,timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_crm_resolve_case(uuid,uuid,integer,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.palma_crm_reject_consent_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog','public' AS $$
BEGIN RAISE EXCEPTION 'CRM consent records are append-only; record a new withdrawal or preference event'; END; $$;
CREATE TRIGGER crm_consent_records_immutable BEFORE UPDATE OR DELETE ON public.crm_consent_records
FOR EACH ROW EXECUTE FUNCTION public.palma_crm_reject_consent_mutation();
CREATE TRIGGER crm_case_events_immutable BEFORE UPDATE OR DELETE ON public.crm_case_events
FOR EACH ROW EXECUTE FUNCTION public.palma_crm_reject_consent_mutation();
REVOKE ALL ON FUNCTION public.palma_crm_reject_consent_mutation() FROM PUBLIC,anon,authenticated;

COMMIT;
