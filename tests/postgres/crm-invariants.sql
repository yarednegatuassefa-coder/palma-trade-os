-- CRM command, tenant, permission and audit invariants.
-- Disposable PostgreSQL only. Run after all three CRM proposal files.
INSERT INTO public.palma_company_policy_versions(company_id,policy_version,updated_by)
VALUES('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',1,'10000000-0000-4000-8000-000000000001')
ON CONFLICT (company_id) DO NOTHING;

INSERT INTO public.palma_permission_grants
(company_id,subject_type,subject_role,permission_id,effect,grant_version,created_by)
SELECT 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','role','founder_a',permission_id,'allow',1,
       '10000000-0000-4000-8000-000000000001'
FROM public.palma_permission_catalog
WHERE permission_id IN (
  'crm.account.read','crm.account.create','crm.contact.read','crm.contact.create',
  'crm.relationship.read','crm.relationship.manage','audit.events.read',
  'crm.lead.read','crm.lead.create','crm.lead.qualify',
  'crm.pipeline.read','crm.opportunity.read','crm.opportunity.create',
  'crm.activity.read','crm.activity.create',
  'crm.case.read','crm.case.create','crm.case.resolve',
  'crm.consent.read','crm.campaign.read'
);

INSERT INTO public.crm_pipelines(company_id,name,is_default,created_by)
VALUES('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Enterprise Sales',true,'10000000-0000-4000-8000-000000000001');
INSERT INTO public.crm_pipeline_stages(company_id,pipeline_id,name,stage_order,probability,forecast_category)
SELECT 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',id,'Discovery',1,20,'pipeline'
FROM public.crm_pipelines WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' AND name='Enterprise Sales';

DO $crm$
DECLARE
  v_account uuid;
  v_contact uuid;
  v_link uuid;
  v_lead uuid;
  v_pipeline uuid;
  v_stage uuid;
  v_opportunity uuid;
  v_activity uuid;
  v_case uuid;
  v_replay uuid;
  v_count integer;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);

  v_account:=public.palma_crm_create_account(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-account-idem-0001',
    'organization','Acme Customer','Acme Customer PLC',NULL,'manual'
  );
  v_replay:=public.palma_crm_create_account(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-account-idem-0001',
    'organization','Acme Customer','Acme Customer PLC',NULL,'manual'
  );
  IF v_account<>v_replay THEN RAISE EXCEPTION 'Account command idempotency failed'; END IF;

  BEGIN
    PERFORM public.palma_crm_create_account(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-account-idem-0001',
      'organization','Different Customer','Different PLC',NULL,'manual'
    );
    RAISE EXCEPTION 'IDEMPOTENCY_PAYLOAD_MISMATCH_NOT_REJECTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='IDEMPOTENCY_PAYLOAD_MISMATCH_NOT_REJECTED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'Idempotency key reused with different payload%' THEN RAISE; END IF;
  END;

  v_contact:=public.palma_crm_create_contact(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-contact-idem-0001',
    'Ada Example','ada@example.test','+251900000001','Director','email'
  );
  v_link:=public.palma_crm_link_contact(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-link-idem-0001',
    v_account,v_contact,'decision maker',true
  );
  IF v_link IS NULL THEN RAISE EXCEPTION 'Contact relationship was not created'; END IF;

  v_lead:=public.palma_crm_create_lead(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-lead-idem-0001',
    'Prospect Person','Prospect PLC','prospect@example.test','+251900000002','referral',NULL
  );
  PERFORM public.palma_crm_qualify_lead(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',v_lead,1,'Budget and decision-maker confirmed'
  );

  SELECT id INTO v_pipeline FROM public.crm_pipelines
   WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' AND name='Enterprise Sales';
  SELECT id INTO v_stage FROM public.crm_pipeline_stages
   WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' AND pipeline_id=v_pipeline AND name='Discovery';

  v_opportunity:=public.palma_crm_create_opportunity(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-opportunity-idem-0001',
    v_pipeline,v_stage,v_account,'Enterprise deployment',250000,'ETB',
    v_contact,v_lead,CURRENT_DATE+30,NULL
  );
  v_activity:=public.palma_crm_create_activity(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-activity-idem-0001',
    'meeting','Discovery meeting',v_account,v_contact,v_lead,v_opportunity,
    'Discussed operational requirements',now()+interval '1 day',NULL
  );
  IF v_activity IS NULL THEN RAISE EXCEPTION 'Activity was not created'; END IF;

  v_case:=public.palma_crm_create_case(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-case-idem-0001',
    'CRM-CI-0001','Customer onboarding issue',v_account,v_contact,
    'Initial support request','onboarding','high',NULL,now()+interval '2 days'
  );
  PERFORM public.palma_crm_resolve_case(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',v_case,1,'resolved_by_guidance','Customer confirmed resolution'
  );

  SELECT count(*) INTO v_count FROM public.crm_accounts
   WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF v_count<>1 THEN RAISE EXCEPTION 'Expected one company-scoped CRM account, got %',v_count; END IF;
  SELECT count(*) INTO v_count FROM public.crm_audit_events
   WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  IF v_count<7 THEN RAISE EXCEPTION 'Expected CRM command audit events, got %',v_count; END IF;

  BEGIN
    INSERT INTO public.crm_accounts(company_id,account_type,display_name,created_by,updated_by)
    VALUES('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','individual','Direct write attempt',
      '10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'DIRECT_TABLE_WRITE_NOT_REJECTED';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RESET ROLE;

  -- Explicit deny must override the existing role allow.
  INSERT INTO public.palma_permission_grants
    (company_id,subject_type,subject_role,permission_id,effect,grant_version,created_by)
  VALUES
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','role','founder_a','crm.account.create','deny',2,
     '10000000-0000-4000-8000-000000000001');
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  BEGIN
    PERFORM public.palma_crm_create_account(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','crm-account-deny-0001',
      'organization','Denied Account','Denied PLC',NULL,'manual'
    );
    RAISE EXCEPTION 'EXPLICIT_DENY_NOT_ENFORCED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='EXPLICIT_DENY_NOT_ENFORCED' THEN RAISE; END IF;
    IF SQLERRM<>'Explicit CRM permission denial' THEN RAISE; END IF;
  END;
  RESET ROLE;
END $crm$;

INSERT INTO public.crm_consent_records
  (company_id,contact_id,purpose,channel,action,lawful_basis,jurisdiction,policy_version,evidence_source,recorded_by)
SELECT 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',id,'service_updates','email','granted',
       'consent','ET','v1','customer_form','10000000-0000-4000-8000-000000000001'
FROM public.crm_contacts WHERE company_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  AND email_normalized='ada@example.test';

DO $crm$
BEGIN
  BEGIN
    UPDATE public.crm_audit_events SET event_type='tampered' WHERE event_type='crm.account.created';
    RAISE EXCEPTION 'CRM_AUDIT_MUTATION_NOT_REJECTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='CRM_AUDIT_MUTATION_NOT_REJECTED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'CRM audit history is append-only%' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.crm_consent_records SET action='withdrawn';
    RAISE EXCEPTION 'CRM_CONSENT_MUTATION_NOT_REJECTED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='CRM_CONSENT_MUTATION_NOT_REJECTED' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'CRM consent records are append-only%' THEN RAISE; END IF;
  END;
END $crm$;
