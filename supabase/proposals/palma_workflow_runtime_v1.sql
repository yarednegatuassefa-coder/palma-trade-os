-- PALMA Workflow durable persistence foundation v1.
-- PROPOSAL ONLY. Apply only to disposable PostgreSQL until a complete production baseline is approved.
BEGIN;

CREATE TABLE public.palma_workflow_definitions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  workflow_key text NOT NULL CHECK (workflow_key ~ '^[a-z][a-z0-9_.-]{2,79}$'),
  version integer NOT NULL CHECK (version > 0),
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 200),
  definition jsonb NOT NULL CHECK (jsonb_typeof(definition) = 'object'),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, company_id),
  UNIQUE (company_id, workflow_key, version)
);

CREATE TABLE public.palma_workflow_instances (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  definition_id uuid NOT NULL,
  definition_version integer NOT NULL CHECK (definition_version > 0),
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 200),
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','running','awaiting_approval','completed','rejected','cancelled','failed')),
  owner_id uuid NOT NULL REFERENCES auth.users(id),
  version integer NOT NULL DEFAULT 0 CHECK (version >= 0),
  approval_requested_by uuid REFERENCES auth.users(id),
  approval_requested_at timestamptz,
  approval_decided_by uuid REFERENCES auth.users(id),
  approval_decided_at timestamptz,
  approval_decision text CHECK (approval_decision IN ('approved','rejected')),
  deadline_at timestamptz,
  failure_code text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, company_id),
  FOREIGN KEY (definition_id, company_id)
    REFERENCES public.palma_workflow_definitions(id, company_id),
  CHECK (
    (status = 'awaiting_approval'
      AND approval_requested_by IS NOT NULL AND approval_requested_at IS NOT NULL
      AND approval_decision IS NULL)
    OR status <> 'awaiting_approval'
  ),
  CHECK (
    approval_decision IS NULL
    OR (approval_decided_by IS NOT NULL AND approval_decided_at IS NOT NULL)
  )
);

CREATE TABLE public.palma_workflow_tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  workflow_id uuid NOT NULL,
  sequence integer NOT NULL CHECK (sequence > 0),
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 200),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','claimed','completed','cancelled')),
  assignee_id uuid REFERENCES auth.users(id),
  claimed_at timestamptz,
  completed_at timestamptz,
  completed_by uuid REFERENCES auth.users(id),
  approval_required boolean NOT NULL DEFAULT false,
  due_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, workflow_id, company_id),
  UNIQUE (workflow_id, sequence),
  FOREIGN KEY (workflow_id, company_id)
    REFERENCES public.palma_workflow_instances(id, company_id) ON DELETE CASCADE,
  CHECK (
    (status = 'open' AND claimed_at IS NULL AND completed_at IS NULL AND completed_by IS NULL)
    OR (status = 'claimed' AND claimed_at IS NOT NULL AND completed_at IS NULL AND completed_by IS NULL)
    OR (status = 'completed' AND claimed_at IS NOT NULL AND completed_at IS NOT NULL AND completed_by IS NOT NULL)
    OR status = 'cancelled'
  )
);

CREATE TABLE public.palma_workflow_command_receipts (
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  idempotency_key text NOT NULL CHECK (length(idempotency_key) BETWEEN 12 AND 160),
  command_type text NOT NULL,
  command_payload jsonb NOT NULL CHECK (jsonb_typeof(command_payload) = 'object'),
  workflow_id uuid,
  result jsonb NOT NULL CHECK (jsonb_typeof(result) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, actor_id, idempotency_key),
  FOREIGN KEY (workflow_id, company_id)
    REFERENCES public.palma_workflow_instances(id, company_id)
);

CREATE TABLE public.palma_workflow_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  workflow_id uuid NOT NULL,
  workflow_version integer NOT NULL CHECK (workflow_version >= 0),
  event_type text NOT NULL,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  idempotency_key text NOT NULL,
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workflow_id, workflow_version),
  FOREIGN KEY (workflow_id, company_id)
    REFERENCES public.palma_workflow_instances(id, company_id)
);

