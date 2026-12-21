-- PALMA Agent Postcondition Manifest v1
-- DESIGN PROPOSAL ONLY. Apply only after baseline reconstruction and review.
-- Requires palma_agent_operations, palma_agent_evidence and pgcrypto in extensions.
-- A sealed manifest is immutable and bound to the exact action digest + policy version.

BEGIN;

CREATE TABLE public.palma_agent_postcondition_manifests (
  manifest_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  operation_id uuid NOT NULL,
  company_id uuid NOT NULL,
  action_digest text NOT NULL CHECK (action_digest ~ '^[0-9a-f]{64}$'),
  policy_version bigint NOT NULL CHECK (policy_version > 0),
  manifest_version integer NOT NULL DEFAULT 1 CHECK (manifest_version > 0),
  manifest_digest text NOT NULL CHECK (manifest_digest ~ '^[0-9a-f]{64}$'),
  manifest_status text NOT NULL DEFAULT 'draft' CHECK (manifest_status IN ('draft','sealed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  sealed_at timestamptz,
  FOREIGN KEY (operation_id, company_id, action_digest, policy_version)
    REFERENCES public.palma_agent_operations(
      operation_id, company_id, action_digest, expected_policy_version
    ) ON DELETE RESTRICT,
  UNIQUE (operation_id),
  UNIQUE (manifest_id, operation_id, company_id, action_digest, policy_version),
  CHECK (
    (manifest_status = 'draft' AND sealed_at IS NULL)
    OR (manifest_status = 'sealed' AND sealed_at IS NOT NULL)
  )
);

CREATE TABLE public.palma_agent_required_postconditions (
  required_postcondition_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manifest_id uuid NOT NULL,
  operation_id uuid NOT NULL,
  company_id uuid NOT NULL,
  action_digest text NOT NULL CHECK (action_digest ~ '^[0-9a-f]{64}$'),
  policy_version bigint NOT NULL CHECK (policy_version > 0),
  postcondition_id text NOT NULL CHECK (length(btrim(postcondition_id)) BETWEEN 1 AND 160),
  verifier_id text NOT NULL CHECK (length(btrim(verifier_id)) BETWEEN 1 AND 160),
  verifier_version text NOT NULL CHECK (length(btrim(verifier_version)) BETWEEN 1 AND 80),
  required boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (manifest_id, operation_id, company_id, action_digest, policy_version)
    REFERENCES public.palma_agent_postcondition_manifests(
      manifest_id, operation_id, company_id, action_digest, policy_version
    ) ON DELETE RESTRICT,
  UNIQUE (manifest_id, postcondition_id)
);

CREATE INDEX palma_agent_required_postconditions_operation_idx
  ON public.palma_agent_required_postconditions (operation_id, postcondition_id)
  WHERE required = true;

COMMENT ON TABLE public.palma_agent_postcondition_manifests IS
  'Versioned, digest-bound required-postcondition manifest. Execution cannot be claimed until the manifest is sealed.';
COMMENT ON TABLE public.palma_agent_required_postconditions IS
  'Immutable required postcondition and expected verifier identity/version for a sealed agent operation.';

CREATE OR REPLACE FUNCTION public.palma_agent_guard_manifest_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF ROW(
    NEW.manifest_id, NEW.operation_id, NEW.company_id, NEW.action_digest,
    NEW.policy_version, NEW.manifest_version, NEW.manifest_digest, NEW.created_at
  ) IS DISTINCT FROM ROW(
    OLD.manifest_id, OLD.operation_id, OLD.company_id, OLD.action_digest,
    OLD.policy_version, OLD.manifest_version, OLD.manifest_digest, OLD.created_at
  ) THEN
    RAISE EXCEPTION 'PALMA postcondition manifest identity is immutable';
  END IF;

  IF OLD.manifest_status = 'draft'
     AND NEW.manifest_status = 'sealed'
     AND OLD.sealed_at IS NULL
     AND NEW.sealed_at IS NOT NULL THEN
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'PALMA postcondition manifest can only transition once from draft to sealed';
END;
$$;

CREATE OR REPLACE FUNCTION public.palma_agent_guard_manifest_item_insert()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_status text;
BEGIN
  SELECT manifest_status INTO v_status
  FROM public.palma_agent_postcondition_manifests
  WHERE manifest_id = NEW.manifest_id
  FOR UPDATE;

  IF NOT FOUND OR v_status <> 'draft' THEN
    RAISE EXCEPTION 'Postconditions can only be added to an existing draft manifest';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER palma_agent_postcondition_manifest_guard_update
BEFORE UPDATE ON public.palma_agent_postcondition_manifests
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_guard_manifest_update();

CREATE TRIGGER palma_agent_required_postconditions_guard_insert
BEFORE INSERT ON public.palma_agent_required_postconditions
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_guard_manifest_item_insert();

CREATE TRIGGER palma_agent_required_postconditions_immutable
BEFORE UPDATE OR DELETE ON public.palma_agent_required_postconditions
FOR EACH ROW EXECUTE FUNCTION public.palma_agent_reject_immutable_mutation();

CREATE OR REPLACE FUNCTION public.palma_agent_seal_postcondition_manifest(
  p_manifest_id uuid
)
RETURNS public.palma_agent_postcondition_manifests
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_manifest public.palma_agent_postcondition_manifests%ROWTYPE;
  v_expected_digest text;
  v_item_count integer;
  v_required_count integer;
BEGIN
  IF p_manifest_id IS NULL THEN
    RAISE EXCEPTION 'Manifest ID is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_manifest
  FROM public.palma_agent_postcondition_manifests
  WHERE manifest_id = p_manifest_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Postcondition manifest not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_manifest.manifest_status <> 'draft' THEN
    RAISE EXCEPTION 'Postcondition manifest is already sealed' USING ERRCODE = '55000';
  END IF;

  SELECT count(*), count(*) FILTER (WHERE required)
  INTO v_item_count, v_required_count
  FROM public.palma_agent_required_postconditions
  WHERE manifest_id = p_manifest_id;

  IF v_item_count = 0 OR v_required_count = 0 THEN
    RAISE EXCEPTION 'A manifest must contain at least one required postcondition' USING ERRCODE = '23514';
  END IF;

  SELECT encode(
    extensions.digest(
      string_agg(
        postcondition_id || chr(31) || verifier_id || chr(31) ||
        verifier_version || chr(31) || required::text,
        chr(30) ORDER BY postcondition_id
      ),
      'sha256'
    ),
    'hex'
  )
  INTO v_expected_digest
  FROM public.palma_agent_required_postconditions
  WHERE manifest_id = p_manifest_id;

  IF v_expected_digest IS DISTINCT FROM v_manifest.manifest_digest THEN
    RAISE EXCEPTION 'Postcondition manifest digest mismatch' USING ERRCODE = '23514';
  END IF;

  UPDATE public.palma_agent_postcondition_manifests
  SET manifest_status = 'sealed',
      sealed_at = clock_timestamp()
  WHERE manifest_id = p_manifest_id
  RETURNING * INTO v_manifest;

  RETURN v_manifest;
END;
$$;

ALTER TABLE public.palma_agent_postcondition_manifests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_postcondition_manifests FORCE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_required_postconditions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.palma_agent_required_postconditions FORCE ROW LEVEL SECURITY;

CREATE POLICY palma_agent_postcondition_manifests_scoped_read
ON public.palma_agent_postcondition_manifests FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.company_memberships m
  WHERE m.company_id = palma_agent_postcondition_manifests.company_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (
      m.role IN ('founder_a','finance')
      OR EXISTS (
        SELECT 1 FROM public.palma_agent_operations o
        WHERE o.operation_id = palma_agent_postcondition_manifests.operation_id
          AND o.requested_by = (SELECT auth.uid())
      )
    )
));

