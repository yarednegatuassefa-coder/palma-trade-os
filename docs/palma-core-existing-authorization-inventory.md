# PALMA Core — Existing Authorization Inventory

**Evidence source:** Read-only production metadata snapshot dated 12 December 2026.  
**Purpose:** Inventory current authorization behaviour before designing a reusable permission service.  
**Important:** This is a description of existing database policies, not a new permission matrix or approval to change production.

## 1. Membership authority

The current `public.company_memberships` table contains:
- `company_id`, `user_id`, `role`, `active`, and standard identity/timestamp fields.
- A unique constraint on `(company_id, user_id)`.
- A foreign key to `companies(id)` and `auth.users(id)`.
- A role check constraint allowing exactly: `founder_a`, `founder_b`, `finance`, `operations`, `sales`, `read_only`.
- RLS enabled and one SELECT policy allowing an authenticated user to read only their own membership row.

The first PALMA Core principal resolver uses this existing authority. It does not change the table, roles or policy.

## 2. Existing RLS policy shape

The captured production schema contains 85 policies across 25 public tables.

- SELECT policies generally permit an active member of the row's company to read that company's row.
- INSERT and UPDATE policies vary by table and operation. Several operational tables permit founder_a, founder_b, finance, operations and sales; accounting and journal configuration is more restrictive.
- DELETE policies are generally restricted to founder_a.
- Purchase-order writes use a narrower role set: founder_a, founder_b, finance and operations.
- Accounting periods, chart of accounts and journal writes are restricted to founder_a and finance, with additional state/trigger controls for journal mutation.
- Approval and purchase-request updates include state/requester conditions in addition to role checks.
- The inventory immutability migration removes ordinary authenticated UPDATE/DELETE policy paths and adds a rejecting trigger; that migration must still be validated against the disposable baseline before production use.

## 3. Why this is not yet a reusable permission model

RLS policies are table- and command-specific. A role's access cannot safely be represented by a single broad label such as "finance can edit finance" or "operations can manage procurement" without inspecting:
- The exact table and operation.
- Row ownership and company scope.
- State-transition conditions.
- Trigger-enforced business invariants.
- Server-side checks in application routes and server actions.
- Maker-checker and delegated-authority constraints.

The `read_only` role is present in the membership vocabulary, but its effective access is a result of read policies and the absence of write permissions, not a separately granted application permission.

## 4. Core v1 implementation boundary

Implemented:
- Cookie-bound Supabase Auth user verification.
- Active membership retrieval under the user's authenticated session.
- Runtime validation against the captured role vocabulary.
- Fail-closed handling of malformed rows, unknown roles and duplicate active company memberships.
- Exact company-context resolution from the verified membership set.
- Adoption in the home workspace, PALMA OS control centre and capability catalogue.

Not yet implemented:
- Canonical permission identifiers and role-to-permission grants.
- Resource-level authorization service for every business domain.
- Delegated authority and time-bounded grants.
- Service principals and agent credentials.
- Central policy administration/versioning.
- Complete cross-tenant negative tests across every domain command.

## 5. Next design rule

Do not replace existing RLS with a broad central role map. The future Core permission service should provide a consistent server-side policy interface, while each domain retains its own invariants and PostgreSQL RLS remains an independent enforcement layer. Any policy consolidation requires a full inventory, disposable replay, role-based negative tests and explicit release approval.
