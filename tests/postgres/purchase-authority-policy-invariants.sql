\set ON_ERROR_STOP on
SET ROLE authenticated;

DO $activation_function_privileges$
DECLARE v_security_definer boolean;
BEGIN
  SELECT p.prosecdef INTO v_security_definer
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='activate_purchase_authority_policy';
  IF v_security_definer IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Policy activation must run as SECURITY INVOKER under RLS';
  END IF;
END $activation_function_privileges$;

DO $policy_table_privileges$
BEGIN
  IF NOT has_table_privilege('authenticated','public.purchase_authority_policies','UPDATE') THEN
    RAISE EXCEPTION 'Authenticated users need UPDATE privilege so RLS can constrain Founder A policy activation';
  END IF;
  IF has_table_privilege('authenticated','public.purchase_authority_policies','DELETE') THEN
    RAISE EXCEPTION 'Purchasing policy rows must not be deletable by authenticated users';
  END IF;
END $policy_table_privileges$;

-- The migration seeds launch controls as data, not as constants in the PO trigger.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $launch_policy$
DECLARE p public.purchase_authority_policies%ROWTYPE;
BEGIN
  SELECT * INTO p FROM public.purchase_authority_policies
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND subject_role='founder_b' AND status='active'
  ORDER BY version DESC LIMIT 1;
  IF NOT FOUND OR p.currency<>'ETB' OR p.per_transaction_limit<>2000
    OR p.per_commitment_group_limit<>2000 OR p.monthly_limit<>10000 OR p.version<>1 THEN
    RAISE EXCEPTION 'Launch authority policy was not seeded with the approved ETB 2,000 / ETB 10,000 controls';
  END IF;
END $launch_policy$;

-- Policy records are tenant-scoped; a second company's Founder A can manage only its own policy.
SELECT set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
INSERT INTO public.purchase_authority_policies(
  company_id,policy_name,subject_role,currency,per_transaction_limit,
  per_commitment_group_limit,monthly_limit,effective_from,status,rationale,created_by
) VALUES (
  '55555555-5555-4555-8555-555555555555','Other company draft policy',
  'founder_b','ETB',3000,3000,15000,now()+interval '2 days','draft',
  'Tenant isolation fixture for delegated purchasing policy records.',
  '44444444-4444-4444-8444-444444444444'
);
SELECT set_config('test.other_policy_id',id::text,false)
FROM public.purchase_authority_policies
WHERE company_id='55555555-5555-4555-8555-555555555555'
  AND policy_name='Other company draft policy';
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $policy_tenant_read$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_authority_policies
  WHERE company_id='55555555-5555-4555-8555-555555555555';
  IF n<>0 THEN RAISE EXCEPTION 'Palma Founder A can read another company purchasing policies'; END IF;
END $policy_tenant_read$;
DO $policy_tenant_activate$
BEGIN
  BEGIN
    PERFORM public.activate_purchase_authority_policy(current_setting('test.other_policy_id')::uuid);
    RAISE EXCEPTION 'TEST FAILURE: Palma Founder A activated another company policy';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Palma Founder A activated another company policy' THEN RAISE; END IF;
  END;
END $policy_tenant_activate$;

-- Orders approved under launch policy retain a permanent policy/version reference.
DO $order_policy_snapshot$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.purchase_orders
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND approved_by='33333333-3333-4333-8333-333333333333'
    AND status IN ('approved','sent','part_received','received','cancelled')
    AND (authority_policy_id IS NULL OR authority_policy_version<>1);
  IF n<>0 THEN RAISE EXCEPTION 'Historical approvals were not linked to the policy version applied at approval'; END IF;
END $order_policy_snapshot$;

-- Founder B may submit a proposed increase; only Founder A may activate it.
SELECT set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
INSERT INTO public.purchase_authority_policies(
  company_id,policy_name,subject_role,currency,per_transaction_limit,
  per_commitment_group_limit,monthly_limit,effective_from,status,rationale,created_by
) VALUES (
  '22222222-2222-4222-8222-222222222222','Growth-stage delegation — Founder B',
  'founder_b','ETB',10000,10000,50000,now()+interval '1 day','draft',
  'Prospective increase after the company has established recurring operating revenue.', 
  '33333333-3333-4333-8333-333333333333'
);

