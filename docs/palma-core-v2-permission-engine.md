# PALMA Core v2 — Permission and Policy Engine

**Status:** Permission catalogue, deterministic evaluator and strict Core v3 grant-snapshot validation are implemented as foundations. No permission grants are provisioned and no application write path has been migrated to this evaluator yet.

## 1. Security model

PALMA authorization is evaluated across three independent layers:

1. **Identity and organisation context:** `resolvePalmaPrincipal()` verifies the Supabase user and active company memberships using the authenticated cookie-bound session.
2. **Application permission policy:** `evaluatePalmaPermission()` checks a trusted, server-loaded, company-scoped grant snapshot and any required independent approval evidence.
3. **Database and domain enforcement:** PostgreSQL RLS, constraints, triggers and domain transaction invariants remain authoritative independent controls.

An application-level ALLOW does not override a database DENY. An application-level DENY should stop the operation before it reaches the database.

## 2. Permission identifiers

The canonical catalogue is `src/lib/platform/server/permission-catalog.json`. Identifiers are namespaced by domain and action, for example:
- `procurement.request.create`
- `procurement.purchase_order.create`
- `finance.chart_of_accounts.manage`
- `finance.journal.draft`
- `finance.journal.approve`
- `finance.journal.post`
- `inventory.movement.record`
- `documents.record`
- `audit.events.read`

Each catalogue entry identifies its domain resource, corresponding current RLS table operations where applicable, risk classification and approval requirement.

**Catalogue entries are not grants.** Every entry currently has `implementationStatus: catalog_only_no_role_grants`. No role or user is granted an action by virtue of having a membership role.

## 3. Grant contract

The pure evaluator accepts a grant snapshot supplied by trusted server-side code. A grant is scoped to:
- One company.
- One exact permission identifier.
- One subject: a user or one of the current membership roles.
- An explicit `allow` or `deny` effect.
- An active flag and optional validity interval.

Explicit deny takes precedence over allow. Missing, inactive, expired, malformed or non-matching grants result in denial. No wildcard permission, wildcard company or implicit founder superuser is implemented.

The evaluator requires both the authorised company context and the resource's company ID. They must match exactly. The resource company ID must come from a server/database-derived record or a validated command payload, not from a client assertion.

Core v3 now validates immutable, versioned, company-scoped snapshots and rejects malformed records, duplicate subjects, mismatched policy versions and snapshots older than 30 seconds. No grant storage table, trusted repository, policy administration UI or grant-management API is implemented. Do not pass snapshots supplied by a browser/client to the evaluator. The evaluator remains a tested policy primitive, not a production authorization gate.

## 4. Approval and separation of duties

Permissions can require:
- No approval.
- Maker-checker approval, with distinct requester and approver.
- Maker-checker plus independent executor, with requester, approver and executor all distinct.

Journal posting is catalogued with the strongest three-person separation. Approval evidence is bound to the exact company, permission and resource ID; the acting approver must match the authenticated principal for checker actions, and the executing principal must match the independent executor for posting. The evidence must be loaded and verified by trusted server-side code; caller-supplied approval JSON is not proof of approval.

This evaluator checks identity separation only. It does not replace the existing procurement authority, budget, transaction-state, accounting-period, ledger-balance or database trigger checks.

## 5. Current production evidence versus future grants

The production metadata snapshot records 85 RLS policies over 25 tables. These policies are table/operation-specific and sometimes include requester, creator, reviewer, state or company predicates. The current policy SQL is retained in `docs/production-schema-snapshot/policies.json`; `docs/palma-core-rls-permission-crosswalk.json` links catalogue actions to the matching policy evidence without converting those policies into application grants.

The permission catalogue maps proposed business actions to relevant database operations where known. It does not automatically translate SQL role lists into application grants. Before grants are provisioned, each permission needs an approved role/individual mapping, negative tests and a documented relationship to its RLS policy and domain invariants.

## 6. Tests

`scripts/platform-permission.test.mjs` covers:
- Unique, namespaced catalogue IDs and the absence of implicit grants.
- Explicit role and user grants.
- Default deny and inactive/expired grants.
- Deny-overrides-allow.
- Company and resource tenant isolation, including mandatory resource-company context and ambiguous-membership rejection.
- Unknown permissions and unavailable policy data.
- Maker-checker and three-person journal-posting separation.
- Invalid principal and policy evaluation time.

The suite is included in `npm test`.

## 7. Not implemented / release gates

- Persistent trusted grant retrieval and atomic policy versioning.
- Grant administration and approval workflow.
- Full action-by-action role mapping from current RLS and business duties.
- Resource-specific authorization adapters for every server action.
- Delegation, temporary elevation and service/agent principals.
- End-to-end negative tests against a faithful disposable PostgreSQL 17 reconstruction.

No production schema, RLS policy, role, membership or grant has been changed.
