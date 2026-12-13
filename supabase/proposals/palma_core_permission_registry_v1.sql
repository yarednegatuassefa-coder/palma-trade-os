-- PALMA Core v3 permission registry proposal.
-- PROPOSAL ONLY: not in supabase/migrations and must not be applied to production.
-- Intended to run only after the disposable application-schema baseline replay.
BEGIN;

CREATE TABLE public.palma_permission_catalog (
  permission_id text PRIMARY KEY,
  risk text NOT NULL CHECK (risk IN ('low','medium','high','critical')),
  approval_mode text NOT NULL CHECK (approval_mode IN ('none','maker_checker','maker_checker_independent_executor'))
);

INSERT INTO public.palma_permission_catalog (permission_id, risk, approval_mode) VALUES
('company.profile.read','low','none'),
('procurement.request.create','medium','none'),
('procurement.request.update','medium','none'),
('procurement.request.delete','high','none'),
('procurement.purchase_order.create','high','none'),
('procurement.purchase_order.update','high','none'),
('procurement.purchase_order.delete','critical','none'),
('procurement.invoice.record','medium','none'),
('procurement.invoice.update','high','none'),
('finance.accounting_period.manage','critical','maker_checker'),
('finance.chart_of_accounts.manage','critical','maker_checker'),
('finance.journal.draft','high','none'),
('finance.journal.delete_draft','critical','none'),
('finance.journal.approve','critical','maker_checker'),
('finance.journal.post','critical','maker_checker_independent_executor'),
('finance.cash_transaction.record','high','none'),
('inventory.movement.record','high','none'),
('documents.record','medium','none'),
('documents.delete','high','none'),
('commercial.evidence.record','medium','none'),
('commercial.evidence.delete','high','none'),
('audit.events.read','low','none'),
('crm.account.read','low','none'),
('crm.account.create','medium','none'),
('crm.account.update','high','none'),
('crm.contact.read','low','none'),
('crm.contact.create','medium','none'),
('crm.contact.update','high','none'),
('crm.relationship.manage','high','none'),
('crm.relationship.read','low','none'),
('crm.lead.manage','medium','none'),
('crm.opportunity.manage','high','none'),
('crm.activity.manage','medium','none'),
('crm.consent.manage','critical','maker_checker'),
('crm.case.manage','high','none'),
('crm.customer.merge','critical','maker_checker'),
('crm.campaign.send','critical','maker_checker'),
('crm.duplicate.review','high','none'),
('crm.lead.create','medium','none'),
('crm.lead.qualify','high','none'),
('crm.opportunity.create','medium','none'),
('crm.opportunity.stage_change','high','maker_checker'),
('crm.activity.create','low','none'),
('crm.case.create','medium','none'),
('crm.case.resolve','high','none'),
('crm.consent.record','critical','maker_checker'),
('crm.campaign.manage','high','none'),
('crm.lead.read','low','none'),
('crm.opportunity.read','low','none'),
('crm.activity.read','low','none'),
('crm.pipeline.manage','high','maker_checker'),
('crm.pipeline.read','low','none'),
('crm.case.read','low','none'),
('crm.consent.read','high','none'),
('crm.campaign.read','low','none');

CREATE TABLE public.palma_company_policy_versions (
  company_id uuid PRIMARY KEY REFERENCES public.companies(id) ON DELETE CASCADE,
  policy_version integer NOT NULL DEFAULT 1 CHECK (policy_version > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id)
);

-- No role receives registry-administration rights automatically.
-- Initial administrators must be provisioned deliberately by a trusted operator.
CREATE TABLE public.palma_registry_admin_grants (
  grant_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id),
  can_propose boolean NOT NULL DEFAULT false,
  can_approve boolean NOT NULL DEFAULT false,
  grant_version integer NOT NULL CHECK (grant_version > 0),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, user_id, grant_version),
  UNIQUE (grant_id, company_id),
  CHECK (can_propose OR can_approve)
);

CREATE TABLE public.palma_registry_admin_revocations (
  revocation_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  grant_id uuid NOT NULL UNIQUE REFERENCES public.palma_registry_admin_grants(grant_id),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  revoked_by uuid NOT NULL REFERENCES auth.users(id),
  revoked_at timestamptz NOT NULL DEFAULT now(),
  reason text NOT NULL CHECK (length(trim(reason)) > 0),
  FOREIGN KEY (grant_id, company_id) REFERENCES public.palma_registry_admin_grants(grant_id, company_id)
);

