-- Disposable first procurement-command test. Never run against production.
INSERT INTO public.palma_permission_grants (
  company_id, subject_type, subject_role, permission_id, effect,
  grant_version, created_by
) VALUES (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'role', 'founder_a', 'procurement.request.create', 'allow',
  1, '10000000-0000-4000-8000-000000000001'
);

DO $$
BEGIN
  IF has_table_privilege('authenticated', 'public.purchase_requests', 'INSERT') THEN
    RAISE EXCEPTION 'Authenticated users must not bypass the transactional purchase-request command';
  END IF;
  IF has_table_privilege('authenticated', 'public.palma_domain_command_receipts', 'SELECT')
     OR has_table_privilege('authenticated', 'public.palma_domain_command_receipts', 'INSERT') THEN
    RAISE EXCEPTION 'Authenticated callers must not directly access command receipts';
  END IF;
  IF NOT has_function_privilege('authenticated',
    'public.palma_create_purchase_request_authenticated(uuid,uuid,text,numeric,character,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated callers must execute the transactional procurement command';
  END IF;
  IF has_function_privilege('service_role',
    'public.palma_create_purchase_request_authenticated(uuid,uuid,text,numeric,character,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Service role must not impersonate the human procurement command';
  END IF;
END $$;

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
DECLARE
  request_id uuid;
  retry_id uuid;
  request_count integer;
BEGIN
  request_id := public.palma_create_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'Initial office network equipment for PALMA operations',
    1250.00, 'ETB', '88888888-8888-4888-8888-888888888888'
  );
  retry_id := public.palma_create_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    'Initial office network equipment for PALMA operations',
    1250.00, 'ETB', '88888888-8888-4888-8888-888888888888'
  );
  IF request_id IS NULL OR retry_id IS DISTINCT FROM request_id THEN
    RAISE EXCEPTION 'Idempotent retry did not return the original request';
  END IF;
  SELECT count(*) INTO request_count FROM public.purchase_requests
  WHERE id = request_id AND company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND requested_by = '10000000-0000-4000-8000-000000000001'
    AND status = 'draft' AND approved_by IS NULL AND approved_at IS NULL;
  IF request_count <> 1 THEN RAISE EXCEPTION 'Expected exactly one unapproved draft request'; END IF;

  BEGIN
    PERFORM public.palma_create_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      'Different payload using an already consumed idempotency key',
      1250.00, 'ETB', '88888888-8888-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'IDEMPOTENCY_PAYLOAD_MISMATCH_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'IDEMPOTENCY_PAYLOAD_MISMATCH_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Idempotency key was already used with a different purchase-request payload' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.palma_create_purchase_request_authenticated(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      '10000000-0000-4000-8000-000000000001',
      'Cross company request must be denied',
      50.00, 'ETB', '99999999-9999-4999-8999-999999999999'
    );
    RAISE EXCEPTION 'CROSS_COMPANY_COMMAND_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'CROSS_COMPANY_COMMAND_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Actor is not authorised to create purchase requests for this company' THEN RAISE; END IF;
  END;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SET request.jwt.claim.sub = '20000000-0000-4000-8000-000000000002';
DO $$
BEGIN
  BEGIN
    PERFORM public.palma_create_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000002',
      'Founder B has no explicit request-create grant',
      100.00, 'ETB', 'aaaaaaaa-9999-4999-8999-999999999999'
    );
    RAISE EXCEPTION 'MISSING_PERMISSION_GRANT_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'MISSING_PERMISSION_GRANT_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'No active explicit permission grant for purchase-request creation' THEN RAISE; END IF;
  END;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;
