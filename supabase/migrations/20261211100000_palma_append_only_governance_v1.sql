-- Append-only audit and inventory ledger controls.
-- This migration is additive and must be validated in disposable PostgreSQL before production.

CREATE OR REPLACE FUNCTION public.reject_inventory_movement_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'Inventory movements are immutable; record a compensating reversal instead';
END;
$$;

DROP POLICY IF EXISTS "authorized roles update inventory_movements" ON public.inventory_movements;
DROP POLICY IF EXISTS "founder_a delete inventory_movements" ON public.inventory_movements;
REVOKE UPDATE, DELETE ON public.inventory_movements FROM authenticated;

DROP TRIGGER IF EXISTS inventory_movements_immutable ON public.inventory_movements;
CREATE TRIGGER inventory_movements_immutable
BEFORE UPDATE OR DELETE ON public.inventory_movements
FOR EACH ROW EXECUTE FUNCTION public.reject_inventory_movement_mutation();

-- Finance tables were created after the original migration's table-wide GRANT.
-- Explicit table grants are required; RLS remains the row-level authorization boundary.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  public.accounting_periods,
  public.chart_of_accounts,
  public.journal_entries,
  public.journal_lines
TO authenticated;

-- Audit rows are written by the SECURITY DEFINER trigger below, not by clients.
GRANT SELECT ON public.audit_events TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.audit_events FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.append_business_audit_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_before jsonb;
  v_after jsonb;
  v_row jsonb;
  v_company_id uuid;
  v_entity_id uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_after := to_jsonb(NEW);
    v_row := v_after;
  ELSIF TG_OP = 'UPDATE' THEN
    v_before := to_jsonb(OLD);
    v_after := to_jsonb(NEW);
    v_row := v_after;
  ELSE
    v_before := to_jsonb(OLD);
    v_row := v_before;
  END IF;

  v_company_id := (v_row ->> 'company_id')::uuid;
  v_entity_id := (v_row ->> 'id')::uuid;

  INSERT INTO public.audit_events (
    company_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  ) VALUES (
    v_company_id, auth.uid(), lower(TG_OP), TG_TABLE_NAME, v_entity_id,
    v_before, v_after
  );

  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'purchase_requests',
    'purchase_orders',
    'inventory_movements',
    'approval_requests',
    'journal_entries'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', t || '_audit_event', t);
    EXECUTE format(
      'CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.append_business_audit_event()',
      t || '_audit_event', t
    );
  END LOOP;
END;
$$;

-- Ensure the audit ledger itself cannot be rewritten by ordinary application roles.
CREATE OR REPLACE FUNCTION public.reject_audit_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'Audit events are immutable';
END;
$$;

DROP TRIGGER IF EXISTS audit_events_immutable ON public.audit_events;
CREATE TRIGGER audit_events_immutable
BEFORE UPDATE OR DELETE ON public.audit_events
FOR EACH ROW EXECUTE FUNCTION public.reject_audit_event_mutation();