CREATE TABLE public.palma_permission_change_proposals (
  proposal_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  action text NOT NULL CHECK (action IN ('grant','revoke')),
  subject_type text CHECK (subject_type IN ('user','role')),
  subject_user_id uuid REFERENCES auth.users(id),
  subject_role text CHECK (subject_role IN ('founder_a','founder_b','finance','operations','sales','read_only')),
  permission_id text REFERENCES public.palma_permission_catalog(permission_id),
  effect text CHECK (effect IN ('allow','deny')),
  valid_from timestamptz,
  valid_until timestamptz,
  target_grant_id uuid,
  reason text NOT NULL CHECK (length(trim(reason)) > 0),
  proposed_by uuid NOT NULL REFERENCES auth.users(id),
  proposed_at timestamptz NOT NULL DEFAULT now(),
  expected_policy_version integer NOT NULL CHECK (expected_policy_version > 0),
  UNIQUE (proposal_id, company_id),
  CHECK (
    (action = 'grant'
      AND subject_type IS NOT NULL
      AND ((subject_type = 'user' AND subject_user_id IS NOT NULL AND subject_role IS NULL)
        OR (subject_type = 'role' AND subject_role IS NOT NULL AND subject_user_id IS NULL))
      AND permission_id IS NOT NULL
      AND effect IS NOT NULL
      AND target_grant_id IS NULL
      AND (valid_from IS NULL OR valid_until IS NULL OR valid_from < valid_until))
    OR
    (action = 'revoke'
      AND subject_type IS NULL AND subject_user_id IS NULL AND subject_role IS NULL
      AND permission_id IS NULL AND effect IS NULL
      AND valid_from IS NULL AND valid_until IS NULL
      AND target_grant_id IS NOT NULL)
  )
);

CREATE TABLE public.palma_permission_grants (
  grant_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  subject_type text NOT NULL CHECK (subject_type IN ('user','role')),
  subject_user_id uuid REFERENCES auth.users(id),
  subject_role text CHECK (subject_role IN ('founder_a','founder_b','finance','operations','sales','read_only')),
  permission_id text NOT NULL REFERENCES public.palma_permission_catalog(permission_id),
  effect text NOT NULL CHECK (effect IN ('allow','deny')),
  grant_version integer NOT NULL CHECK (grant_version > 0),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  valid_from timestamptz,
  valid_until timestamptz,
  UNIQUE (grant_id, company_id),
  UNIQUE (company_id, subject_type, subject_user_id, subject_role, permission_id, grant_version),
  CHECK (
    (subject_type = 'user' AND subject_user_id IS NOT NULL AND subject_role IS NULL)
    OR (subject_type = 'role' AND subject_role IS NOT NULL AND subject_user_id IS NULL)
  ),
  CHECK (valid_from IS NULL OR valid_until IS NULL OR valid_from < valid_until)
);

-- Resolve the proposal/grant circular dependency after both tables exist.
ALTER TABLE public.palma_permission_change_proposals
  ADD CONSTRAINT palma_permission_change_proposals_target_grant_fkey
  FOREIGN KEY (target_grant_id, company_id)
  REFERENCES public.palma_permission_grants(grant_id, company_id);

CREATE TABLE public.palma_permission_revocations (
  revocation_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  grant_id uuid NOT NULL,
  company_id uuid NOT NULL,
  revoked_by uuid NOT NULL REFERENCES auth.users(id),
  revoked_at timestamptz NOT NULL DEFAULT now(),
  reason text NOT NULL CHECK (length(trim(reason)) > 0),
  proposal_id uuid NOT NULL UNIQUE,
  FOREIGN KEY (grant_id, company_id)
    REFERENCES public.palma_permission_grants(grant_id, company_id),
  FOREIGN KEY (proposal_id, company_id)
    REFERENCES public.palma_permission_change_proposals(proposal_id, company_id),
  UNIQUE (grant_id)
);

CREATE TABLE public.palma_permission_change_approvals (
  proposal_id uuid PRIMARY KEY,
  company_id uuid NOT NULL,
  approver_id uuid NOT NULL REFERENCES auth.users(id),
  decision text NOT NULL CHECK (decision IN ('approved','rejected')),
  reason text NOT NULL CHECK (length(trim(reason)) > 0),
  decided_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (proposal_id, company_id)
    REFERENCES public.palma_permission_change_proposals(proposal_id, company_id)
);

