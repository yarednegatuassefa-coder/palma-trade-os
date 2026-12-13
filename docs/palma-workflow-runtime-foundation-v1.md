# PALMA Workflow — Runtime Foundation v1

**Status:** deterministic command-policy foundation; persistence and production runtime are not implemented.

## Purpose

PALMA Workflow owns durable process definitions, instances, tasks, approval routing, deadlines, retries and escalations. Business domains retain ownership of their records. Workflow coordinates authorized commands; it does not become the system of record for ERP, Finance, CRM or Commerce.

## Implemented in this increment

- Deterministic command evaluator for start, task claim/completion, approval submission, approval/rejection, cancellation, timeout and escalation.
- Optimistic concurrency through an exact expected-version check.
- Idempotency-key replay detection.
- Task completion restricted to the current assignee.
- Maker-checker separation: the requester cannot approve or reject their own request.
- Deadline-gated timeout and escalation.
- Terminal-state protection and fail-closed validation.
- TypeScript declarations and automated unit tests.

## Deliberate limits

This evaluator is pure and stateless. It does not persist instances, authorize permissions, authenticate actors, schedule timers, publish events or guarantee exactly-once delivery. A production command handler must derive the actor from the authenticated server principal, load tenant-scoped state, evaluate current Core permissions, and atomically commit:

1. Version-checked workflow state.
2. Idempotency receipt bound to command type and payload hash.
3. Append-only decision/audit record.
4. Transactional outbox event.

The database transaction must lock or compare-and-swap the workflow version. Duplicate command keys with a different payload must be rejected, not treated as a successful replay. Timer workers must use leases and fencing/version checks so delayed jobs cannot overwrite newer state. Approval evidence must be bound to the exact workflow, resource, decision and policy version.

## Next engineering gates

1. Add proposal SQL for tenant-scoped workflow definitions, instances, tasks, approvals, command receipts and outbox.
2. Enforce RLS and authenticated actor binding; no client-supplied company or actor authority.
3. Add PostgreSQL concurrency tests for competing task claims, approvals, timeout races and duplicate payload mismatch.
4. Wire one business workflow through a domain-owned command handler.
5. Add operational timer workers, retries, dead-letter handling and reconciliation.
6. Only after a complete baseline and explicit approval, consider production migration.

No production schema, permissions, role grants or deployment are changed by this increment.
