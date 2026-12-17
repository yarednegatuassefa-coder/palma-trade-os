\set ON_ERROR_STOP on
SET ROLE authenticated;

-- The proposal was created by Founder A while matching the invoice.
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $self_approval$
DECLARE v_proposal uuid; v_failed boolean:=false;
BEGIN
  SELECT id INTO v_proposal FROM public.accounts_payable_proposals
  WHERE invoice_number='SUP-INV-001';
  IF v_proposal IS NULL THEN RAISE EXCEPTION 'Expected matched AP proposal fixture'; END IF;
  BEGIN
    PERFORM public.decide_accounts_payable_proposal(
      v_proposal,'approved','Founder A attempts to approve own proposal'
    );
    RAISE EXCEPTION 'TEST FAILURE: proposal preparer approved their own proposal';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: proposal preparer approved their own proposal' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Self-approval was not rejected'; END IF;
END $self_approval$;

-- A different Founder B member is not an AP approver, even when not the proposal maker.
SELECT set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
DO $founder_b_cannot_decide$
DECLARE v_proposal uuid; v_failed boolean:=false;
BEGIN
  SELECT id INTO v_proposal FROM public.accounts_payable_proposals WHERE invoice_number='SUP-INV-001';
  BEGIN
    PERFORM public.decide_accounts_payable_proposal(v_proposal,'approved','Founder B is not an AP approver');
    RAISE EXCEPTION 'TEST FAILURE: Founder B decided an AP proposal';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='TEST FAILURE: Founder B decided an AP proposal' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Founder B AP decision was not rejected'; END IF;
END $founder_b_cannot_decide$;

-- An independent Finance member may approve, with a reason captured permanently.
SELECT set_config('request.jwt.claim.sub','88888888-8888-4888-8888-888888888888',false);
SELECT public.decide_accounts_payable_proposal(
  (SELECT id FROM public.accounts_payable_proposals WHERE invoice_number='SUP-INV-001'),
  'approved',
  'Verified supplier invoice, approved PO and accepted goods receipt evidence.'
) AS approved_decision_id \gset

DO $approval_evidence$
DECLARE v_decision public.accounts_payable_proposal_decisions%ROWTYPE;
BEGIN
  SELECT * INTO v_decision FROM public.accounts_payable_proposal_decisions
  WHERE proposal_id=(SELECT id FROM public.accounts_payable_proposals WHERE invoice_number='SUP-INV-001');
  IF v_decision.id IS NULL
    OR v_decision.decision<>'approved'
    OR v_decision.decided_by<>'88888888-8888-4888-8888-888888888888'
    OR length(v_decision.reason)<5
  THEN RAISE EXCEPTION 'AP proposal approval evidence was not persisted correctly'; END IF;
END $approval_evidence$;

-- A second decision cannot overwrite the immutable first decision.
DO $duplicate_decision$
DECLARE v_failed boolean:=false;
BEGIN
  BEGIN
    PERFORM public.decide_accounts_payable_proposal(
      (SELECT id FROM public.accounts_payable_proposals WHERE invoice_number='SUP-INV-001'),
      'rejected','Attempt to overwrite the original decision'
    );
    RAISE EXCEPTION 'TEST FAILURE: duplicate decision was accepted';
  EXCEPTION WHEN unique_violation THEN v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Duplicate AP proposal decision was not rejected'; END IF;
END $duplicate_decision$;

-- Direct writes are not granted; decision evidence cannot be edited by clients.
DO $direct_write$
DECLARE v_failed boolean:=false;
BEGIN
  BEGIN
    UPDATE public.accounts_payable_proposal_decisions
    SET reason='tampered decision reason';
    RAISE EXCEPTION 'TEST FAILURE: direct decision update was accepted';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM='TEST FAILURE: direct decision update was accepted' THEN RAISE; END IF;
    v_failed:=true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Direct decision mutation was not rejected'; END IF;
END $direct_write$;

-- A different company cannot see Palma's decision evidence.
SELECT set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',false);
DO $tenant_isolation$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.accounts_payable_proposal_decisions;
  IF n<>0 THEN RAISE EXCEPTION 'Cross-company AP decision evidence leaked % rows',n; END IF;
END $tenant_isolation$;

RESET ROLE;
