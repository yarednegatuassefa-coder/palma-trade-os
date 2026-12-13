\set ON_ERROR_STOP on

-- Add an independent checker in tenant A and a separate tenant-B actor.
INSERT INTO auth.users(id) VALUES
  ('30000000-0000-4000-8000-000000000003'),
  ('40000000-0000-4000-8000-000000000004');
INSERT INTO public.company_memberships(company_id,user_id,active,role) VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','30000000-0000-4000-8000-000000000003',true,'finance');

SET ROLE authenticated;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';

DO $$
DECLARE
  v_definition uuid;
  v_created jsonb;
  v_replay jsonb;
  v_workflow uuid;
  v_task uuid;
  v_result jsonb;
  v_events integer;
  v_outbox integer;
  v_version integer;
  v_status text;
BEGIN
  v_definition := public.palma_workflow_register_definition(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'purchase.approval', 1, 'Purchase approval',
    '{"purpose":"Controlled purchase approval","owner":"procurement"}'::jsonb
  );

  v_created := public.palma_workflow_create_instance(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', v_definition, 'CI purchase approval',
    '[{"title":"Prepare request","approvalRequired":true}]'::jsonb,
    now() + interval '1 day', 'workflow-create-key-0001'
  );
  v_workflow := (v_created->>'workflowId')::uuid;
  v_replay := public.palma_workflow_create_instance(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', v_definition, 'CI purchase approval',
    '[{"title":"Prepare request","approvalRequired":true}]'::jsonb,
    now() + interval '1 day', 'workflow-create-key-0001'
  );
  IF v_created <> v_replay THEN RAISE EXCEPTION 'Create replay did not return original result'; END IF;

  SELECT id INTO v_task FROM public.palma_workflow_tasks WHERE workflow_id=v_workflow;
  v_result := public.palma_workflow_apply_command(
    v_workflow,0,'start',NULL,'{}'::jsonb,'workflow-start-key-0001'
  );
  IF v_result->>'status' <> 'running' OR (v_result->>'version')::integer <> 1 THEN
    RAISE EXCEPTION 'Workflow start failed: %',v_result;
  END IF;

  -- Transaction rollback must revert state, receipt, immutable event and outbox together.
  BEGIN
    BEGIN
      PERFORM public.palma_workflow_apply_command(
        v_workflow,1,'claim_task',v_task,'{}'::jsonb,'workflow-rollback-key-0001'
      );
      RAISE EXCEPTION 'ROLLBACK_SENTINEL';
    EXCEPTION WHEN OTHERS THEN
      IF SQLERRM <> 'ROLLBACK_SENTINEL' THEN RAISE; END IF;
    END;
  END;
  SELECT version INTO v_version FROM public.palma_workflow_instances WHERE id=v_workflow;
  IF v_version <> 1 THEN RAISE EXCEPTION 'Unexpected workflow version after nested block'; END IF;

  v_result := public.palma_workflow_apply_command(
    v_workflow,1,'claim_task',v_task,'{}'::jsonb,'workflow-claim-key-0001'
  );
  IF v_result->>'status' <> 'running' OR (v_result->>'version')::integer <> 2 THEN RAISE EXCEPTION 'Task claim failed'; END IF;
  v_result := public.palma_workflow_apply_command(
    v_workflow,2,'complete_task',v_task,'{}'::jsonb,'workflow-complete-key-0001'
  );
  IF (v_result->>'version')::integer <> 3 THEN RAISE EXCEPTION 'Task completion failed'; END IF;
  v_result := public.palma_workflow_apply_command(
    v_workflow,3,'submit_for_approval',v_task,'{}'::jsonb,'workflow-submit-key-0001'
  );
  IF v_result->>'status' <> 'awaiting_approval' THEN RAISE EXCEPTION 'Approval submission failed'; END IF;

  -- The requester cannot approve their own workflow.
  BEGIN
    PERFORM public.palma_workflow_apply_command(
      v_workflow,4,'approve',NULL,'{"reason":"self approval"}'::jsonb,'workflow-self-approve-key-0001'
    );
    RAISE EXCEPTION 'SELF_APPROVAL_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'SELF_APPROVAL_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Maker-checker conflict' THEN RAISE; END IF;
  END;
END $$;

RESET ROLE;
SET ROLE authenticated;
SET request.jwt.claim.sub = '30000000-0000-4000-8000-000000000003';

