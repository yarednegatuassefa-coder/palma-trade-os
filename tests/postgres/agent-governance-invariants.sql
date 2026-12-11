\\set ON_ERROR_STOP on
-- Register an agent as Founder A; only this role may create registry entries.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
INSERT INTO public.agent_registry(company_id,agent_key,display_name,purpose,owner_role,allowed_actions,ocean_baseline,created_by)
VALUES('22222222-2222-4222-8222-222222222222','palma-procurement-ci','Procurement CI Agent',
 'Disposable integration-test agent for procurement governance','operations',
 '["read_purchase_orders","prepare_purchase_order"]'::jsonb,
 '{"O":50,"C":60,"E":50,"A":50,"N":50}'::jsonb,
 '11111111-1111-4111-8111-111111111111');
RESET ROLE;
-- Service-role telemetry ingestion creates immutable events and evidence-backed alerts.
GRANT USAGE ON SCHEMA public,auth TO service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO service_role;
GRANT SELECT,INSERT ON public.agent_events,public.agent_drift_alerts TO service_role;
GRANT SELECT ON public.agent_registry TO service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
SELECT set_config('request.jwt.claim.sub','',false);
SELECT id AS agent_id FROM public.agent_registry
WHERE agent_key='palma-procurement-ci' \\gset
SET ROLE service_role;
SELECT public.ingest_agent_event(
 :'agent_id'::uuid,'tool_call','create_purchase_order','procurement.create_po','blocked',
 '{"policy_violation":true,"retry_count":6}'::jsonb,
 '{"O":20,"C":40,"E":20,"A":50,"N":20}'::jsonb,
 '{"request_id":"ci-test","source":"integration-test"}'::jsonb
) AS event_id \\gset
SELECT set_config('test.agent_event_id', :'event_id', false);
RESET ROLE;

DO $telemetry$
DECLARE v_events integer; v_alerts integer; v_critical integer; v_drift integer;
BEGIN
 SELECT count(*) INTO v_events FROM public.agent_events WHERE id=current_setting('test.agent_event_id')::uuid;
 SELECT count(*) INTO v_alerts FROM public.agent_drift_alerts WHERE event_id=current_setting('test.agent_event_id')::uuid;
 SELECT count(*) INTO v_critical FROM public.agent_drift_alerts WHERE event_id=current_setting('test.agent_event_id')::uuid AND severity='critical';
 SELECT count(*) INTO v_drift FROM public.agent_drift_alerts WHERE event_id=current_setting('test.agent_event_id')::uuid AND signal_code='ocean_proxy_drift';
 IF v_events<>1 OR v_alerts<3 OR v_critical<>1 OR v_drift<>1 THEN
   RAISE EXCEPTION 'Agent telemetry or drift alerts missing: events %, alerts %, critical %, proxy drift %',v_events,v_alerts,v_critical,v_drift;
 END IF;
END;
$telemetry$;

-- Browser/authenticated role cannot call the service-role-only ingestion endpoint.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
DO $client_ingest$
DECLARE v_failed boolean:=false;
BEGIN
 BEGIN
  PERFORM public.ingest_agent_event(
   (SELECT id FROM public.agent_registry WHERE agent_key='palma-procurement-ci'),
   'decision','unauthorised browser ingest',NULL,'success'
  );
  RAISE EXCEPTION 'TEST FAILURE: authenticated client ingested telemetry';
 EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
  IF SQLERRM='TEST FAILURE: authenticated client ingested telemetry' THEN RAISE; END IF;
  v_failed:=true;
 END;
 IF NOT v_failed THEN RAISE EXCEPTION 'Authenticated ingestion was not blocked'; END IF;
END;
$client_ingest$;
RESET ROLE;

-- An independent Finance reviewer can acknowledge; the evidence remains company-scoped.
SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
SET ROLE authenticated;
SELECT id AS alert_id FROM public.agent_drift_alerts WHERE event_id=current_setting('test.agent_event_id')::uuid AND severity='critical' LIMIT 1 \\gset
SELECT set_config('test.agent_alert_id', :'alert_id', false);
SELECT public.review_agent_drift_alert(:'alert_id'::uuid,'acknowledged','Reviewed policy violation and confirmed containment.');
DO $review$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.agent_drift_alerts WHERE id=current_setting('test.agent_alert_id')::uuid AND status='acknowledged'
   AND reviewed_by='88888888-8888-4888-8888-888888888888') THEN
   RAISE EXCEPTION 'Agent alert review evidence was not saved';
 END IF;
END;
$review$;

-- A different company cannot see Palma's agents or alert evidence.
SELECT set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
DO $tenant$
DECLARE v_agents integer; v_events integer; v_alerts integer;
BEGIN
 SELECT count(*) INTO v_agents FROM public.agent_registry;
 SELECT count(*) INTO v_events FROM public.agent_events;
 SELECT count(*) INTO v_alerts FROM public.agent_drift_alerts;
 IF v_agents<>0 OR v_events<>0 OR v_alerts<>0 THEN
  RAISE EXCEPTION 'Cross-company agent governance data leaked';
 END IF;
END;
$tenant$;
RESET ROLE;
