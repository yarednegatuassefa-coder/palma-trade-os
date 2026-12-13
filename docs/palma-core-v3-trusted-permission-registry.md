# PALMA Core v3 — Trusted Permission Registry Design

**Status:** Snapshot contract implemented; candidate registry schema, controlled proposal/approval/apply functions and snapshot RPC are implemented as a proposal-only SQL artifact and have passed disposable PostgreSQL 17 tests against the reconstructed PALMA application schema. No production migration or business-command integration is enabled. A server-only repository foundation now resolves the caller's cookie-bound company membership, calls the service-role-only snapshot RPC, and validates the returned snapshot; it is fail-closed when `SUPABASE_SERVICE_ROLE_KEY` is unavailable. The repository is not yet called by transactional business commands or runtime-verified against the deployed Supabase project.

## 1. Objective

Core v3 introduces a controlled source of truth for company-scoped permission grants. The registry must support explicit grants, explicit denials, expiry, revocation, immutable history, policy versioning and separation of duties.

It must not infer permissions from job titles, membership roles, UI visibility or AI-agent instructions.

## 2. Runtime contract implemented

- `createPalmaGrantSnapshot()` validates a complete server-loaded snapshot against the canonical permission catalogue.
- Snapshots are scoped to exactly one company and its current monotonically increasing policy version. The evaluator does not pin that live counter to the initial value of 1.
- Each grant has a stable ID, company, subject, permission, effect, active state, grant version and creation audit fields.
- Validity windows use canonical UTC timestamps and must have a positive duration.
- Revoked grants carry a revocation timestamp; an active grant cannot carry one.
- Duplicate grant IDs and duplicate subject/permission pairs fail closed.
- Unknown fields, permissions, roles, malformed timestamps and cross-company rows fail closed.
- The evaluator accepts any positive, structurally valid company policy version; the version is monotonic and advances after each approved registry change. It checks exact company scope and rejects snapshots older than 30 seconds or timestamped in the future. The permission-catalogue/engine release version is a separate software concern and must not be confused with a company's live policy version.
- Explicit deny overrides applicable allow grants.

The snapshot validator checks structure and consistency. It does **not** authenticate the database or caller. Only trusted server-side repository code may supply snapshot data. Never accept a browser-provided snapshot, grant array or approval object.

## 3. Candidate persistence model — disposable proposal

The executable candidate is `supabase/proposals/palma_core_permission_registry_v1.sql`. It is deliberately outside `supabase/migrations`, so it is not picked up by normal migration deployment. CI applies it only to the disposable PostgreSQL 17 baseline. It has not been applied to production.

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

The candidate contains a canonical permission catalogue, company policy versions, explicit registry-administrator grants and revocations, permission grants and revocations, immutable change proposals, independent approvals and one-time application records. No Founder, Finance or Operations role is automatically a registry administrator. Initial registry administrators are not seeded; they require a separately controlled bootstrap decision. The SQL exposes a service-role-only snapshot function that returns active grants in the shape consumed by the TypeScript snapshot validator. The snapshot intentionally omits revoked historical grant rows; the append-only revocation table preserves that history, while grant versions allow a later regrant.

The proposal also applies append-only mutation guards, enables RLS on all registry tables, removes direct table privileges from `anon` and `authenticated`, restricts writes to controlled functions or the explicit trusted bootstrap path, and limits RPC execution to `service_role`. CI tests prove proposal, independent approval, application, policy-version increment, idempotent application, stale-proposal rejection, revocation, regrant with a new grant version, self-approval rejection, direct privilege boundaries and end-to-end compatibility between the SQL snapshot RPC and the TypeScript validator. This is disposable-environment evidence, not production security certification.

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

Before any production migration:
- Reconstruct the application schema in disposable PostgreSQL 17. The current CI replay now reproduces the captured 25 tables, 160 constraints, 102 indexes, 85 policies, six functions, six triggers and six default-privilege records, and passes a two-tenant RLS smoke test. This is structural replay evidence, not yet a byte-for-byte schema diff against a live production dump.
- Decide whether registry tables belong in a non-exposed schema or a carefully restricted exposed schema.
- Revoke default PUBLIC/anon access; grant only required privileges.
- Enable RLS and test every command path.
- Avoid SECURITY DEFINER unless a specific, reviewed requirement proves it necessary; if needed, constrain schema, search_path, EXECUTE grants and caller identity.
- Test that authenticated users cannot read or mutate other companies' grants, enumerate users, forge approvals, revoke grants, or elevate themselves.
- Audit append-only event protections, function privileges, policy-version concurrency and transaction rollback.

The Supabase Data API exposure setting and database grants must be checked separately from RLS.

## 7. Remaining release gates

- Complete a definition-level schema comparison against a fresh read-only production catalog export; the current replay proves structural counts and selected RLS behaviour, not exact live-schema equivalence.
- Review the candidate SQL, SECURITY DEFINER ownership, Supabase Data API exposure, grants and bootstrap administrator procedure.
- Configure `SUPABASE_SERVICE_ROLE_KEY` only in the server-side runtime, verify the repository against the deployed Supabase RPC, and confirm the secret is absent from client bundles and browser responses.
- Wire the server-only repository into domain command handlers; it currently exists as an isolated foundation and is not yet used to authorize writes.
- Integrate the evaluator with transactional domain commands. High-risk authorization and mutation must share a transaction or recheck the policy version at commit.
- Add concurrent apply/revocation race, restore and failure-rollback tests; stale-version and idempotency cases are already covered in disposable PostgreSQL CI.

No production registry table or policy has been created. The candidate remains outside the migration stream and production deployment requires a separate explicit approval.
