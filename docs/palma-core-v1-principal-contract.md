# PALMA Core v1 — Principal and Organisation Context Contract

**Status:** First reusable server-side extraction; partial foundation, not a complete IAM product.  
**Implementation:** `src/lib/platform/server/principal.ts` and `membership-policy.mjs`.

## Purpose

Provide one server-side method for PALMA applications to resolve the currently authenticated human and the active companies to which that person belongs. This replaces repeated, inconsistent membership queries across application routes.

## Source of authority

- Authentication is verified with Supabase Auth `getUser()` through the cookie-bound server client.
- Membership is read from `public.company_memberships` using the same authenticated session.
- The existing database policy `membership own row read` limits the authenticated user to their own membership rows.
- The existing company-membership table has a unique constraint on `(company_id, user_id)` and a checked role vocabulary: `founder_a`, `founder_b`, `finance`, `operations`, `sales`, `read_only`.
- Active company IDs are derived from the returned database rows. Client-supplied company IDs are never used to establish membership.

## Contract

`resolvePalmaPrincipal()` returns one of:
- `unauthenticated`: no authenticated user; routes may redirect to login.
- `authentication-unavailable`: authentication could not be verified; fail closed.
- `membership-unavailable`: the membership query failed or returned malformed/unrecognised data; fail closed.
- `no-active-membership`: authenticated user with no active company membership.
- `authorized`: verified user plus validated active membership records.

A valid membership contains the exact company ID, a role from the current database constraint and `active: true`. Duplicate active memberships for one company are rejected rather than choosing a role arbitrarily. `resolvePalmaCompanyContext(companyId)` authorises a requested company only by exact matching against this verified membership set; a caller-supplied ID never grants access.

## Explicit limits

This contract resolves identity and organisation context. It does **not** yet define a complete permission system, module entitlements, fine-grained resource access, service identities, delegated access or policy administration. A role string is not permission by itself. Domain services and RLS remain responsible for action-level authorization.

No service-role client is used. No production schema, RLS policy, membership record or database grant is changed.

## Adoption

The home workspace, PALMA OS control centre and capability catalogue use this resolver. New server routes and server actions should use this contract rather than writing their own authentication/membership query. Company-specific operations should use `resolvePalmaCompanyContext(companyId)` before domain work. Before migrating more workflows, add action-specific permission contracts and negative tests.

## Tests

`scripts/platform-principal.test.mjs` covers known roles, inactive memberships, malformed records, unknown roles, duplicate company rows and exact company lookup. The test is included in `npm test`.

## Next Core milestones

1. Define permission vocabulary and role-to-permission policy from actual business duties, not assumptions.
2. Add company-scoped authorization helpers for read and command operations.
3. Add tests for cross-company access, inactive membership, least privilege and role changes.
4. Extract service-principal identity separately from human identity.
5. Add time-bounded/delegated authority and policy versioning only when supported by approved schema and workflows.