DO $founder_b_cannot_activate$
DECLARE v_policy uuid;
BEGIN
  SELECT id INTO v_policy FROM public.purchase_authority_policies
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND policy_name='Growth-stage delegation — Founder B' AND status='draft';
  BEGIN
    PERFORM public.activate_purchase_authority_policy(v_policy);
    RAISE EXCEPTION 'TEST FAILURE: Founder B activated a purchasing policy';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B activated a purchasing policy' THEN RAISE; END IF;
  END;
END $founder_b_cannot_activate$;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
SELECT public.activate_purchase_authority_policy(id)
FROM public.purchase_authority_policies
WHERE company_id='22222222-2222-4222-8222-222222222222'
  AND policy_name='Growth-stage delegation — Founder B' AND status='draft';

DO $policy_lifecycle$
DECLARE old_policy public.purchase_authority_policies%ROWTYPE;
        new_policy public.purchase_authority_policies%ROWTYPE;
        v_current uuid;
BEGIN
  SELECT * INTO old_policy FROM public.purchase_authority_policies
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND subject_role='founder_b' AND version=1;
  SELECT * INTO new_policy FROM public.purchase_authority_policies
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND subject_role='founder_b' AND version=2;
  IF old_policy.status<>'superseded' OR old_policy.effective_until IS DISTINCT FROM new_policy.effective_from
    OR new_policy.status<>'active' OR new_policy.per_transaction_limit<>10000
    OR new_policy.monthly_limit<>50000 OR new_policy.activated_by<>'11111111-1111-4111-8111-111111111111' THEN
    RAISE EXCEPTION 'Policy versioning and Founder A activation lifecycle failed';
  END IF;
  SELECT id INTO v_current FROM public.purchase_authority_policies
  WHERE company_id='22222222-2222-4222-8222-222222222222'
    AND subject_role='founder_b' AND status IN ('active','superseded')
    AND effective_from<=now() AND (effective_until IS NULL OR effective_until>now());
  IF v_current<>old_policy.id THEN RAISE EXCEPTION 'A future policy became effective before its effective date'; END IF;
END $policy_lifecycle$;

-- An activated policy's financial limits cannot be edited in place.
DO $immutable_policy$
BEGIN
  BEGIN
    UPDATE public.purchase_authority_policies SET monthly_limit=999999
    WHERE company_id='22222222-2222-4222-8222-222222222222'
      AND subject_role='founder_b' AND version=2;
    RAISE EXCEPTION 'TEST FAILURE: activated policy was editable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: activated policy was editable' THEN RAISE; END IF;
  END;
END $immutable_policy$;

-- Approval evidence and status progression cannot be rewritten to evade monthly authority totals.
DO $po_approval_state$
DECLARE v_status text; v_approver uuid;
BEGIN
  BEGIN
    UPDATE public.purchase_orders
    SET approved_by='11111111-1111-4111-8111-111111111111'
    WHERE order_number='CI-UNRELATED-1';
    RAISE EXCEPTION 'TEST FAILURE: approved PO approver identity was mutable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: approved PO approver identity was mutable' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.purchase_orders SET status='draft'
    WHERE order_number='CI-UNRELATED-1';
    RAISE EXCEPTION 'TEST FAILURE: approved PO could return to draft';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: approved PO could return to draft' THEN RAISE; END IF;
  END;
  SELECT status,approved_by INTO v_status,v_approver
  FROM public.purchase_orders WHERE order_number='CI-UNRELATED-1';
  IF v_status<>'approved' OR v_approver<>'33333333-3333-4333-8333-333333333333' THEN
    RAISE EXCEPTION 'Approved PO evidence changed after rejected mutation attempts';
  END IF;
END $po_approval_state$;

RESET ROLE;
