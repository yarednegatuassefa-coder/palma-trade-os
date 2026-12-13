# PALMA Core v5 — Transactional Procurement Request Command

**Status:** Proposal-only SQL command and procurement UI RPC cutover are implemented on the Core v4 branch. The command has not been applied to production, and the UI change has not been deployed. Disposable PostgreSQL 17 CI is the release gate.

## Purpose and scope

The first business command is deliberately narrow: create one unapproved, reversible purchase-request draft. It does not submit, approve, issue a purchase order, reserve stock, create a payable, post a journal or move money.

The canonical resource remains `public.purchase_requests`. The command does not create a second procurement system of record.

## Authority sequence

1. The authenticated RPC receives a requested company ID, actor ID, purpose, ETB estimate and idempotency key.
2. The database binds the actor to `auth.uid()`; a client-supplied UUID cannot impersonate another person.
3. The prepare function resolves an active membership for the exact company and checks the same role allowlist as the captured purchase-request INSERT policy: `founder_a`, `founder_b`, `finance`, `operations`, `sales`.
4. It obtains a shared row lock on that company's `palma_company_policy_versions` row. Permission grant application/revocation takes an exclusive lock on the same row. Therefore a command and a revocation serialize: either the command commits under the old grant before revocation, or it observes the revocation and is denied.
5. It checks active explicit `procurement.request.create` grants for the user and their exact company role. Applicable explicit deny wins. Missing registry state, missing grants, expired grants and revoked grants deny.
6. An advisory transaction lock scopes idempotency to company, actor, command and key. Reusing a key with the same payload returns the original request; reusing it with a different payload fails.
7. The command inserts a draft request and an immutable command receipt in the same transaction. The existing purchase-request decision trigger still checks actor identity and draft/unapproved state. Any failure rolls back both writes.

## Database enforcement boundary

The current production INSERT policy is role-based and permits the five roles listed above. A direct browser insert would bypass the new explicit permission registry. The proposal therefore revokes direct `INSERT` on `purchase_requests` from `authenticated` and exposes one narrow authenticated RPC.

The RPC is SECURITY DEFINER with a fixed search path. Its prepare helper explicitly reproduces the captured active-membership and role predicate before it performs the insert; it also checks the explicit permission grant and holds the company policy-version lock until transaction completion. The existing table RLS remains enabled for other operations, and existing SELECT/UPDATE/DELETE permissions are not changed by this proposal. Because the command function executes with its owner privileges, the INSERT RLS policy itself is not the enforcement layer for this one write; the command's database-side membership/role check is. This is intentional and must remain covered by parity tests whenever the original RLS policy changes.

Trusted service-role access remains privileged and must never be exposed to a browser. The human command RPC is not executable by `service_role`.

## Idempotency and audit

`palma_domain_command_receipts` records company, actor, fixed command ID, idempotency key, canonical payload, resulting request ID, policy version and timestamp. The table is private and append-only. It is not a replacement for the broader audit-event system.

## Required tests

- Authenticated actor spoofing is rejected.
- Only an active member of the exact company and a role allowed by the captured INSERT policy may create a request.
- A missing or revoked explicit permission denies.
- Explicit deny overrides allow.
- Direct authenticated INSERT is revoked.
- The request is created as `draft`, with the authenticated actor as `requested_by`, and no approval identity/timestamp.
- The original request ID is returned for an identical retry.
- Reusing an idempotency key with a changed payload is rejected.
- Cross-company attempts fail.
- The command receipt and request roll back together on failure.
- A two-session command/revocation race proves that both serialize on the same policy-version row.

## Release gates

- Apply only in disposable PostgreSQL until the full migration baseline and Supabase runtime compatibility are established.
- Verify the exact live production policy, trigger, grants and function-owner behavior before preparing a production migration.
- Replace the browser's direct insert with the RPC in the same release as the database change; deploying either side alone breaks request creation.
- Provision no permission grant automatically. The company must complete the separate controlled registry-administrator bootstrap and approve an explicit grant first.
- No production migration, grant bootstrap, environment change, merge or deployment is authorized by this proposal.
