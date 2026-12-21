# Palma Durable Agent Transaction Control — Proposal

Status: schema and API proposal only. Not a migration. It has not been applied to any Supabase project and does not enable agent execution.

## Why this remains a proposal

Palma's original pre-migration application schema baseline has not been fully reconstructed. The live production database currently records nine migrations, but that is not sufficient evidence that a clean database can reproduce the complete application schema. Keep this file under `supabase/proposals/`; do not move it into `supabase/migrations/` or apply it to production.

The production inspection was read-only. It found no `palma_agent_*` tables. No production schema or data was changed.

## Durable records

| Table | Responsibility | Mutability |
|---|---|---|
| `palma_agent_operations` | Immutable action envelope, digest, tenant, actor, policy/resource versions, idempotency scope, state and executor lease | Identity immutable; controlled state transitions |
| `palma_agent_approvals` | Exact digest, requester, distinct approver, decision, reason, policy version and expiry | Append-only |
| `palma_agent_operation_events` | Ordered state, policy, execution and reconciliation history | Append-only |
| `palma_agent_evidence` | Independent verifier outcome for a postcondition and execution attempt | Append-only |

## Atomic execution API

The SQL proposal defines three `SECURITY INVOKER` functions. Execute permission is revoked from `PUBLIC`, `anon` and `authenticated`, and granted to `service_role`.

- `palma_agent_claim_operation`: locks the operation row with `SELECT ... FOR UPDATE`; accepts only a non-expired `ready` operation; checks for a current persisted exact-digest approval when approval is required; increments execution attempt and fencing generation; assigns a bounded lease; and appends the claim event in the same transaction.
- `palma_agent_finish_execution`: locks the row; verifies the action digest, worker identity, current fencing generation and unexpired lease; updates the outcome; and appends the corresponding event in the same transaction. It accepts only `succeeded`, `failed_no_effect` or `unknown_requires_reconciliation`.
- `palma_agent_mark_expired_lease_unknown`: locks an abandoned operation; verifies that the lease has expired and the fencing generation still matches; clears the lease; changes the state to `unknown_requires_reconciliation`; and appends an event atomically.

All three serialize event sequence allocation through the operation-row lock, provided every writer follows the same locking protocol. Direct table writes outside the API can invalidate that assumption.

## Non-negotiable retry rule

An expired `executing` lease is not automatically reclaimed. The external action may have succeeded even if the worker lost its response. The sweeper moves it to `unknown_requires_reconciliation`; a trusted reconciliation handler must inspect authoritative provider/resource state. Retry is permitted only after confirmed no-effect, through `reconciled_no_effect`, reusing the original idempotency key.

## Approval and evidence boundary

- The approval table's composite foreign key binds approval to the exact operation digest, requester and policy version. The schema prevents self-approval.
- The claim function verifies that an unexpired approved row exists when `approval_required` is true.
- Approval creation still requires a trusted server handler to validate current membership, approver permissions, current grants, maker-checker rules and policy version.
- The finish function does **not** prove that external side effects occurred or that all business postconditions passed. Trusted server code must verify every required postcondition from authoritative reads before requesting `succeeded`.
- The model cannot create approvals or verifier evidence. Evidence records must be written only by trusted server-side verification.
- A versioned required-postcondition manifest is not yet persisted in this schema. Until it is, the database cannot independently prove that the server checked the complete required set.

## RLS and service boundary

- RLS is enabled and forced on all four tables.
- Authenticated users receive scoped read access only when they have an active company membership and are the requester/approver or hold the specified finance/founder role.
- Browser clients receive no direct INSERT, UPDATE or DELETE privileges.
- `service_role` bypasses RLS and retains table DML in this proposal. That is a broad trust boundary, not protection against a compromised service-role credential. Before production, evaluate a dedicated restricted executor role and remove unnecessary direct DML.
- Server handlers must derive actor and company from verified authentication, re-check permissions and grants, and never expose privileged credentials to browser code, models or sandboxes.

## Mandatory release gates

1. Reconstruct the missing pre-migration schema baseline in a disposable PostgreSQL database.
2. Execute the SQL proposal against that baseline and verify syntax, foreign keys, triggers, grants, RLS and rollback behavior.
3. Add database tests for tenant isolation, denied client writes, immutable records, invalid transitions, idempotency conflicts, concurrent claims, stale fencing generations, expired leases, approval expiry and event atomicity.
4. Add trusted operation-creation and approval-submission handlers with actor, membership, grant and maker-checker validation.
5. Persist a versioned required-postcondition manifest bound to the action digest and policy version.
6. Add a trusted reconciliation handler that distinguishes confirmed no-effect, completed-with-effect and unresolved outcomes. Never retry unresolved outcomes.
7. Review read policies for sensitive payload/evidence disclosure and assess a narrower executor role.
8. Run Supabase security advisors and review grants, policies, function ownership and `search_path`.
9. Obtain successful CI/build evidence and human security review.
10. Only then generate a timestamped migration and validate it in a disposable environment. Production remains out of scope until separately authorized.

## Verification status

- The existing JavaScript action-security tests previously passed 8/8 in an isolated scratch directory; these SQL additions do not change that test surface.
- The SQL has **not** been executed in PostgreSQL. No SQL syntax, RLS, grant, concurrency or rollback validation is claimed.
- No production database schema/data, purchase, payment, journal, inventory or external action was changed or executed.
- No agent runtime or autonomous execution endpoint is connected.