CREATE TABLE public.palma_permission_change_applications (
  proposal_id uuid PRIMARY KEY,
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  applied_by uuid NOT NULL REFERENCES auth.users(id),
  applied_at timestamptz NOT NULL DEFAULT now(),
  new_policy_version integer NOT NULL CHECK (new_policy_version > 1),
  FOREIGN KEY (proposal_id, company_id)
    REFERENCES public.palma_permission_change_proposals(proposal_id, company_id)
);

CREATE OR REPLACE FUNCTION public.palma_reject_registry_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public'
AS $$
BEGIN
  RAISE EXCEPTION 'PALMA permission registry records are append-only; create a new event instead';
END;
$$;

CREATE TRIGGER palma_permission_catalog_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_catalog
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_registry_admin_grants_immutable
BEFORE UPDATE OR DELETE ON public.palma_registry_admin_grants
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_registry_admin_revocations_immutable
BEFORE UPDATE OR DELETE ON public.palma_registry_admin_revocations
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_permission_proposals_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_change_proposals
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_permission_approvals_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_change_approvals
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_permission_grants_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_grants
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_permission_revocations_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_revocations
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();
CREATE TRIGGER palma_permission_applications_immutable
BEFORE UPDATE OR DELETE ON public.palma_permission_change_applications
FOR EACH ROW EXECUTE FUNCTION public.palma_reject_registry_mutation();

