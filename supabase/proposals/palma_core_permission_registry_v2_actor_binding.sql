-- PALMA Core v4 actor-bound registry RPC boundary.
-- Apply only after the v1 registry proposal in disposable PostgreSQL.
-- This closes direct service_role execution of human mutation RPCs.
BEGIN;

CREATE OR REPLACE FUNCTION public.palma_submit_permission_change_authenticated(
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
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested registry actor';
  END IF;
  RETURN public.palma_submit_permission_change(
    p_company_id, p_actor_id, p_action, p_subject_type, p_subject_user_id,
    p_subject_role, p_permission_id, p_effect, p_valid_from, p_valid_until,
    p_target_grant_id, p_reason, p_expected_policy_version
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_record_permission_approval_authenticated(
  p_proposal_id uuid,
  p_actor_id uuid,
  p_decision text,
  p_reason text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested registry actor';
  END IF;
  PERFORM public.palma_record_permission_approval(p_proposal_id, p_actor_id, p_decision, p_reason);
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_apply_permission_change_authenticated(
  p_proposal_id uuid,
  p_actor_id uuid
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $$
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> p_actor_id THEN
    RAISE EXCEPTION 'Authenticated actor does not match the requested registry actor';
  END IF;
  RETURN public.palma_apply_permission_change(p_proposal_id, p_actor_id);
END;
$$;

-- The underlying functions remain callable only by their owner through the
-- SECURITY DEFINER wrappers. No browser or service-role caller can pass an
-- arbitrary human UUID directly.
REVOKE ALL ON FUNCTION public.palma_submit_permission_change(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_record_permission_approval(uuid,uuid,text,text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.palma_apply_permission_change(uuid,uuid) FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.palma_submit_permission_change_authenticated(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.palma_record_permission_approval_authenticated(uuid,uuid,text,text) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.palma_apply_permission_change_authenticated(uuid,uuid) FROM PUBLIC, anon, service_role;

GRANT EXECUTE ON FUNCTION public.palma_submit_permission_change_authenticated(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_record_permission_approval_authenticated(uuid,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_apply_permission_change_authenticated(uuid,uuid) TO authenticated;

COMMIT;
