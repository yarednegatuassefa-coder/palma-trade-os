# PALMA Workflow — Durable Runtime Foundation v1

**Status:** durable persistence proposal and disposable PostgreSQL integration tests; not production-ready.

## Purpose

PALMA Workflow owns process definitions, instances, tasks, approval routing, deadlines, retries and escalations. Business domains retain ownership of their records. Workflow coordinates commands; it does not become the system of record for ERP, Finance, CRM or Commerce.

## Implemented foundations

### Deterministic command policy

- Start, task claim/completion, approval submission, approval/rejection, cancellation, timeout and escalation policy evaluator.
- Exact expected-version checks.
- Payload-and-actor-bound idempotency fingerprints in the pure evaluator.
- Task completion restricted to the current assignee and approval submission restricted to the completing actor.
- Maker-checker separation, deadline-gated timeout/escalation policy, terminal-state protection.
- TypeScript declarations and unit tests.

### Durable database proposal

File: `supabase/proposals/palma_workflow_runtime_v1.sql`

- Company-scoped immutable workflow definitions and versioned definition references.
- Company-scoped workflow instances and task records with composite tenant foreign keys.
- Authenticated actor identity derived from `auth.uid()`; no caller-supplied actor ID.
- Active company membership verified server-side by SECURITY DEFINER command functions.
- RLS member-read policies; direct authenticated table writes revoked.
- Version-locked state transitions using `SELECT ... FOR UPDATE`.
- Idempotency receipts keyed by company, actor and idempotency key; command type, workflow and exact JSONB payload are compared on replay.
- Immutable workflow event and decision records.
- Transactional outbox row written in the same database transaction as state, receipt and event.
- Outbox lease/attempt/delivery fields reserved for a future dispatcher.

### PostgreSQL verification

File: `tests/postgres/workflow-invariants.sql`

CI applies the proposal after the disposable production-schema reconstruction and CRM proposal, then checks:
- Definition and instance creation, create replay and task lifecycle.
- Maker-checker separation and independent approval.
- Command replay and idempotency-key payload mismatch rejection.
- Version progression, immutable decision/event records and matching outbox events.
- Direct-write denial and cross-tenant read isolation.
- Transaction rollback behaviour for command execution.

## Explicit security and runtime boundaries

This is not yet an authorization-complete production service. The database command layer currently verifies authenticated active company membership and enforces workflow ownership/assignee/maker-checker rules. It does **not** yet call the PALMA Core permission snapshot/policy evaluator. Do not wire high-risk business commands to it until Core permission checks and policy-version binding are integrated.

The SQL proposal currently implements interactive commands: start, claim, complete, submit for approval, approve, reject and cancel. Timeout/escalation exist in the pure policy evaluator but do not yet have durable timer-worker RPCs. The outbox is written atomically, but there is no dispatcher, lease-claim routine, retry policy, dead-letter process or consumer reconciliation yet.

The outbox dispatcher must use atomic row claiming with leases and fencing tokens; consumers must be idempotent. Approval evidence must bind the exact workflow, resource, decision, actor and policy version. Cross-domain business effects must be invoked through domain-owned command handlers, never by Workflow directly mutating ERP/Finance/CRM/Commerce records.

## Next engineering gates

1. Integrate Core permission checks and policy-version snapshot into every mutating workflow command.
2. Add durable timer scheduling, timeout/escalation commands, lease fencing and race tests.
3. Add outbox claim/ack/retry/dead-letter/reconciliation functions and idempotent consumer contracts.
4. Add true multi-session PostgreSQL concurrency tests for competing task claims, approvals and stale commands.
5. Wire one low-risk business process through a domain-owned handler; high-risk actions require explicit permission and maker-checker policy.
6. Reconcile this proposal against a complete, reviewed production schema baseline before any migration decision.

No production schema, data, permissions, role grants or deployment are changed by this proposal.
