-- Disposable first procurement-command test. Never run against production.
INSERT INTO public.palma_permission_grants (
  company_id, subject_type, subject_role, permission_id, effect,
  grant_version, created_by
) VALUES (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'role', 'founder_a', 'procurement.request.create', 'allow',
  1, '10000000-0000-4000-8000-000000000001'
), (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'role', 'founder_a', 'procurement.request.update', 'allow',
  1, '10000000-0000-4000-8000-000000000001'
), (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'role', 'founder_a', 'procurement.request.approve', 'allow',
  1, '10000000-0000-4000-8000-000000000001'
);

INSERT INTO public.purchase_requests (
  id, company_id, requested_by, purpose, estimated_total, currency, status
) VALUES (
  '99999999-7777-4888-8888-888888888888',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002',
  'Founder B draft for explicit submission permission test',
  200.00, 'ETB', 'draft'
);

DO $$
BEGIN
  IF has_table_privilege('authenticated', 'public.purchase_requests', 'INSERT') THEN
    RAISE EXCEPTION 'Authenticated users must not bypass the transactional purchase-request command';
  END IF;
  IF has_table_privilege('authenticated', 'public.purchase_requests', 'UPDATE') THEN
    RAISE EXCEPTION 'Authenticated users must not bypass the transactional purchase-request state-transition command';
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
  IF NOT has_function_privilege('authenticated',
    'public.palma_submit_purchase_request_authenticated(uuid,uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated callers must execute the transactional submission command';
  END IF;
  IF has_function_privilege('service_role',
    'public.palma_submit_purchase_request_authenticated(uuid,uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Service role must not impersonate the human submission command';
  END IF;
  IF NOT has_function_privilege('authenticated',
    'public.palma_decide_purchase_request_authenticated(uuid,uuid,uuid,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated callers must execute the transactional decision command';
  END IF;
  IF has_function_privilege('service_role',
    'public.palma_decide_purchase_request_authenticated(uuid,uuid,uuid,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Service role must not impersonate the human decision command';
  END IF;
END $$;

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
DECLARE
  request_id uuid;
  retry_id uuid;
  submitted_id uuid;
  submitted_retry_id uuid;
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
  PERFORM set_config('palma.test_request_id', request_id::text, false);
  SELECT count(*) INTO request_count FROM public.purchase_requests
  WHERE id = request_id AND company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND requested_by = '10000000-0000-4000-8000-000000000001'
    AND status = 'draft' AND approved_by IS NULL AND approved_at IS NULL;
  IF request_count <> 1 THEN RAISE EXCEPTION 'Expected exactly one unapproved draft request'; END IF;

  submitted_id := public.palma_submit_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    request_id, '88888888-7777-4888-8888-888888888888'
  );
  submitted_retry_id := public.palma_submit_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '10000000-0000-4000-8000-000000000001',
    request_id, '88888888-7777-4888-8888-888888888888'
  );
  IF submitted_id IS DISTINCT FROM request_id OR submitted_retry_id IS DISTINCT FROM request_id THEN
    RAISE EXCEPTION 'Submission or its idempotent retry did not return the original request';
  END IF;
  SELECT count(*) INTO request_count FROM public.purchase_requests
  WHERE id = request_id AND status = 'submitted' AND requested_by = '10000000-0000-4000-8000-000000000001';
  IF request_count <> 1 THEN RAISE EXCEPTION 'Request was not submitted exactly once'; END IF;
  BEGIN
    PERFORM public.palma_submit_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      current_setting('palma.test_request_id')::uuid,
      '88888888-7777-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'SUBMISSION_IDEMPOTENCY_MISMATCH_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SUBMISSION_IDEMPOTENCY_MISMATCH_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Idempotency key was already used with a different purchase-request submission' THEN RAISE; END IF;
  END;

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
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
DO $$
BEGIN
  BEGIN
    PERFORM public.palma_decide_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      current_setting('palma.test_request_id')::uuid,
      'approved', NULL, 'dddddddd-7777-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'SELF_APPROVAL_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SELF_APPROVAL_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'The purchase-request maker cannot approve or reject their own request' THEN RAISE; END IF;
  END;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SET request.jwt.claim.sub = '20000000-0000-4000-8000-000000000002';
DO $$
BEGIN
  BEGIN
    PERFORM public.palma_decide_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000002',
      current_setting('palma.test_request_id')::uuid,
      'approved', NULL, 'eeeeeeee-7777-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'NON_FOUNDER_APPROVAL_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'NON_FOUNDER_APPROVAL_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Only an active Founder A may decide a purchase request' THEN RAISE; END IF;
  END;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SET request.jwt.claim.sub = '30000000-0000-4000-8000-000000000003';
DO $$
DECLARE approved_id uuid; retry_id uuid; mismatch_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.palma_decide_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-000000000001',
      current_setting('palma.test_request_id')::uuid,
      'approved', NULL, 'ffffffff-7777-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'APPROVER_IDENTITY_SPOOF_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'APPROVER_IDENTITY_SPOOF_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Authenticated actor does not match the requested procurement approver' THEN RAISE; END IF;
  END;

  approved_id := public.palma_decide_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '30000000-0000-4000-8000-000000000003',
    current_setting('palma.test_request_id')::uuid,
    'approved', 'Reviewed and approved within the submitted estimate.',
    'dddddddd-7777-4888-8888-888888888888'
  );
  retry_id := public.palma_decide_purchase_request_authenticated(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '30000000-0000-4000-8000-000000000003',
    current_setting('palma.test_request_id')::uuid,
    'approved', 'Reviewed and approved within the submitted estimate.',
    'dddddddd-7777-4888-8888-888888888888'
  );
  IF approved_id IS DISTINCT FROM current_setting('palma.test_request_id')::uuid
     OR retry_id IS DISTINCT FROM approved_id THEN
    RAISE EXCEPTION 'Approval or its idempotent retry returned the wrong request';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_requests
    WHERE id = approved_id AND status = 'approved'
      AND approved_by = '30000000-0000-4000-8000-000000000003'
      AND approved_at IS NOT NULL
      AND approval_notes = 'Reviewed and approved within the submitted estimate.'
  ) THEN RAISE EXCEPTION 'Approved request is missing correct independent decision evidence'; END IF;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $$