CREATE OR REPLACE FUNCTION public.palma_submit_permission_change(
  p_company_id uuid,
  p_actor_id uuid,
  p_action text,
  p_subject_type text,
  p_subject_user_id uuid,
  p_subject_role text,
  p_permission_id text,
  p_effect text,
  p_valid_from timestamptz,
  p_valid_until timestamptz,
  p_target_grant_id uuid,
  p_reason text,
  p_expected_policy_version integer
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_proposal_id uuid;
  v_policy_version integer;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.palma_registry_admin_grants a
    WHERE a.company_id = p_company_id AND a.user_id = p_actor_id AND a.can_propose
      AND NOT EXISTS (SELECT 1 FROM public.palma_registry_admin_revocations r WHERE r.grant_id = a.grant_id)
  ) OR NOT EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id = p_company_id AND m.user_id = p_actor_id AND m.active
  ) THEN
    RAISE EXCEPTION 'Actor is not an active company member and permission-registry proposer';
  END IF;
  INSERT INTO public.palma_company_policy_versions (company_id, policy_version, updated_by)
  VALUES (p_company_id, 1, p_actor_id) ON CONFLICT (company_id) DO NOTHING;
  SELECT policy_version INTO v_policy_version
  FROM public.palma_company_policy_versions WHERE company_id = p_company_id;
  IF p_expected_policy_version <> v_policy_version THEN
    RAISE EXCEPTION 'Policy version changed; refresh before proposing a permission change';
  END IF;
  IF p_action = 'grant' THEN
    IF NOT EXISTS (SELECT 1 FROM public.palma_permission_catalog WHERE permission_id = p_permission_id) THEN
      RAISE EXCEPTION 'Unknown permission identifier';
    END IF;
    IF p_subject_type = 'user' AND (p_subject_user_id IS NULL OR p_subject_role IS NOT NULL) THEN
      RAISE EXCEPTION 'Invalid user permission subject';
    ELSIF p_subject_type = 'role' AND (p_subject_role IS NULL OR p_subject_user_id IS NOT NULL) THEN
      RAISE EXCEPTION 'Invalid role permission subject';
    ELSIF p_subject_type NOT IN ('user','role') THEN
      RAISE EXCEPTION 'Invalid permission subject type';
    END IF;
    IF p_subject_type = 'user' AND NOT EXISTS (
      SELECT 1 FROM public.company_memberships
      WHERE company_id = p_company_id AND user_id = p_subject_user_id AND active
    ) THEN
      RAISE EXCEPTION 'Permission subject must be an active member of this company';
    END IF;
    IF p_valid_from IS NOT NULL AND p_valid_until IS NOT NULL AND p_valid_from >= p_valid_until THEN
      RAISE EXCEPTION 'Permission grant validity window is invalid';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.palma_permission_grants g
      WHERE g.company_id = p_company_id
        AND g.subject_type = p_subject_type
        AND g.subject_user_id IS NOT DISTINCT FROM p_subject_user_id
        AND g.subject_role IS NOT DISTINCT FROM p_subject_role
        AND g.permission_id = p_permission_id
        AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
    ) THEN
      RAISE EXCEPTION 'An active grant already exists for this subject and permission';
    END IF;
  ELSIF p_action = 'revoke' THEN
    IF p_target_grant_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.palma_permission_grants g
      WHERE g.grant_id = p_target_grant_id AND g.company_id = p_company_id
        AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
    ) THEN
      RAISE EXCEPTION 'Target permission grant is missing, cross-company or already revoked';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unsupported permission change action';
  END IF;
  INSERT INTO public.palma_permission_change_proposals (
    company_id, action, subject_type, subject_user_id, subject_role, permission_id,
    effect, valid_from, valid_until, target_grant_id, reason, proposed_by, expected_policy_version
  ) VALUES (
    p_company_id, p_action, p_subject_type, p_subject_user_id, p_subject_role, p_permission_id,
    p_effect, p_valid_from, p_valid_until, p_target_grant_id, p_reason, p_actor_id, p_expected_policy_version
  ) RETURNING proposal_id INTO v_proposal_id;
  RETURN v_proposal_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_record_permission_approval(
  p_proposal_id uuid,
  p_actor_id uuid,
  p_decision text,
  p_reason text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE v_proposal public.palma_permission_change_proposals%ROWTYPE;
BEGIN
  SELECT * INTO v_proposal FROM public.palma_permission_change_proposals
  WHERE proposal_id = p_proposal_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Permission proposal not found'; END IF;
  IF p_actor_id = v_proposal.proposed_by THEN RAISE EXCEPTION 'A proposer cannot approve their own permission change'; END IF;
  IF p_decision NOT IN ('approved','rejected') THEN RAISE EXCEPTION 'Invalid approval decision'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.palma_registry_admin_grants a
    WHERE a.company_id = v_proposal.company_id AND a.user_id = p_actor_id AND a.can_approve
      AND NOT EXISTS (SELECT 1 FROM public.palma_registry_admin_revocations r WHERE r.grant_id = a.grant_id)
  ) OR NOT EXISTS (SELECT 1 FROM public.company_memberships m WHERE m.company_id = v_proposal.company_id AND m.user_id = p_actor_id AND m.active) THEN RAISE EXCEPTION 'Actor is not an active permission-registry approver for this company'; END IF;
  INSERT INTO public.palma_permission_change_approvals (proposal_id, company_id, approver_id, decision, reason)
  VALUES (p_proposal_id, v_proposal.company_id, p_actor_id, p_decision, p_reason);
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_apply_permission_change(
  p_proposal_id uuid,
  p_actor_id uuid
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
DECLARE
  v_proposal public.palma_permission_change_proposals%ROWTYPE;
  v_approval public.palma_permission_change_approvals%ROWTYPE;
  v_version integer;
  v_grant_version integer;
BEGIN
  SELECT * INTO v_proposal FROM public.palma_permission_change_proposals
  WHERE proposal_id = p_proposal_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Permission proposal not found'; END IF;
  IF EXISTS (SELECT 1 FROM public.palma_permission_change_applications WHERE proposal_id = p_proposal_id) THEN
    SELECT new_policy_version INTO v_version FROM public.palma_permission_change_applications WHERE proposal_id = p_proposal_id;
    RETURN v_version;
  END IF;
  SELECT * INTO v_approval FROM public.palma_permission_change_approvals
  WHERE proposal_id = p_proposal_id FOR UPDATE;
  IF NOT FOUND OR v_approval.decision <> 'approved' OR v_approval.approver_id <> p_actor_id
     OR v_approval.approver_id = v_proposal.proposed_by THEN
    RAISE EXCEPTION 'An independent approval by the executing approver is required';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.palma_registry_admin_grants a
    WHERE a.company_id = v_proposal.company_id AND a.user_id = p_actor_id AND a.can_approve
      AND NOT EXISTS (SELECT 1 FROM public.palma_registry_admin_revocations r WHERE r.grant_id = a.grant_id)
  ) OR NOT EXISTS (
    SELECT 1 FROM public.palma_registry_admin_grants a
    WHERE a.company_id = v_proposal.company_id AND a.user_id = v_proposal.proposed_by AND a.can_propose
      AND NOT EXISTS (SELECT 1 FROM public.palma_registry_admin_revocations r WHERE r.grant_id = a.grant_id)
  ) THEN RAISE EXCEPTION 'Registry administrator authority has been revoked'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.company_memberships m WHERE m.company_id = v_proposal.company_id AND m.user_id = p_actor_id AND m.active)
     OR NOT EXISTS (SELECT 1 FROM public.company_memberships m WHERE m.company_id = v_proposal.company_id AND m.user_id = v_proposal.proposed_by AND m.active) THEN
    RAISE EXCEPTION 'Proposal participants must remain active company members';
  END IF;
  SELECT policy_version INTO v_version FROM public.palma_company_policy_versions
  WHERE company_id = v_proposal.company_id FOR UPDATE;
  IF v_version IS DISTINCT FROM v_proposal.expected_policy_version THEN
    RAISE EXCEPTION 'Permission proposal is stale; current policy version is %', v_version;
  END IF;
  IF v_proposal.action = 'grant' THEN
    SELECT coalesce(max(grant_version),0) + 1 INTO v_grant_version
    FROM public.palma_permission_grants
    WHERE company_id = v_proposal.company_id
      AND subject_type = v_proposal.subject_type
      AND subject_user_id IS NOT DISTINCT FROM v_proposal.subject_user_id
      AND subject_role IS NOT DISTINCT FROM v_proposal.subject_role
      AND permission_id = v_proposal.permission_id;
    INSERT INTO public.palma_permission_grants (
      company_id, subject_type, subject_user_id, subject_role, permission_id, effect,
      grant_version, created_by, valid_from, valid_until
    ) VALUES (
      v_proposal.company_id, v_proposal.subject_type, v_proposal.subject_user_id,
      v_proposal.subject_role, v_proposal.permission_id, v_proposal.effect,
      v_grant_version, v_proposal.proposed_by, v_proposal.valid_from, v_proposal.valid_until
    );
  ELSE
    INSERT INTO public.palma_permission_revocations (grant_id, company_id, revoked_by, reason, proposal_id)
    VALUES (v_proposal.target_grant_id, v_proposal.company_id, p_actor_id, v_proposal.reason, p_proposal_id);
  END IF;
  UPDATE public.palma_company_policy_versions
  SET policy_version = policy_version + 1, updated_at = now(), updated_by = p_actor_id
  WHERE company_id = v_proposal.company_id
  RETURNING policy_version INTO v_version;
  INSERT INTO public.palma_permission_change_applications (proposal_id, company_id, applied_by, new_policy_version)
  VALUES (p_proposal_id, v_proposal.company_id, p_actor_id, v_version);
  RETURN v_version;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_get_permission_snapshot(p_company_id uuid)
