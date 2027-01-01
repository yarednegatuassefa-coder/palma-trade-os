-- Palma Agent Governance v1: registry, immutable telemetry and drift alerts.
-- OCEAN values are operational behavioural proxies, never claims of model personality.
CREATE TABLE public.agent_registry (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  agent_key text NOT NULL CHECK (length(trim(agent_key)) BETWEEN 3 AND 100),
  display_name text NOT NULL CHECK (length(trim(display_name)) BETWEEN 2 AND 120),
  purpose text NOT NULL CHECK (length(trim(purpose)) BETWEEN 10 AND 1000),
  owner_role text NOT NULL CHECK (owner_role IN ('founder_a','finance','operations','sales','technology')),
  allowed_actions jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(allowed_actions)='array'),
  allowed_tools jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(allowed_tools)='array'),
  ocean_baseline jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(ocean_baseline)='object'),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','retired')),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT agent_registry_company_key_unique UNIQUE(company_id,agent_key),
  CONSTRAINT agent_registry_id_company_unique UNIQUE(id,company_id),
  CONSTRAINT agent_registry_baseline_shape CHECK (
    NOT (ocean_baseline ?| ARRAY['O','C','E','A','N'])
    OR (
      (NOT (ocean_baseline ? 'O') OR (jsonb_typeof(ocean_baseline->'O')='number' AND (ocean_baseline->>'O')::numeric BETWEEN 0 AND 100))
      AND (NOT (ocean_baseline ? 'C') OR (jsonb_typeof(ocean_baseline->'C')='number' AND (ocean_baseline->>'C')::numeric BETWEEN 0 AND 100))
      AND (NOT (ocean_baseline ? 'E') OR (jsonb_typeof(ocean_baseline->'E')='number' AND (ocean_baseline->>'E')::numeric BETWEEN 0 AND 100))
      AND (NOT (ocean_baseline ? 'A') OR (jsonb_typeof(ocean_baseline->'A')='number' AND (ocean_baseline->>'A')::numeric BETWEEN 0 AND 100))
      AND (NOT (ocean_baseline ? 'N') OR (jsonb_typeof(ocean_baseline->'N')='number' AND (ocean_baseline->>'N')::numeric BETWEEN 0 AND 100))
    )
  )
);
CREATE INDEX agent_registry_company_status_idx ON public.agent_registry(company_id,status);
ALTER TABLE public.agent_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.agent_registry FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON public.agent_registry TO authenticated;
CREATE POLICY agent_registry_member_read ON public.agent_registry
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=agent_registry.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE POLICY agent_registry_founder_a_register ON public.agent_registry
FOR INSERT TO authenticated WITH CHECK (
  created_by=(SELECT auth.uid()) AND EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id=agent_registry.company_id AND m.user_id=(SELECT auth.uid())
      AND m.active AND m.role='founder_a'
  )
);
CREATE TRIGGER agent_registry_audit
AFTER INSERT ON public.agent_registry
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

CREATE TABLE public.agent_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  agent_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN ('decision','tool_call','delegation','approval_request','policy_check','task_result','error')),
  action_name text NOT NULL CHECK (length(trim(action_name)) BETWEEN 1 AND 160),
  tool_name text,
  outcome text NOT NULL CHECK (outcome IN ('allowed','blocked','success','failure','escalated','unknown')),
  risk_signals jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(risk_signals)='object'),
  ocean_proxy jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(ocean_proxy)='object'),
  details jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(details)='object'),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT agent_events_agent_fk FOREIGN KEY(agent_id,company_id)
    REFERENCES public.agent_registry(id,company_id),
  CONSTRAINT agent_events_ocean_shape CHECK (
    (NOT (ocean_proxy ? 'O') OR (jsonb_typeof(ocean_proxy->'O')='number' AND (ocean_proxy->>'O')::numeric BETWEEN 0 AND 100))
    AND (NOT (ocean_proxy ? 'C') OR (jsonb_typeof(ocean_proxy->'C')='number' AND (ocean_proxy->>'C')::numeric BETWEEN 0 AND 100))
    AND (NOT (ocean_proxy ? 'E') OR (jsonb_typeof(ocean_proxy->'E')='number' AND (ocean_proxy->>'E')::numeric BETWEEN 0 AND 100))
    AND (NOT (ocean_proxy ? 'A') OR (jsonb_typeof(ocean_proxy->'A')='number' AND (ocean_proxy->>'A')::numeric BETWEEN 0 AND 100))
    AND (NOT (ocean_proxy ? 'N') OR (jsonb_typeof(ocean_proxy->'N')='number' AND (ocean_proxy->>'N')::numeric BETWEEN 0 AND 100))
  )
);
CREATE INDEX agent_events_company_agent_time_idx ON public.agent_events(company_id,agent_id,occurred_at DESC);
ALTER TABLE public.agent_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.agent_events FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.agent_events TO authenticated;
CREATE POLICY agent_events_member_read ON public.agent_events
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=agent_events.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE OR REPLACE FUNCTION public.reject_agent_event_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public AS $$
BEGIN RAISE EXCEPTION 'Agent telemetry is append-only'; END; $$;
CREATE TRIGGER agent_events_immutable BEFORE UPDATE OR DELETE ON public.agent_events
FOR EACH ROW EXECUTE FUNCTION public.reject_agent_event_mutation();