DECLARE receipt_count integer;
BEGIN
  SELECT count(*) INTO receipt_count FROM public.palma_domain_command_receipts
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND actor_id = '30000000-0000-4000-8000-000000000003'
    AND command_id = 'procurement.request.approve'
    AND idempotency_key = 'dddddddd-7777-4888-8888-888888888888';
  IF receipt_count <> 1 THEN RAISE EXCEPTION 'Approval command receipt was not recorded exactly once'; END IF;
END $$;

DO $$
DECLARE receipt_count integer;
BEGIN
  SELECT count(*) INTO receipt_count FROM public.palma_domain_command_receipts
  WHERE company_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND actor_id = '10000000-0000-4000-8000-000000000001'
    AND command_id = 'procurement.request.submit'
    AND idempotency_key = '88888888-7777-4888-8888-888888888888';
  IF receipt_count <> 1 THEN RAISE EXCEPTION 'Submission command receipt was not recorded exactly once'; END IF;
END $$;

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

  BEGIN
    PERFORM public.palma_submit_purchase_request_authenticated(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000002',
      '99999999-7777-4888-8888-888888888888',
      'eeeeeeee-7777-4888-8888-888888888888'
    );
    RAISE EXCEPTION 'MISSING_SUBMISSION_PERMISSION_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'MISSING_SUBMISSION_PERMISSION_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'No active explicit permission grant for purchase-request submission' THEN RAISE; END IF;
  END;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;