CREATE TABLE public.palma_workflow_decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  workflow_id uuid NOT NULL,
  workflow_version integer NOT NULL CHECK (workflow_version > 0),
  requested_by uuid NOT NULL REFERENCES auth.users(id),
  decided_by uuid NOT NULL REFERENCES auth.users(id),
  decision text NOT NULL CHECK (decision IN ('approved','rejected')),
  reason text NOT NULL CHECK (length(trim(reason)) BETWEEN 2 AND 2000),
  decided_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workflow_id, workflow_version),
  FOREIGN KEY (workflow_id, company_id)
    REFERENCES public.palma_workflow_instances(id, company_id),
  CHECK (requested_by <> decided_by)
);

CREATE TABLE public.palma_workflow_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  workflow_id uuid NOT NULL,
  event_id uuid NOT NULL UNIQUE REFERENCES public.palma_workflow_events(id),
  event_type text NOT NULL,
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
  available_at timestamptz NOT NULL DEFAULT now(),
  lease_owner text,
  lease_expires_at timestamptz,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  delivered_at timestamptz,
  last_error text,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (workflow_id, company_id)
    REFERENCES public.palma_workflow_instances(id, company_id)
);

CREATE INDEX palma_workflow_instances_company_status_idx
  ON public.palma_workflow_instances(company_id, status, updated_at DESC);
CREATE INDEX palma_workflow_tasks_claim_idx
  ON public.palma_workflow_tasks(company_id, status, assignee_id, due_at);
CREATE INDEX palma_workflow_events_stream_idx
  ON public.palma_workflow_events(company_id, workflow_id, workflow_version);
CREATE INDEX palma_workflow_outbox_pending_idx
  ON public.palma_workflow_outbox(available_at, created_at) WHERE delivered_at IS NULL;

CREATE OR REPLACE FUNCTION public.palma_workflow_reject_immutable_mutation()
RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'PALMA workflow definitions, events and decisions are append-only';
END;
$$;

CREATE TRIGGER palma_workflow_definitions_immutable
BEFORE UPDATE OR DELETE ON public.palma_workflow_definitions
FOR EACH ROW EXECUTE FUNCTION public.palma_workflow_reject_immutable_mutation();
CREATE TRIGGER palma_workflow_events_immutable
BEFORE UPDATE OR DELETE ON public.palma_workflow_events
FOR EACH ROW EXECUTE FUNCTION public.palma_workflow_reject_immutable_mutation();
CREATE TRIGGER palma_workflow_decisions_immutable
BEFORE UPDATE OR DELETE ON public.palma_workflow_decisions
FOR EACH ROW EXECUTE FUNCTION public.palma_workflow_reject_immutable_mutation();

