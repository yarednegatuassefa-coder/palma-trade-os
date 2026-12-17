# Configurable purchasing authority policy engine

## Purpose

Delegated purchasing limits are company governance parameters, not application constants. The initial policy remains deliberately conservative while Palma operates with constrained launch capital.

## Launch policy

The migration seeds the current Founder B delegation as version 1 for each company with an active Founder B membership:

- ETB 2,000 maximum per purchase order.
- ETB 2,000 maximum aggregate commitments within one Founder A-defined related-transaction group.
- ETB 10,000 cumulative approvals per Founder B per Ethiopia-local calendar month.

The initiative envelope budget and commitment-group budget remain separate controls. Neither replaces the delegated per-order, per-group or monthly limit.

## Changing the policy

A company member with an authorised procurement role may submit a draft policy proposal. Only Founder A may activate it. Activation is prospective and effective-dated:

1. The proposer supplies transaction, related-group and monthly limits, rationale and effective time.
2. Founder A activates the proposal.
3. The previous policy is closed at the new policy's effective time.
4. New approvals use the policy effective at the moment of approval.
5. Each approved purchase order stores the policy ID and version used.
6. Activated policy terms cannot be edited; a change requires a new version.

The database serializes policy activation and purchase-order approval. A missing effective policy fails closed for Founder B approvals. The monthly aggregate continues to count the user's approved, dispatched, received and cancelled commitments in the Ethiopia-local calendar month; cancellation does not restore delegated capacity.

## Scope and limitations

- Policy is company-scoped and currently targets Founder B only. Additional roles require an explicit schema, approval-workflow and enforcement extension before they can receive delegated authority.
- Currency remains ETB. Multi-currency delegation is not enabled until FX conversion, exposure aggregation and budget semantics are tested.
- The policy engine does not automatically raise limits when revenue or cash balances increase. Founder A must deliberately approve a new version.
- Existing purchase orders retain their recorded policy snapshot; changing a policy does not rewrite historical approvals.
- The policy does not override initiative budgets, group budgets, supplier controls, cash availability or other approval requirements.

## Release control

This migration and UI are source-controlled changes only. Do not apply them to production until the complete production baseline is reconstructed, the full migration chain is rehearsed in staging, two-company RLS and concurrency tests pass, and a verified backup/restore procedure and migration window are approved.
