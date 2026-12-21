# Palma Durable Agent Transaction Control — Proposal

Status: schema proposal only. It is not a migration, has not been applied to any Supabase project, and does not enable agent execution.

## Why this is a proposal, not a migration

The live Palma-ERP-Production database currently records nine migrations, matching `docs/production-migration-inventory.md`. The repository explicitly states that its original pre-migration application schema baseline has not yet been reconstructed. Therefore this SQL is kept under `supabase/proposals/`; it must not be moved into `supabase/migrations/` or applied to production until the baseline and release sequence are reproducible.

The live production schema was inspected read-only. It has company membership, approval request and audit-event tables. Existing RLS policies grant company-member reads to approval and audit records, while the new agent tables use company-scoped member-read policies and deny direct client writes.

## Proposed durable records

| Table | Responsibility | Mutability |
|---|---|---|
| `palma_agent_operations` | Immutable action envelope, digest, tenant, actor, policy/resource versions, idempotency scope, status and executor lease | Action identity immutable; controlled state transitions only |
| `palma_agent_approvals` | Exact digest, requester, distinct approver, decision, reason, policy version and expiry | Append-only |
| `palma_agent_operation_events` | Ordered state/policy/execution/reconciliation event history | Append-only |
| `palma_agent_evidence` | Independent verifier result for each required postcondition and attempt | Append-only |

## Concurrency and idempotency contract

- Unique key: company + requesting user + agent principal + idempotency key.
- On duplicate insert, the server must load the existing operation. Same digest returns the existing operation; different digest returns an idempotency conflict. Never overwrite the original envelope.
- Execution claims must atomically increment both `execution_attempt` and `lease_generation`. A worker with an older lease generation is fenced out.
- An `executing` operation that times out becomes `unknown_requires_reconciliation`, never an automatic retry.
- A retry is allowed only after authoritative evidence confirms no effect, transitioning through `reconciled_no_effect` and reusing the original idempotency key.
- The database transition trigger rejects invalid state transitions and immutable-envelope changes.

## Approval and evidence contract

- Approval references the exact operation and action digest through a composite foreign key.
- The schema prevents self-approval. Server-side code must additionally validate current company membership, permission grants, approver role, policy version, approval expiry and domain-specific maker-checker rules.
- Every required postcondition needs a passing verifier record with a stable evidence reference. The model cannot author verifier results.
- Evidence and approval rows are append-only. Corrections require new records/events, not mutation or deletion.

## RLS and service boundary

- RLS is enabled and forced on all four tables.
- Authenticated users may read records only when they have an active company membership and are the requester/approver or hold founder_a/finance roles. This narrows access to action payloads and evidence references.
- Browser clients receive no INSERT, UPDATE or DELETE privileges.
- Trusted server handlers may write using server-only credentials. Those credentials must never reach browser code, model context, tool descriptions or agent sandboxes.
- Service-role writes bypass RLS; application code must still derive actor/company from verified session context and run the existing permission/grant checks before every operation. This schema is not an authorization substitute.

## Important review items before migration generation

1. Validate role grants and schema ownership against a reconstructed disposable baseline.
2. Review whether company-wide member read access is appropriate for action payloads and evidence references; consider narrower requester/approver/auditor read policies before any real payload is stored.
3. Add an atomic claim/reclaim SQL API with row locking and fencing-token checks; do not implement claims as separate read then update calls.
4. Add an atomic operation transition API that writes the operation row and corresponding event in one transaction.
5. Enforce approval-required status transitions in that API by checking the persisted exact-digest approval and current policy version.
6. Confirm event sequence allocation is serialized per operation (row lock or equivalent) to prevent duplicate sequence races.
7. Add database-level tests for tenant isolation, no client writes, immutable evidence, invalid transitions, duplicate idempotency keys and concurrent claims.
8. Verify indexes and query plans with realistic synthetic volumes.
9. Run Supabase security advisors and review all grants, policies and trigger functions.
10. Only then generate a timestamped migration through the documented Supabase CLI workflow and validate it against a disposable database. Production remains out of scope.

## Known limitation in this proposal

The trigger guards operation identity and state transitions but is not a complete workflow API. It does not yet atomically append operation events, enforce approval presence, validate external provider results, or perform claims with row locks. The application integration and database tests are mandatory before release.

## Read-only production baseline inspection (2026-12-21)

The connected Palma-ERP-Production project was inspected without applying DDL or changing data:

- Supabase migration history contains the same nine versions listed in `docs/production-migration-inventory.md`.
- None of the four proposed `palma_agent_*` tables currently exists.
- All current ordinary tables in the `public` schema have RLS enabled.
- No `SECURITY DEFINER` functions were found in the `public` schema.
- Supabase Security Advisor reports one warning: leaked-password protection is disabled. This configuration was not changed as part of this work.

These observations are a point-in-time snapshot, not a substitute for staging validation or a complete audit of functions, grants, policies, storage, auth settings and external services.
