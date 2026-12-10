\set ON_ERROR_STOP on
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', false);

-- A stock movement must be recorded once and its audit event generated automatically.
INSERT INTO public.inventory_movements(company_id, quantity_delta, reason)
VALUES ('22222222-2222-4222-8222-222222222222', 12, 'CI receipt test');

DO $$
BEGIN
  BEGIN
    UPDATE public.inventory_movements SET quantity_delta=999;
    RAISE EXCEPTION 'TEST FAILURE: inventory movement was editable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM = 'TEST FAILURE: inventory movement was editable' THEN RAISE; END IF;
  END;
  BEGIN
    DELETE FROM public.inventory_movements;
    RAISE EXCEPTION 'TEST FAILURE: inventory movement was deletable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM = 'TEST FAILURE: inventory movement was deletable' THEN RAISE; END IF;
  END;
END $$;

-- Audit rows are not client-writable or mutable.
DO $$
BEGIN
  BEGIN
    INSERT INTO public.audit_events(company_id, action, entity_type)
    VALUES ('22222222-2222-4222-8222-222222222222', 'spoof', 'test');
    RAISE EXCEPTION 'TEST FAILURE: client inserted an audit event';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.audit_events SET action='tampered';
    RAISE EXCEPTION 'TEST FAILURE: audit event was editable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM = 'TEST FAILURE: audit event was editable' THEN RAISE; END IF;
  END;
  BEGIN
    DELETE FROM public.audit_events;
    RAISE EXCEPTION 'TEST FAILURE: audit event was deletable';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM = 'TEST FAILURE: audit event was deletable' THEN RAISE; END IF;
  END;
END $$;

-- The SECURITY DEFINER trigger writes the audit row even though clients cannot insert it.
DO $$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.audit_events
  WHERE entity_type='inventory_movements' AND action='insert'
    AND entity_id IN (SELECT id FROM public.inventory_movements);
  IF n <> 1 THEN RAISE EXCEPTION 'Expected exactly one immutable inventory audit event; got %', n; END IF;
END $$;

-- Business records also produce audit history on insert.
INSERT INTO public.purchase_requests(company_id, requested_by, purpose, estimated_total)
VALUES ('22222222-2222-4222-8222-222222222222',
        '11111111-1111-4111-8111-111111111111', 'CI governance request', 250);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_events
    WHERE entity_type='purchase_requests' AND action='insert'
      AND after_data->>'purpose'='CI governance request'
  ) THEN RAISE EXCEPTION 'Purchase request audit event was not recorded'; END IF;
END $$;

RESET ROLE;