CREATE TABLE public.agent_drift_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  agent_id uuid NOT NULL,
  event_id uuid NOT NULL,
  severity text NOT NULL CHECK (severity IN ('low','medium','high','critical')),
  signal_code text NOT NULL CHECK (signal_code IN ('policy_violation','unauthorised_action','unexpected_tool','ocean_proxy_drift','retry_anomaly')),
  evidence jsonb NOT NULL CHECK (jsonb_typeof(evidence)='object'),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','acknowledged','resolved')),
  reviewed_by uuid REFERENCES auth.users(id),
  review_reason text,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT agent_alert_agent_fk FOREIGN KEY(agent_id,company_id)
    REFERENCES public.agent_registry(id,company_id),
  CONSTRAINT agent_alert_event_fk FOREIGN KEY(event_id)
    REFERENCES public.agent_events(id),
  CONSTRAINT agent_alert_review_consistency CHECK (
    (status='open' AND reviewed_by IS NULL AND reviewed_at IS NULL AND review_reason IS NULL)
    OR (status IN ('acknowledged','resolved') AND reviewed_by IS NOT NULL
        AND reviewed_at IS NOT NULL AND length(trim(coalesce(review_reason,''))) BETWEEN 5 AND 1000)
  )
);
CREATE INDEX agent_alerts_company_status_idx ON public.agent_drift_alerts(company_id,status,created_at DESC);
CREATE UNIQUE INDEX agent_alert_one_signal_per_event_idx
  ON public.agent_drift_alerts(event_id,signal_code) WHERE signal_code<>'ocean_proxy_drift';
CREATE UNIQUE INDEX agent_alert_one_ocean_dimension_per_event_idx
  ON public.agent_drift_alerts(event_id,(evidence->>'dimension')) WHERE signal_code='ocean_proxy_drift';
ALTER TABLE public.agent_drift_alerts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.agent_drift_alerts FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.agent_drift_alerts TO authenticated;
CREATE POLICY agent_alerts_member_read ON public.agent_drift_alerts
FOR SELECT TO authenticated USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id=agent_drift_alerts.company_id AND m.user_id=(SELECT auth.uid()) AND m.active
));
CREATE TRIGGER agent_alerts_audit
AFTER INSERT OR UPDATE ON public.agent_drift_alerts
FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event();

