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
- `palma_agent_claim_operation` locks the operation row with `SELECT ... FOR UPDATE`, validates expiry and any persisted exact-digest approval, increments `execution_attempt` and `lease_generation`, assigns a bounded lease, and appends `execution_claimed` in the same transaction.
- The claim function accepts only `ready`. It deliberately does not reclaim an expired `executing` lease: a timed-out worker may already have caused an external effect. Reconciliation must first move the operation to `reconciled_no_effect`; only then can a later claim occur.
- `palma_agent_finish_execution` locks the row, checks the exact action digest, worker identity, current fencing generation and unexpired lease, then changes state and appends its event in the same transaction.
- A worker with an older generation, another worker identity, a changed digest or an expired lease is rejected.
- A timeout or uncertain provider response must be recorded as `unknown_requires_reconciliation`, never an automatic retry. A retry is allowed only after authoritative evidence confirms no effect, transitioning through `reconciled_no_effect` and reusing the original idempotency key.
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
3. The two SQL functions are `SECURITY INVOKER`, not `SECURITY DEFINER`; review schema ownership, grants and `search_path` in the reconstructed disposable baseline.
4. The claim and finish functions append events in the same transaction as the operation update. Their `FOR UPDATE` lock serializes sequence allocation for callers using these APIs.
5. The claim API checks an existing exact-digest approval when `approval_required` is true. It does not replace current approver membership, permission-grant or maker-checker validation at approval creation time.
6. The finish API does not independently prove external provider truth or every domain postcondition. Trusted server code must verify all required postconditions before asking it to mark an operation `succeeded`.
7. Add database-level tests for tenant isolation, no client writes, immutable evidence, invalid transitions, duplicate idempotency keys, concurrent claims, stale fencing generations, expired leases, approval expiry and event atomicity.
8. Verify indexes and query plans with realistic synthetic volumes.
9. Run Supabase security advisors and review all grants, policies and trigger functions. Service-role callers can bypass RLS and retain table DML grants in this proposal; the server boundary must be tightly controlled. Consider moving to a narrower database role before production.
10. Only then generate a timestamped migration through the documented Supabase CLI workflow and validate it against a disposable database. Production remains out of scope.

## Known limitations in this proposal

- The functions are atomic primitives, not a complete workflow API. Operation creation, approval submission, approval-authority validation, expiry sweeps, reconciliation decisions and evidence verification still need narrow server handlers.
- `palma_agent_finish_execution` checks lease ownership and fencing but cannot prove external provider results or that every domain postcondition passed. The caller must verify these using authoritative reads before declaring success.
- The functions are `SECURITY INVOKER` and are executable only by `service_role`; however, the proposal still grants that role table DML. This is not a sandbox against a compromised service-role credential. Production hardening should evaluate a dedicated restricted executor role and remove unnecessary direct DML.
- SQL has not been executed in PostgreSQL. Syntax, trigger interactions, RLS behavior, grants, concurrent transactions and failure rollback remain unverified. The application integration and database tests are mandatory before release.

## Read-only production baseline inspection (2026-12-21)

The connected Palma-ERP-Production project was inspected without applying DDL or changing data:

- Supabase migration history contains the same nine versions listed in `docs/production-migration-inventory.md`.
- None of the four proposed `palma_agent_*` tables currently exists.
- All current ordinary tables in the `public` schema have RLS enabled.
- No `SECURITY DEFINER` functions were found in the `public` schema.
- Supabase Security Advisor reports one warning: leaked-password protection is disabled. This configuration was not changed as part of this work.

These observations are a point-in-time snapshot, not a substitute for staging validation or a complete audit of functions, grants, policies, storage, auth settings and external services.
