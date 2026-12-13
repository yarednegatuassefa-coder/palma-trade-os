# PALMA OS — Domain Foundation Programme v1

**Status:** contract foundation in review; not a production release  
**Parent:** PALMA OS platform architecture  
**Scope:** all thirteen first-class domains  
**Implementation branch:** `feat/palma-os-domain-foundation-program`

## Objective

Establish a common, enforceable foundation for every PALMA domain before building additional user interfaces or production workflows. This programme defines authoritative data ownership, domain commands, permission namespaces, event boundaries, dependencies and prohibited cross-domain writes.

The registry is a design and validation contract. It does not imply that listed commands, permissions, events or records are already backed by production tables or enabled grants.

## Thirteen domain foundations

| Domain | Authoritative responsibility | Foundation focus |
|---|---|---|
| Core | Identity, memberships, legal entities, permissions | Tenant context, membership and permission authority |
| Connect | APIs, connectors, webhooks and integration delivery | Signed ingress, idempotency, retries and reconciliation |
| Workflow | Process instances, tasks and approval decisions | Durable state machines, maker-checker and escalation |
| Governance | Policies, audit, risk and controls | Deny-by-default, SoD, immutable evidence and remediation |
| Documents | Document metadata, versions and retention | Private storage, integrity, access and legal hold |
| AI | Models, prompts, agents and execution records | Scoped tools, evaluations and human approval |
| ERP | Suppliers, procurement, inventory and operations | Operational records and controlled execution |
| Finance | Single authoritative ledger, AP, AR and treasury | Exact amounts, posting authority, reversal and reconciliation |
| Commerce | Prices, quotes, orders, fulfilment and returns | Commercial transaction lifecycle |
| CRM | Customer relationships, leads, opportunities, consent and service | Relationship authority and explicit Commerce handoff |
| People | Employee lifecycle, workforce and payroll interfaces | Sensitive HR access, lifecycle and local payroll boundaries |
| Intelligence | Market, risk and Regulatory Intelligence | Source provenance, reviewed obligations and impact assessments |
| Analytics | Metrics, semantic models, lineage and reports | Governed definitions, freshness and read-only analytical products |

## Shared event envelope

The initial pure validator requires:

- Contract version and globally unique event ID.
- Versioned event type and registered source/target domains.
- Company/tenant UUID and attributable human, service or agent actor.
- Correlation ID, optional causation ID and idempotency key.
- Occurrence timestamp, sensitivity classification and object payload.

This is a contract validator only. It is not yet an event bus, durable outbox, message broker or delivery guarantee. Production publication requires a transactional outbox, unique idempotency constraints, consumer inbox/deduplication, retry policy, dead-letter handling, schema compatibility and reconciliation.

## Non-negotiable domain boundaries

- Each domain owns its authoritative records and state transitions.
- Cross-domain interaction uses versioned commands/events or explicitly owned application services, never arbitrary direct table writes.
- CRM may publish a won-opportunity event; Commerce must independently authorize and create any quotation/order. A won opportunity is not an order.
- ERP owns supplier, procurement and inventory execution; Finance owns the authoritative accounting ledger.
- Finance postings originate from approved source events and are immutable after posting except through linked reversals/adjustments.
- Analytics reads governed data products; it does not mutate source records.
- Intelligence may recommend obligations and actions; Governance owns internal controls and business domains execute approved changes.
- AI can prepare, extract, classify and recommend; it cannot grant itself authority, approve transactions, post journals, move money or file statutory returns.
- Tenant scope is derived from the authenticated server-side principal, not trusted from caller payloads.
- Permission catalogue entries do not grant access. No automatic role grants are created by this programme.

## Domain dependency rule

Dependencies express permitted platform/service reliance, not permission to write another domain's tables. A dependency must be implemented through a stable contract and least-privilege service boundary. Cyclic dependencies require architecture review.

## Release gates for every domain

1. Named data owner and authoritative record inventory.
2. Explicit command contracts and permission identifiers.
3. Tenant-scoped authorization and negative cross-tenant tests.
4. Idempotency, concurrency, audit and rollback tests for state-changing commands.
5. Versioned event schemas, outbox/inbox semantics and replay protection where integration is used.
6. Private data handling, retention and evidence controls.
7. Disposable database replay and migration review before any production schema change.
8. End-to-end user journey and operational monitoring before production-ready status.

## Delivery waves

### Wave 1 — Shared transaction foundations
Core permission enforcement, Governance audit/policy, Workflow runtime contracts, Connect event delivery, Documents private evidence lifecycle.

### Wave 2 — Business transaction backbone
ERP procurement-to-receipt, Finance posting/reconciliation, Commerce quote-to-order-to-fulfilment, CRM-to-Commerce handoff.

### Wave 3 — Enterprise workforce and intelligence
People lifecycle, Analytics semantic/data products, Intelligence and Regulatory Intelligence obligations and impact review.

### Wave 4 — Governed AI and ecosystem
AI evaluation and scoped agent runtime, external portals, extension contracts and industry solution packs.

## Implementation evidence

- `src/lib/platform/domain-contracts.mjs` is the canonical pure-JavaScript contract registry and event-envelope validator.
- `src/lib/platform/domain-contracts.d.mts` exposes the TypeScript contract types.
- `scripts/palma-domain-contracts.test.mjs` verifies the thirteen-domain catalogue, dependency references, CRM/Commerce boundary, ledger ownership, AI authority restrictions and event-envelope validation.
- No database migration, permission grant, production deployment or live integration is part of this foundation increment.
