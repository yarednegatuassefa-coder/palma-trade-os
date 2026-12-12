# Production schema baseline reconstruction

## Purpose

The production database currently has a recorded nine-migration history, but that history is not a complete fresh-project bootstrap. The pre-existing schema objects must be captured and reconciled before a new environment can be reliably provisioned.

This workstream is deliberately read-only against production. It does not create a baseline migration, alter Supabase migration history, or authorise a production schema change.

## Verified production facts (12 December 2026)

- Project: `Palma-ERP-Production` (`qodqyexodksalsvfcxey`), ACTIVE_HEALTHY, PostgreSQL 17.12.
- Nine recorded migrations, through `20261208172857_palma_fieldwork_import_idempotency_v1`.
- 25 public tables; all 25 have row-level security enabled.
- 85 public RLS policies, 160 constraints, 102 indexes, six non-internal triggers and six public functions.
- The Supabase warning-level checks identify two duplicate permissive SELECT policy pairs and leaked-password protection disabled.
- The `main` branch currently has no `supabase/config.toml`, `supabase/config.jsonc` or `supabase/config.json`; do not assume the Supabase CLI can run a local reset until its project configuration and pinned CLI version are deliberately established.
- No isolated development database is currently available. The production project is not a test environment.

## Capture procedure

1. Confirm the selected Supabase project is `Palma-ERP-Production`.
2. Run `scripts/audit-production-schema-snapshot.sql` using an authorised read-only SQL session.
3. Export every result set. The script reads schema catalogs only; it does not read tenant business records.
4. Reconcile all objects against the nine recorded migrations and the repository's historical `database/migrations` material.
5. Identify the pre-existing baseline objects separately from objects introduced by the nine recorded migrations.
6. Produce a reviewed bootstrap snapshot in a separate branch, preserving dependency order: extensions/types, tables, constraints, indexes, functions, triggers, RLS, policies, grants and default privileges.
7. Replay the candidate bootstrap in disposable PostgreSQL 17 and compare the resulting schema to the captured production catalog. Compare object definitions, not only object counts.
8. Add negative RLS tests for two companies, anonymous access, unauthorised roles, function execution privileges and mutation paths.
9. Only after successful replay and backup/restore verification, prepare a separate production migration plan. No production change is implied by this document.

## Critical migration-history rule

Do not place a current-state snapshot into the ordinary production migration stream and then allow it to run against the existing database. A fresh-environment bootstrap and the existing production migration ledger must be reconciled deliberately. Do not mark migrations applied, delete or rename recorded migrations, or run a repair operation against production as part of this audit.

## Acceptance criteria

- A complete, versioned application-schema metadata snapshot with no business-row data, including default privileges and explicit Supabase-managed dependency boundaries.
- Every table, constraint, index, function, trigger, view, policy, grant and default privilege accounted for.
- A disposable PostgreSQL 17 replay that succeeds from an empty database. **Implemented in CI:** the generator reconstructs the captured 25-table application schema, constraints, indexes, routines, triggers, RLS policies and default privileges; smoke tests verify object counts and two-tenant isolation.
- The candidate PALMA Core permission-registry SQL is applied only after this replay in CI; proposal, independent approval, apply, version increment, snapshot, revocation, self-approval rejection and privilege-boundary tests pass.
- This is structural replay and selected behaviour evidence, not yet a definition-by-definition comparison against a fresh live production catalog export.
- Schema-diff evidence showing the replay matches the intended baseline.
- Two-company RLS and privilege tests pass.
- Production backup and restore are demonstrated without modifying production.
- Production migrations remain blocked until explicit release approval.
