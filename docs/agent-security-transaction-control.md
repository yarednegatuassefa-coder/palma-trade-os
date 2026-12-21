# Palma Durable Agent Transaction Control — Proposal

Status: schema and API proposals only. They are not migrations, have not been applied to any Supabase project, and do not enable agent execution.

## Why this is a proposal, not a migration

The live Palma-ERP-Production database currently records nine migrations, matching `docs/production-migration-inventory.md`. The repository explicitly states that its original pre-migration application schema baseline has not yet been reconstructed. Therefore the SQL is kept under `supabase/proposals/`; it must not be moved into `supabase/migrations/` or applied to production until the baseline and release sequence are reproducible.

The live production schema was inspected read-only. It has company membership, approval request and audit-event tables. Existing RLS policies grant company-member reads to approval and audit records, while the proposed agent tables use company-scoped member-read policies and deny direct client writes.

## Proposed durable records

| Table | Responsibility | Mutability |
|---|---|---|
| `palma_agent_operations` | Immutable action envelope, digest, tenant, actor, policy/resource versions, idempotency scope, status and executor lease | Action identity immutable; controlled state transitions only |
| `palma_agent_approvals` | Exact digest, requester, distinct approver, decision, reason, policy version and expiry | Append-only |
| `palma_agent_operation_events` | Ordered state/policy/execution/reconciliation event history | Append-only |
| `palma_agent_evidence` | Independent verifier result for each required postcondition and attempt | Append-only |

## Atomic execution API

The companion proposal is `supabase/proposals/palma_agent_transaction_api_v1.sql`. It defines three `SECURITY INVOKER` functions, with EXECUTE granted only to `service_role`:

- `palma_agent_claim_operation`: locks the operation row with `SELECT ... FOR UPDATE`, accepts only a non-expired `ready` operation, validates any persisted exact-digest approval, increments the execution attempt and fencing generation, assigns a bounded lease, and appends the claim event in the same transaction.
- `palma_agent_complete_operation`: locks the row, verifies worker identity, current fencing generation and unexpired lease, requires passing evidence for every supplied required postcondition from the current execution attempt, then marks success and appends the event in the same transaction.
- `palma_agent_mark_unknown`: locks the row and moves an expired `executing` lease to `unknown_requires_reconciliation`, recording the previous worker and fencing generation. It does not reassign the operation to another worker.

All event sequence allocation is serialized by the operation row lock, provided every writer follows this locking protocol. Direct table writes outside these APIs can invalidate that assumption and are prohibited by the intended server contract.

An expired worker is never automatically replaced. The external action may have succeeded even if the worker lost its response. Reconciliation must establish the authoritative outcome before a retry; a retry after confirmed no-effect must reuse the original idempotency key.

## Approval and evidence contract

- Approval references the exact operation and action digest through a composite foreign key.
- The schema prevents self-approval. Server-side code must additionally validate current company membership, permission grants, approver role, policy version, approval expiry and domain-specific maker-checker rules when creating the approval.
- The claim function checks that a currently valid exact-action approval exists whenever `approval_required` is true.
- Completion checks persisted passing evidence for each required postcondition and binds it to the current execution attempt. The trusted server must supply the authoritative required-postcondition set; the database proposal does not yet persist a per-action postcondition manifest.
- The model cannot author verifier results. Verifier identity, version and evidence reference must originate from trusted server-side verification.
- Evidence and approval rows are append-only. Corrections require new records/events, not mutation or deletion.

## RLS and service boundary

- RLS is enabled and forced on all four tables.
- Authenticated users may read records only when they have an active company membership and are the requester/approver or hold `founder_a`/`finance` roles. This narrows access to action payloads and evidence references.
- Browser clients receive no INSERT, UPDATE or DELETE privileges.
- Trusted server handlers may write using server-only credentials. Those credentials must never reach browser code, model context, tool descriptions or agent sandboxes.
- Service-role writes bypass RLS; application code must still derive actor/company from verified session context and run existing permission/grant checks before every operation. This schema is not an authorization substitute.
- The proposal grants the service role table DML in addition to function execution. That is a broad trust boundary, not a sandbox against a compromised service-role credential. Before production, evaluate a dedicated restricted executor role and remove unnecessary direct DML.

## Mandatory review and release gates

1. Reconstruct and validate the missing pre-migration schema baseline in a disposable database.
2. Verify foreign keys, role names, grants, function ownership and `search_path` against that baseline.
3. Review whether company-wide member read access is appropriate for action payloads and evidence references; narrow policies before storing real payloads.
4. Add atomic operation creation and approval-submission handlers. They must validate authenticated actor, active tenant membership, current permission grants, distinct approver authority, policy version and expiry.
5. Persist a versioned required-postcondition manifest per action. Do not let the model or an untrusted caller define the required checks at completion time.
6. Add a trusted reconciliation API. It must record authoritative provider/resource evidence, distinguish confirmed no-effect from completed-with-effect and unknown, and only permit retry after confirmed no-effect.
7. Add database tests for tenant isolation, no client writes, immutable evidence, invalid transitions, idempotency conflicts, concurrent claims, stale fencing generations, expired leases, approval expiry, evidence from stale attempts and event atomicity.
8. Verify indexes and query plans with realistic synthetic volumes.
9. Run Supabase security advisors and review all grants, policies and trigger functions.
10. Only then generate a timestamped migration through the documented Supabase CLI workflow and validate it against a disposable database. Production remains out of scope.

## Known limitations

- These functions are atomic primitives, not a complete workflow API. Operation creation, approval submission, approval-authority validation, expiry sweeps, reconciliation decisions and trusted evidence production still need narrow server handlers.
- The completion function verifies persisted evidence against the required IDs supplied by trusted server code. Until the required-postcondition manifest is persisted and policy-bound, it cannot independently prove the caller supplied the complete set.
- The functions are `SECURITY INVOKER` and executable only by `service_role`; however, the proposal still grants that role table DML. This is not a sandbox against a compromised service-role credential.
- SQL has not been executed in PostgreSQL. Syntax, trigger interactions, RLS behavior, grants, concurrent transactions and rollback behavior remain unverified. The application integration and database tests are mandatory before release.

## Read-only production baseline inspection (2026-12-21)

The connected Palma-ERP-Production project was inspected without applying DDL or changing data:

- Supabase migration history contains the same nine versions listed in `docs/production-migration-inventory.md`.
- None of the four proposed `palma_agent_*` tables currently exists.
- All current ordinary tables in the `public` schema have RLS enabled.
- No `SECURITY DEFINER` functions were found in the `public` schema.
- Supabase Security Advisor reports one warning: leaked-password protection is disabled. This configuration was not changed as part of this work.

These observations are a point-in-time snapshot, not a substitute for staging validation or a complete audit of functions, grants, policies, storage, auth settings and external services.