CREATE OR REPLACE FUNCTION public.palma_workflow_assert_member(p_company_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE v_actor uuid := auth.uid();
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id = p_company_id AND m.user_id = v_actor AND m.active
  ) THEN RAISE EXCEPTION 'Active company membership required'; END IF;
  RETURN v_actor;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_workflow_emit(
  p_company_id uuid, p_workflow_id uuid, p_version integer, p_event_type text,
  p_actor_id uuid, p_idempotency_key text, p_payload jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE v_event_id uuid;
BEGIN
  INSERT INTO public.palma_workflow_events(
    company_id, workflow_id, workflow_version, event_type, actor_id, idempotency_key, payload
  ) VALUES (
    p_company_id, p_workflow_id, p_version, p_event_type, p_actor_id, p_idempotency_key, p_payload
  ) RETURNING id INTO v_event_id;
  INSERT INTO public.palma_workflow_outbox(
    company_id, workflow_id, event_id, event_type, payload
  ) VALUES (p_company_id, p_workflow_id, v_event_id, p_event_type, p_payload);
  RETURN v_event_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_workflow_register_definition(
  p_company_id uuid, p_workflow_key text, p_version integer,
  p_title text, p_definition jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE v_actor uuid; v_id uuid;
BEGIN
  v_actor := public.palma_workflow_assert_member(p_company_id);
  IF jsonb_typeof(p_definition) <> 'object' THEN RAISE EXCEPTION 'Workflow definition must be a JSON object'; END IF;
  INSERT INTO public.palma_workflow_definitions(
    company_id, workflow_key, version, title, definition, created_by
  ) VALUES (p_company_id, p_workflow_key, p_version, p_title, p_definition, v_actor)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_workflow_create_instance(
  p_company_id uuid, p_definition_id uuid, p_title text,
  p_tasks jsonb, p_deadline_at timestamptz, p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor uuid; v_existing public.palma_workflow_command_receipts%ROWTYPE;
  v_workflow_id uuid; v_definition_version integer; v_result jsonb; v_payload jsonb;
  v_task jsonb; v_sequence integer := 0;
BEGIN
  v_actor := public.palma_workflow_assert_member(p_company_id);
  IF p_idempotency_key IS NULL OR length(p_idempotency_key) NOT BETWEEN 12 AND 160 THEN
    RAISE EXCEPTION 'Invalid idempotency key';
  END IF;
  IF p_tasks IS NULL OR jsonb_typeof(p_tasks) <> 'array' OR jsonb_array_length(p_tasks) < 1 OR jsonb_array_length(p_tasks) > 100 THEN
    RAISE EXCEPTION 'Workflow requires between 1 and 100 tasks';
  END IF;
  v_payload := jsonb_build_object(
    'definitionId', p_definition_id, 'title', trim(p_title),
    'tasks', p_tasks, 'deadlineAt', p_deadline_at
  );
  SELECT * INTO v_existing FROM public.palma_workflow_command_receipts
  WHERE company_id = p_company_id AND actor_id = v_actor AND idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.command_type <> 'create' OR v_existing.command_payload <> v_payload THEN
      RAISE EXCEPTION 'Idempotency key reused with a different command payload';
    END IF;
    RETURN v_existing.result;
  END IF;
  SELECT version INTO v_definition_version
  FROM public.palma_workflow_definitions
  WHERE id = p_definition_id AND company_id = p_company_id;
  IF v_definition_version IS NULL THEN RAISE EXCEPTION 'Workflow definition not found in company scope'; END IF;

  INSERT INTO public.palma_workflow_instances(
    company_id, definition_id, definition_version, title, owner_id, deadline_at
  ) VALUES (
    p_company_id, p_definition_id, v_definition_version, trim(p_title), v_actor, p_deadline_at
  ) RETURNING id INTO v_workflow_id;

  FOR v_task IN SELECT value FROM jsonb_array_elements(p_tasks)
  LOOP
    v_sequence := v_sequence + 1;
    IF jsonb_typeof(v_task) <> 'object'
       OR length(trim(coalesce(v_task->>'title',''))) NOT BETWEEN 2 AND 200 THEN
      RAISE EXCEPTION 'Invalid workflow task at sequence %', v_sequence;
    END IF;
    INSERT INTO public.palma_workflow_tasks(
      company_id, workflow_id, sequence, title, assignee_id, approval_required, due_at
    ) VALUES (
      p_company_id, v_workflow_id, v_sequence, trim(v_task->>'title'),
      nullif(v_task->>'assigneeId','')::uuid,
      coalesce((v_task->>'approvalRequired')::boolean, false),
      nullif(v_task->>'dueAt','')::timestamptz
    );
  END LOOP;

  v_result := jsonb_build_object('workflowId', v_workflow_id, 'version', 0, 'status', 'draft');
  INSERT INTO public.palma_workflow_command_receipts(
    company_id, actor_id, idempotency_key, command_type, command_payload, workflow_id, result
  ) VALUES (p_company_id, v_actor, p_idempotency_key, 'create', v_payload, v_workflow_id, v_result);
  PERFORM public.palma_workflow_emit(
    p_company_id, v_workflow_id, 0, 'workflow.created.v1', v_actor, p_idempotency_key, v_result
  );
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_workflow_apply_command(
  p_workflow_id uuid, p_expected_version integer, p_command_type text,
  p_task_id uuid, p_payload jsonb, p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor uuid; v_company_id uuid; v_status text; v_owner uuid; v_version integer;
  v_task public.palma_workflow_tasks%ROWTYPE; v_requester uuid;
  v_existing public.palma_workflow_command_receipts%ROWTYPE;
  v_result jsonb; v_event_id uuid; v_payload jsonb;
BEGIN
  IF p_payload IS NULL OR jsonb_typeof(p_payload) <> 'object' THEN RAISE EXCEPTION 'Command payload must be an object'; END IF;
  IF p_idempotency_key IS NULL OR length(p_idempotency_key) NOT BETWEEN 12 AND 160 THEN RAISE EXCEPTION 'Invalid idempotency key'; END IF;
  SELECT company_id INTO v_company_id FROM public.palma_workflow_instances WHERE id = p_workflow_id;
  IF v_company_id IS NULL THEN RAISE EXCEPTION 'Workflow not found'; END IF;
  v_actor := public.palma_workflow_assert_member(v_company_id);

  SELECT * INTO v_existing FROM public.palma_workflow_command_receipts
  WHERE company_id = v_company_id AND actor_id = v_actor AND idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.workflow_id <> p_workflow_id OR v_existing.command_type <> p_command_type
       OR v_existing.command_payload <> jsonb_build_object('expectedVersion',p_expected_version,'taskId',p_task_id,'payload',p_payload) THEN
      RAISE EXCEPTION 'Idempotency key reused with a different command payload';
    END IF;
    RETURN v_existing.result;
  END IF;

  SELECT status, owner_id, version INTO v_status, v_owner, v_version
  FROM public.palma_workflow_instances
  WHERE id = p_workflow_id AND company_id = v_company_id
  FOR UPDATE;

  -- Recheck after acquiring the aggregate lock: concurrent duplicate submissions
  -- must return the first committed receipt rather than fail on the new version.
  SELECT * INTO v_existing FROM public.palma_workflow_command_receipts
  WHERE company_id = v_company_id AND actor_id = v_actor AND idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.workflow_id <> p_workflow_id OR v_existing.command_type <> p_command_type
       OR v_existing.command_payload <> jsonb_build_object('expectedVersion',p_expected_version,'taskId',p_task_id,'payload',p_payload) THEN
      RAISE EXCEPTION 'Idempotency key reused with a different command payload';
    END IF;
    RETURN v_existing.result;
  END IF;

  IF p_expected_version IS NULL OR p_expected_version < 0 THEN RAISE EXCEPTION 'Invalid expected workflow version'; END IF;
  IF v_version <> p_expected_version THEN RAISE EXCEPTION 'Workflow version conflict: expected %, current %', p_expected_version, v_version; END IF;
  IF v_status IN ('completed','rejected','cancelled','failed') THEN RAISE EXCEPTION 'Workflow is terminal'; END IF;

  CASE p_command_type
    WHEN 'start' THEN
      IF v_status <> 'draft' THEN RAISE EXCEPTION 'Only draft workflows can start'; END IF;
      UPDATE public.palma_workflow_instances SET status='running' WHERE id=p_workflow_id;
    WHEN 'claim_task' THEN
      SELECT * INTO v_task FROM public.palma_workflow_tasks
      WHERE id=p_task_id AND workflow_id=p_workflow_id AND company_id=v_company_id FOR UPDATE;
      IF NOT FOUND OR v_status <> 'running' OR v_task.status <> 'open' THEN RAISE EXCEPTION 'Task is not claimable'; END IF;
      IF v_task.assignee_id IS NOT NULL AND v_task.assignee_id <> v_actor THEN RAISE EXCEPTION 'Task is assigned to another actor'; END IF;
      UPDATE public.palma_workflow_tasks SET status='claimed', assignee_id=v_actor, claimed_at=now() WHERE id=p_task_id;
    WHEN 'complete_task' THEN
      SELECT * INTO v_task FROM public.palma_workflow_tasks
      WHERE id=p_task_id AND workflow_id=p_workflow_id AND company_id=v_company_id FOR UPDATE;
      IF NOT FOUND OR v_status <> 'running' OR v_task.status <> 'claimed' OR v_task.assignee_id <> v_actor THEN
        RAISE EXCEPTION 'Task completion requires its active assignee';
      END IF;
      UPDATE public.palma_workflow_tasks SET status='completed', completed_at=now(), completed_by=v_actor WHERE id=p_task_id;
    WHEN 'submit_for_approval' THEN
      SELECT * INTO v_task FROM public.palma_workflow_tasks
      WHERE id=p_task_id AND workflow_id=p_workflow_id AND company_id=v_company_id FOR UPDATE;
      IF NOT FOUND OR v_status <> 'running' OR v_task.status <> 'completed'
         OR v_task.approval_required IS NOT TRUE OR v_task.completed_by <> v_actor THEN
        RAISE EXCEPTION 'Approval submission requires the completing actor and an approval-required task';
      END IF;
      UPDATE public.palma_workflow_instances
      SET status='awaiting_approval', approval_requested_by=v_actor, approval_requested_at=now(),
          approval_decided_by=NULL, approval_decided_at=NULL, approval_decision=NULL
      WHERE id=p_workflow_id;
    WHEN 'approve' THEN
      IF v_status <> 'awaiting_approval' THEN RAISE EXCEPTION 'No pending approval'; END IF;
      SELECT approval_requested_by INTO v_requester FROM public.palma_workflow_instances WHERE id=p_workflow_id;
      IF v_requester = v_actor THEN RAISE EXCEPTION 'Maker-checker conflict'; END IF;
      UPDATE public.palma_workflow_instances
      SET status='completed', approval_decided_by=v_actor, approval_decided_at=now(), approval_decision='approved'
      WHERE id=p_workflow_id;
      INSERT INTO public.palma_workflow_decisions(company_id,workflow_id,workflow_version,requested_by,decided_by,decision,reason)
      VALUES(v_company_id,p_workflow_id,v_version+1,v_requester,v_actor,'approved',coalesce(nullif(trim(p_payload->>'reason'),''),'Approved'));
    WHEN 'reject' THEN
      IF v_status <> 'awaiting_approval' THEN RAISE EXCEPTION 'No pending approval'; END IF;
      SELECT approval_requested_by INTO v_requester FROM public.palma_workflow_instances WHERE id=p_workflow_id;
      IF v_requester = v_actor THEN RAISE EXCEPTION 'Maker-checker conflict'; END IF;
      IF length(trim(coalesce(p_payload->>'reason',''))) < 2 THEN RAISE EXCEPTION 'Rejection reason is required'; END IF;
      UPDATE public.palma_workflow_instances
      SET status='rejected', approval_decided_by=v_actor, approval_decided_at=now(), approval_decision='rejected'
      WHERE id=p_workflow_id;
      INSERT INTO public.palma_workflow_decisions(company_id,workflow_id,workflow_version,requested_by,decided_by,decision,reason)
      VALUES(v_company_id,p_workflow_id,v_version+1,v_requester,v_actor,'rejected',trim(p_payload->>'reason'));
    WHEN 'cancel' THEN
      IF v_owner <> v_actor THEN RAISE EXCEPTION 'Only workflow owner can cancel'; END IF;
      IF v_status NOT IN ('draft','running','awaiting_approval') THEN RAISE EXCEPTION 'Workflow cannot be cancelled'; END IF;
      UPDATE public.palma_workflow_instances SET status='cancelled' WHERE id=p_workflow_id;
    ELSE
      RAISE EXCEPTION 'Unsupported workflow command: %', p_command_type;
  END CASE;

  UPDATE public.palma_workflow_instances
  SET version=v_version+1, updated_at=now()
  WHERE id=p_workflow_id;
  v_payload := jsonb_build_object(
    'workflowId',p_workflow_id,'companyId',v_company_id,'actorId',v_actor,
    'commandType',p_command_type,'taskId',p_task_id,'version',v_version+1,'data',p_payload
  );
  v_event_id := public.palma_workflow_emit(
    v_company_id,p_workflow_id,v_version+1,'workflow.'||p_command_type||'.v1',
    v_actor,p_idempotency_key,v_payload
  );
  v_result := jsonb_build_object(
    'workflowId',p_workflow_id,'version',v_version+1,'status',
    (SELECT status FROM public.palma_workflow_instances WHERE id=p_workflow_id),
    'eventId',v_event_id
  );
  INSERT INTO public.palma_workflow_command_receipts(
    company_id,actor_id,idempotency_key,command_type,command_payload,workflow_id,result
  ) VALUES (
    v_company_id,v_actor,p_idempotency_key,p_command_type,
    jsonb_build_object('expectedVersion',p_expected_version,'taskId',p_task_id,'payload',p_payload),
    p_workflow_id,v_result
  );
  RETURN v_result;
END;
$$;

ALTER TABLE public.palma_workflow_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_instances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_command_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_workflow_outbox ENABLE ROW LEVEL SECURITY;

CREATE POLICY palma_workflow_definitions_member_read ON public.palma_workflow_definitions
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_definitions.company_id AND m.user_id=auth.uid() AND m.active
));
CREATE POLICY palma_workflow_instances_member_read ON public.palma_workflow_instances
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_instances.company_id AND m.user_id=auth.uid() AND m.active
));
CREATE POLICY palma_workflow_tasks_member_read ON public.palma_workflow_tasks
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_tasks.company_id AND m.user_id=auth.uid() AND m.active
));
CREATE POLICY palma_workflow_receipts_actor_read ON public.palma_workflow_command_receipts
FOR SELECT TO authenticated USING (actor_id=auth.uid() AND EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_command_receipts.company_id AND m.user_id=auth.uid() AND m.active
));
CREATE POLICY palma_workflow_events_member_read ON public.palma_workflow_events
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_events.company_id AND m.user_id=auth.uid() AND m.active
));
CREATE POLICY palma_workflow_decisions_member_read ON public.palma_workflow_decisions
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=palma_workflow_decisions.company_id AND m.user_id=auth.uid() AND m.active
));

GRANT SELECT ON public.palma_workflow_definitions, public.palma_workflow_instances,
  public.palma_workflow_tasks, public.palma_workflow_command_receipts,
  public.palma_workflow_events, public.palma_workflow_decisions TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.palma_workflow_definitions,
  public.palma_workflow_instances, public.palma_workflow_tasks,
  public.palma_workflow_command_receipts, public.palma_workflow_events,
  public.palma_workflow_decisions, public.palma_workflow_outbox FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_workflow_assert_member(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_workflow_emit(uuid,uuid,integer,text,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_workflow_register_definition(uuid,text,integer,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.palma_workflow_create_instance(uuid,uuid,text,jsonb,timestamptz,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.palma_workflow_apply_command(uuid,integer,text,uuid,jsonb,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.palma_workflow_register_definition(uuid,text,integer,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_workflow_create_instance(uuid,uuid,text,jsonb,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.palma_workflow_apply_command(uuid,integer,text,uuid,jsonb,text) TO authenticated;

COMMIT;
