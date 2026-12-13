-- Disposable actor-binding tests. Run after v1 registry invariants and v2 boundary patch.
DO $$
BEGIN
  IF has_function_privilege('service_role',
    'public.palma_submit_permission_change(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must not directly execute the human mutation RPC';
  END IF;
  IF has_function_privilege('service_role',
    'public.palma_submit_permission_change_authenticated(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must not execute the authenticated wrapper';
  END IF;
  IF NOT has_function_privilege('authenticated',
    'public.palma_submit_permission_change_authenticated(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute the actor-bound wrapper';
  END IF;
  IF has_function_privilege('authenticated',
    'public.palma_submit_permission_change(uuid,uuid,text,text,uuid,text,text,text,timestamptz,timestamptz,uuid,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not execute the internal mutation function';
  END IF;
END $$;

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
DECLARE proposal_id uuid;
BEGIN
  BEGIN
    PERFORM public.palma_submit_permission_change_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000002',
      'grant', 'role', NULL, 'finance', 'finance.journal.approve', 'allow',
      NULL, NULL, NULL, 'Actor spoofing must fail', 4
    );
    RAISE EXCEPTION 'ACTOR_SPOOFING_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'ACTOR_SPOOFING_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Authenticated actor does not match the requested registry actor' THEN RAISE; END IF;
  END;

  proposal_id := public.palma_submit_permission_change_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'grant', 'role', NULL, 'finance', 'finance.journal.approve', 'allow',
    NULL, NULL, NULL, 'Actor-bound authenticated proposal', 4
  );
  IF proposal_id IS NULL THEN RAISE EXCEPTION 'Authenticated proposal was not created'; END IF;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- A service-role session cannot impersonate a human by setting an actor UUID.
SET ROLE service_role;
DO $$
BEGIN
  BEGIN
    PERFORM public.palma_submit_permission_change_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      'grant', 'role', NULL, 'finance', 'finance.journal.approve', 'allow',
      NULL, NULL, NULL, 'Service-role spoofing must fail', 4
    );
    RAISE EXCEPTION 'SERVICE_ROLE_IMPERSONATION_DID_NOT_FAIL';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END $$;
RESET ROLE;
