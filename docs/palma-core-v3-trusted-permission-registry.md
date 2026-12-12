# PALMA Core v3 — Trusted Permission Registry Design

**Status:** Contract and snapshot validation implemented. Persistence, administration and production authorization integration are intentionally not implemented until the production schema can be faithfully reconstructed and replayed.

## 1. Objective

Core v3 introduces a controlled source of truth for company-scoped permission grants. The registry must support explicit grants, explicit denials, expiry, revocation, immutable history, policy versioning and separation of duties.

It must not infer permissions from job titles, membership roles, UI visibility or AI-agent instructions.

## 2. Runtime contract implemented

- `createPalmaGrantSnapshot()` validates a complete server-loaded snapshot against the canonical permission catalogue.
- Snapshots are scoped to exactly one company and one policy version.
- Each grant has a stable ID, company, subject, permission, effect, active state, grant version and creation audit fields.
- Validity windows use canonical UTC timestamps and must have a positive duration.
- Revoked grants carry a revocation timestamp; an active grant cannot carry one.
- Duplicate grant IDs and duplicate subject/permission pairs fail closed.
- Unknown fields, permissions, roles, malformed timestamps and cross-company rows fail closed.
- The evaluator accepts a validated snapshot, checks its company and policy version, and rejects snapshots older than 30 seconds or timestamped in the future.
- Explicit deny overrides applicable allow grants.

The snapshot validator checks structure and consistency. It does **not** authenticate the database or caller. Only trusted server-side repository code may supply snapshot data. Never accept a browser-provided snapshot, grant array or approval object.

## 3. Proposed persistence model — design only

The production schema is not a reliable bootstrap yet. The following is a logical target, not a migration and not permission to alter production.

### A. Policy version

One row per company:
- company_id
- policy_version (monotonically increasing)
- updated_at
- updated_by

Every approved grant creation, change or revocation increments the company policy version in the same database transaction.

### B. Immutable grant definitions

- grant_id
- company_id
- subject_type: user or role
- subject_user_id (nullable)
- subject_role (nullable)
- permission_id
- effect: allow or deny
- valid_from / valid_until
- grant_version
- created_by / created_at
- reason / approval_reference

Exactly one subject column is populated. A role subject must match the current role vocabulary. A user subject must be a valid auth user. Company and permission identifiers are mandatory; wildcard subjects and wildcard permissions are prohibited.

Grant definitions are immutable. A changed grant is represented by a new version/record and an explicit revocation of the previous grant, not an in-place edit.

### C. Immutable revocation events

- revocation_id
- grant_id
- company_id
- revoked_by / revoked_at
- reason
- approval_reference

A grant can have at most one effective revocation event. Revocation is append-only; no deletion or reactivation. Regranting requires a new grant record.

### D. Grant change proposals and approvals

Grant creation, deny creation and revocation are consequential access-control changes. Use a proposal/approval workflow:
- proposer and approver must be different principals;
- a proposer cannot approve their own request;
- grant changes cannot silently increase the proposer's own authority;
- approvals bind to the exact company, proposed change, target subject and policy version;
- approval is consumed once and recorded immutably;
- policy version increments atomically with the approved change.

No founder, finance or operations role is automatically granted registry-administration authority. Those grants require a separate, explicit governance decision.

## 4. Transactional read contract

A trusted repository must load, in one consistent database transaction:
1. The company's current policy version.
2. All non-revoked grant definitions applicable to the company.
3. Revocation state.
4. The authoritative approval evidence for any sensitive command.

It then creates a snapshot with the matching policy version and server-side load timestamp. A partial read, version mismatch, database error or malformed row returns a denial/unavailable result; never an empty grant list interpreted as success.

For high-risk operations, the policy version should be rechecked at command commit time or the authorization and transaction should execute in one database transaction. A preflight permission check alone is vulnerable to a revocation race.

## 5. Cache and revocation semantics

The evaluator currently rejects snapshots older than 30 seconds. This is a temporary upper bound for the contract, not a promise that the future repository will cache data for 30 seconds.

- Low-risk reads may use a short-lived, company-scoped snapshot if invalidation is reliable.
- High-risk writes, approvals, posting, payments and permission administration should read current policy state inside the command transaction.
- Revocation must invalidate cached snapshots.
- A stale or unavailable registry must deny, not fall back to membership roles.

## 6. Database security requirements

Before any migration:
- Reconstruct the full current schema in disposable PostgreSQL 17 and compare definitions.
- Decide whether registry tables belong in a non-exposed schema or a carefully restricted exposed schema.
- Revoke default PUBLIC/anon access; grant only required privileges.
- Enable RLS and test every command path.
- Avoid SECURITY DEFINER unless a specific, reviewed requirement proves it necessary; if needed, constrain schema, search_path, EXECUTE grants and caller identity.
- Test that authenticated users cannot read or mutate other companies' grants, enumerate users, forge approvals, revoke grants, or elevate themselves.
- Audit append-only event protections, function privileges, policy-version concurrency and transaction rollback.

The Supabase Data API exposure setting and database grants must be checked separately from RLS.

## 7. Release gates

No production registry table or policy is created in this increment. The next implementation gate is a faithful disposable baseline and schema replay. Only after that should the grant tables, RLS and transactional repository be implemented and tested. Production deployment requires a separate explicit approval.
