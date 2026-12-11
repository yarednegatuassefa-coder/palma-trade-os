-- Verify the landed-cost approval evidence is protected and tenant-readable.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
DO $valuation_review_schema$
BEGIN
  IF to_regclass('public.inventory_valuation_proposal_decisions') IS NULL THEN
    RAISE EXCEPTION 'Inventory valuation decision evidence table is missing';
  END IF;
  IF to_regprocedure('public.decide_inventory_valuation_proposal(uuid,text,text)') IS NULL THEN
    RAISE EXCEPTION 'Inventory valuation maker-checker RPC is missing';
  END IF;
  IF has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','INSERT')
    OR has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','UPDATE')
    OR has_table_privilege('authenticated','public.inventory_valuation_proposal_decisions','DELETE') THEN
    RAISE EXCEPTION 'Authenticated clients must not directly mutate valuation decisions';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.inventory_valuation_proposal_decisions'::regclass
      AND tgname='inventory_valuation_decisions_immutable' AND NOT tgisinternal
  ) THEN RAISE EXCEPTION 'Inventory valuation decisions must have an immutability trigger'; END IF;
END $valuation_review_schema$;
RESET ROLE;