RETURNS jsonb
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $$
  SELECT jsonb_build_object(
    'companyId', p_company_id::text,
    'policyVersion', coalesce((SELECT v.policy_version FROM public.palma_company_policy_versions v WHERE v.company_id = p_company_id), 1),
    'loadedAt', to_char(timezone('UTC', clock_timestamp()), 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'grants', coalesce((
      SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'grantId', g.grant_id::text,
        'companyId', g.company_id::text,
        'subjectType', g.subject_type,
        'subjectId', CASE WHEN g.subject_type = 'user' THEN g.subject_user_id::text ELSE g.subject_role END,
        'permissionId', g.permission_id,
        'effect', g.effect,
        'active', true,
        'grantVersion', g.grant_version,
        'createdBy', g.created_by::text,
        'createdAt', to_char(timezone('UTC', g.created_at), 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
        'validFrom', CASE WHEN g.valid_from IS NULL THEN NULL ELSE to_char(timezone('UTC', g.valid_from), 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') END,
        'validUntil', CASE WHEN g.valid_until IS NULL THEN NULL ELSE to_char(timezone('UTC', g.valid_until), 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') END
      )) ORDER BY g.grant_id)
      FROM public.palma_permission_grants g
      WHERE g.company_id = p_company_id
        AND NOT EXISTS (SELECT 1 FROM public.palma_permission_revocations r WHERE r.grant_id = g.grant_id)
    ), '[]'::jsonb)
  );
$$;

-- All registry tables are private by privilege and RLS. No authenticated/anon
-- policies exist; service_role is the trusted server-side repository principal.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'palma_permission_catalog','palma_company_policy_versions','palma_registry_admin_grants',
    'palma_registry_admin_revocations','palma_permission_change_proposals',
    'palma_permission_grants','palma_permission_revocations',
    'palma_permission_change_approvals','palma_permission_change_applications'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated, service_role', t);
    EXECUTE format('GRANT SELECT ON TABLE public.%I TO service_role', t);
  END LOOP;
END $$;
GRANT INSERT ON public.palma_registry_admin_grants, public.palma_registry_admin_revocations TO service_role;

REVOKE ALL ON FUNCTION public.palma_reject_registry_mutation() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_submit_permission_change(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_record_permission_approval(uuid,uuid,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_apply_permission_change(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_get_permission_snapshot(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_submit_permission_change(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_record_permission_approval(uuid,uuid,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_apply_permission_change(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_get_permission_snapshot(uuid) TO service_role;

COMMIT;