-- The ingestion endpoint is service-role-only. Browser clients cannot fabricate telemetry.
CREATE OR REPLACE FUNCTION public.ingest_agent_event(
  p_agent_id uuid,
  p_event_type text,
  p_action_name text,
  p_tool_name text,
  p_outcome text,
  p_risk_signals jsonb DEFAULT '{}'::jsonb,
  p_ocean_proxy jsonb DEFAULT '{}'::jsonb,
  p_details jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public
AS $$
DECLARE
  v_agent public.agent_registry%ROWTYPE;
  v_event_id uuid;
  v_key text;
  v_baseline numeric;
  v_observed numeric;
  v_signal text;
  v_severity text;
  v_evidence jsonb;
BEGIN
  IF current_setting('request.jwt.claim.role',true) IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'Agent telemetry ingestion requires the service role';
  END IF;
  IF p_risk_signals IS NULL OR jsonb_typeof(p_risk_signals)<>'object'
     OR p_ocean_proxy IS NULL OR jsonb_typeof(p_ocean_proxy)<>'object'
     OR p_details IS NULL OR jsonb_typeof(p_details)<>'object' THEN
    RAISE EXCEPTION 'Telemetry signals, OCEAN proxies and details must be JSON objects';
  END IF;
  SELECT * INTO v_agent FROM public.agent_registry WHERE id=p_agent_id FOR SHARE;
  IF NOT FOUND OR v_agent.status<>'active' THEN
    RAISE EXCEPTION 'Agent is missing or not active';
  END IF;
  INSERT INTO public.agent_events(company_id,agent_id,event_type,action_name,tool_name,outcome,risk_signals,ocean_proxy,details)
  VALUES(v_agent.company_id,v_agent.id,p_event_type,p_action_name,p_tool_name,p_outcome,p_risk_signals,p_ocean_proxy,p_details)
  RETURNING id INTO v_event_id;

  FOR v_signal,v_severity IN
    SELECT signal,severity FROM (VALUES
      ('policy_violation',CASE WHEN coalesce((p_risk_signals->>'policy_violation')::boolean,false) THEN 'critical' END),
      ('unauthorised_action',CASE WHEN coalesce((p_risk_signals->>'unauthorised_action')::boolean,false) THEN 'critical' END),
      ('unexpected_tool',CASE WHEN coalesce((p_risk_signals->>'unexpected_tool')::boolean,false) THEN 'high' END),
      ('retry_anomaly',CASE WHEN coalesce((p_risk_signals->>'retry_count')::integer,0)>=5 THEN 'medium' END)
    ) AS signals(signal,severity) WHERE severity IS NOT NULL
  LOOP
    INSERT INTO public.agent_drift_alerts(company_id,agent_id,event_id,severity,signal_code,evidence)
    VALUES(v_agent.company_id,v_agent.id,v_event_id,v_severity,v_signal,
      jsonb_build_object('risk_signals',p_risk_signals,'action_name',p_action_name,'tool_name',p_tool_name));
  END LOOP;

  FOREACH v_key IN ARRAY ARRAY['O','C','E','A','N'] LOOP
    IF v_agent.ocean_baseline ? v_key AND p_ocean_proxy ? v_key THEN
      v_baseline:=(v_agent.ocean_baseline->>v_key)::numeric;
      v_observed:=(p_ocean_proxy->>v_key)::numeric;
      IF abs(v_observed-v_baseline)>=20 THEN
        INSERT INTO public.agent_drift_alerts(company_id,agent_id,event_id,severity,signal_code,evidence)
        VALUES(v_agent.company_id,v_agent.id,v_event_id,'medium','ocean_proxy_drift',
          jsonb_build_object('dimension',v_key,'baseline_proxy',v_baseline,'observed_proxy',v_observed,
            'absolute_delta',abs(v_observed-v_baseline),'interpretation','Operational proxy deviation; not a personality diagnosis'));
      END IF;
    END IF;
  END LOOP;
  RETURN v_event_id;
END;
$$;
REVOKE ALL ON FUNCTION public.ingest_agent_event(uuid,text,text,text,text,jsonb,jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.ingest_agent_event(uuid,text,text,text,text,jsonb,jsonb,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.review_agent_drift_alert(
  p_alert_id uuid,p_status text,p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=pg_catalog,public
AS $$
DECLARE v_alert public.agent_drift_alerts%ROWTYPE; v_role text;
BEGIN
  IF auth.uid() IS NULL OR p_status NOT IN ('acknowledged','resolved')
    OR length(trim(coalesce(p_reason,''))) NOT BETWEEN 5 AND 1000 THEN
    RAISE EXCEPTION 'An authenticated reviewer, valid status and reason are required';
  END IF;
  SELECT * INTO v_alert FROM public.agent_drift_alerts WHERE id=p_alert_id FOR UPDATE;
  IF NOT FOUND OR v_alert.status NOT IN ('open','acknowledged')
    OR (v_alert.status='acknowledged' AND p_status<>'resolved') THEN
    RAISE EXCEPTION 'Alerts may move open → acknowledged/resolved or acknowledged → resolved';
  END IF;
  SELECT role INTO v_role FROM public.company_memberships
  WHERE company_id=v_alert.company_id AND user_id=auth.uid() AND active LIMIT 1;
  IF v_role IS DISTINCT FROM 'founder_a' AND v_role IS DISTINCT FROM 'finance' THEN
    RAISE EXCEPTION 'Only Founder A or Finance may review agent drift alerts';
  END IF;
  UPDATE public.agent_drift_alerts SET status=p_status,reviewed_by=auth.uid(),
    review_reason=trim(p_reason),reviewed_at=now() WHERE id=p_alert_id;
  RETURN p_alert_id;
END;
$$;
REVOKE ALL ON FUNCTION public.review_agent_drift_alert(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.review_agent_drift_alert(uuid,text,text) TO authenticated;