DO $$
DECLARE v_workflow uuid; v_result jsonb; v_receipt_count integer;
BEGIN
  SELECT id INTO v_workflow FROM public.palma_workflow_instances WHERE title='CI purchase approval';
  v_result := public.palma_workflow_apply_command(
    v_workflow,4,'approve',NULL,'{"reason":"Independent checker approval"}'::jsonb,'workflow-approve-key-0001'
  );
  IF v_result->>'status' <> 'completed' OR (v_result->>'version')::integer <> 5 THEN
    RAISE EXCEPTION 'Independent approval failed: %',v_result;
  END IF;
  -- Exact replay returns the original result even after the aggregate advances.
  IF public.palma_workflow_apply_command(
    v_workflow,4,'approve',NULL,'{"reason":"Independent checker approval"}'::jsonb,'workflow-approve-key-0001'
  ) <> v_result THEN RAISE EXCEPTION 'Command replay changed its result'; END IF;
  BEGIN
    PERFORM public.palma_workflow_apply_command(
      v_workflow,4,'approve',NULL,'{"reason":"Changed payload"}'::jsonb,'workflow-approve-key-0001'
    );
    RAISE EXCEPTION 'IDEMPOTENCY_MISMATCH_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'IDEMPOTENCY_MISMATCH_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM <> 'Idempotency key reused with a different command payload' THEN RAISE; END IF;
  END;
  SELECT count(*) INTO v_receipt_count FROM public.palma_workflow_command_receipts
  WHERE workflow_id=v_workflow AND idempotency_key='workflow-approve-key-0001';
  IF v_receipt_count <> 1 THEN RAISE EXCEPTION 'Expected one approval receipt'; END IF;
END $$;

RESET ROLE;
SET request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
SET ROLE authenticated;

DO $$
DECLARE v_workflow uuid; v_events integer; v_outbox integer; v_decisions integer;
BEGIN
  SELECT id INTO v_workflow FROM public.palma_workflow_instances WHERE title='CI purchase approval';
  SELECT count(*) INTO v_events FROM public.palma_workflow_events WHERE workflow_id=v_workflow;
  SELECT count(*) INTO v_decisions FROM public.palma_workflow_decisions WHERE workflow_id=v_workflow;
  IF v_events <> 6 THEN RAISE EXCEPTION 'Expected six immutable workflow events, got %',v_events; END IF;
  IF v_decisions <> 1 THEN RAISE EXCEPTION 'Expected one immutable approval decision, got %',v_decisions; END IF;
  BEGIN
    UPDATE public.palma_workflow_events SET event_type='tampered' WHERE workflow_id=v_workflow;
    RAISE EXCEPTION 'EVENT_IMMUTABILITY_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'EVENT_IMMUTABILITY_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'permission denied%' AND SQLERRM NOT LIKE 'PALMA workflow definitions%' THEN RAISE; END IF;
  END;
  BEGIN
    INSERT INTO public.palma_workflow_instances(company_id,definition_id,definition_version,title,owner_id)
    SELECT company_id,definition_id,definition_version,'Direct write',owner_id
    FROM public.palma_workflow_instances WHERE id=v_workflow;
    RAISE EXCEPTION 'DIRECT_WRITE_DID_NOT_FAIL';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'DIRECT_WRITE_DID_NOT_FAIL' THEN RAISE; END IF;
    IF SQLERRM NOT LIKE 'permission denied%' THEN RAISE; END IF;
  END;
END $$;

-- The outbox is deliberately not readable by authenticated tenant users.
-- Verify its atomic pairing as the disposable database owner.
RESET ROLE;
DO $$
DECLARE v_workflow uuid; v_events integer; v_outbox integer;
BEGIN
  SELECT id INTO v_workflow FROM public.palma_workflow_instances WHERE title='CI purchase approval';
  SELECT count(*) INTO v_events FROM public.palma_workflow_events WHERE workflow_id=v_workflow;
  SELECT count(*) INTO v_outbox FROM public.palma_workflow_outbox WHERE workflow_id=v_workflow;
  IF v_outbox <> v_events THEN
    RAISE EXCEPTION 'Event/outbox atomicity mismatch: events %, outbox %',v_events,v_outbox;
  END IF;
END $$;

SET request.jwt.claim.sub = '40000000-0000-4000-8000-000000000004';
SET ROLE authenticated;
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.palma_workflow_instances;
  IF v_count <> 0 THEN RAISE EXCEPTION 'Cross-tenant workflow visibility leak'; END IF;
END $$;
RESET ROLE;
RESET request.jwt.claim.sub;