CREATE POLICY palma_agent_required_postconditions_scoped_read
ON public.palma_agent_required_postconditions FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1
  FROM public.palma_agent_postcondition_manifests pm
  JOIN public.company_memberships m ON m.company_id = pm.company_id
  WHERE pm.manifest_id = palma_agent_required_postconditions.manifest_id
    AND m.user_id = (SELECT auth.uid()) AND m.active
    AND (
      m.role IN ('founder_a','finance')
      OR EXISTS (
        SELECT 1 FROM public.palma_agent_operations o
        WHERE o.operation_id = pm.operation_id
          AND o.requested_by = (SELECT auth.uid())
      )
    )
));

GRANT USAGE ON SCHEMA extensions TO service_role;

REVOKE ALL ON public.palma_agent_postcondition_manifests,
  public.palma_agent_required_postconditions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.palma_agent_postcondition_manifests,
  public.palma_agent_required_postconditions TO authenticated;
GRANT ALL ON public.palma_agent_postcondition_manifests,
  public.palma_agent_required_postconditions TO service_role;

REVOKE ALL ON FUNCTION public.palma_agent_guard_manifest_update() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_guard_manifest_item_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.palma_agent_seal_postcondition_manifest(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.palma_agent_guard_manifest_update() TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_guard_manifest_item_insert() TO service_role;
GRANT EXECUTE ON FUNCTION public.palma_agent_seal_postcondition_manifest(uuid) TO service_role;

COMMIT;
