# PALMA Core v4 — Transaction Authority Contract

**Status:** Engineering contract. No production command has been wired to the proposed registry.

## Objective

Make authorization inseparable from the state transition it protects. A successful preflight evaluation is not sufficient for a high-risk write.

## Command boundary

Every mutating domain command must receive a server-resolved principal and a typed command payload. It must not accept any of the following as authority from a browser or agent:

- actor/user ID;
- company/tenant ID as an authorization fact;
- role or permission list;
- grant snapshot or policy version;
- approval evidence or executor identity;
- a client-computed `allowed` boolean.

The server resolves the authenticated human using the cookie-bound Supabase session, then resolves active membership for the exact company. Company scope is derived from this trusted context and cross-checked against the target resource.

## Required transaction sequence for high-risk commands

The database command must perform these steps in one PostgreSQL transaction:

1. Lock the company's policy-version row with `SELECT ... FOR UPDATE` (or use an equivalent serializable/optimistic concurrency design with a mandatory commit-time version check).
2. Read current grant and revocation state for the actor, role, permission and company. Do not use a cached snapshot for a high-risk write.
3. Verify the actor remains an active company member.
4. Verify an explicit applicable allow exists and no applicable deny exists. Unknown permission, missing registry, malformed state or stale policy means deny.
5. Verify authoritative approval evidence from the database, bound to the exact company, command/resource, payload digest and policy version. Do not accept a browser-supplied approval object.
6. Enforce maker/checker and, where required, an independent executor.
7. Recheck resource state and all domain invariants under the same transaction.
8. Apply the business mutation and append the audit event.
9. Commit the business mutation, policy-version observation and audit evidence atomically. Any exception must roll back all writes.

A revocation transaction and a protected command must contend on the same policy-version lock. If revocation commits first, the command must observe the new version and deny. If the command obtains the lock first and commits, it is ordered before revocation. There must be no interval in which a command commits using an authorization decision known to be stale.

## Approval binding

Approval records must bind to:
- company ID;
- domain and command identifier;
- resource ID;
- canonical payload digest (including amount, currency, counterparty and line items where relevant);
- policy version at proposal time;
- proposer, approver and executor identities;
- approval status, timestamp and reason.

Any material payload change invalidates the approval and requires a new approval. A generic `approved=true` flag is never sufficient.

## Initial vertical slice

Implement the first end-to-end command only after the RPC actor-identity issue in the v3 proposal is resolved. Recommended order:

1. A low-risk, reversible procurement request draft command to prove server principal, company scoping, explicit grants, audit event and rollback.
2. A purchase-order approval/issuance command to prove payload-bound maker-checker and transactional policy locking.
3. A journal approval/posting command to prove three-person separation where configured, balanced journal invariants and append-only posting.

Do not begin with payment execution or irreversible external side effects.

## External side effects

A database transaction cannot atomically commit with an external bank, payment gateway, email provider or webhook receiver. Use a transactional outbox:

- write the business state transition and outbox event in the same DB transaction;
- dispatch asynchronously with a stable idempotency key;
- verify signed provider callbacks and replay protection;
- reconcile provider state against PALMA's ledger;
- record failures and retries without duplicating the business effect.

Never call an external payment API before the authorization and local transaction have committed.

## Concurrency and rollback test matrix

The disposable PostgreSQL suite must prove:

| Scenario | Required result |
|---|---|
| Revocation commits before command obtains policy lock | Command denied |
| Command obtains lock before revocation | Command may commit first; revocation follows |
| Two approvers act on one proposal concurrently | Exactly one terminal decision |
| Two applies race on one proposal | One application and one policy-version increment |
| Two different proposals race on same expected version | At most one succeeds; other is stale |
| Payload changes after approval | Command denied |
| Executor equals proposer or approver | Command denied |
| Failure after domain write but before audit/outbox insert | Entire transaction rolls back |
| Failure after outbox insert but before commit | Domain and outbox both roll back |
| Retry after committed command | Idempotent result; no duplicate mutation |
| Registry unavailable or malformed | Fail closed |
| Cross-company resource | Denied without leaking resource data |

Use separate database sessions and deterministic barriers; sequential unit tests are not evidence of race safety.

## Critical issue found in the v3 candidate

The current SECURITY DEFINER mutation RPCs accept `p_actor_id` and are executable by `service_role`. A service-role JWT does not prove which human initiated a call. A trusted server route can bind the actor after validating the cookie session, but the SQL function itself currently trusts the supplied UUID.

Before any runtime integration, change the mutation RPC contract so the database can verify the end-user identity (for example, invoke through the authenticated user's JWT and assert `auth.uid() = p_actor_id`, while retaining SECURITY DEFINER only for the narrowly scoped internal writes). Keep the snapshot read on the server-only service-role path if necessary. Remove service-role execution from human mutation RPCs unless a separately verifiable actor-binding mechanism exists. Add negative tests proving that a caller cannot submit another user's UUID.

## Release gates

- Candidate SQL and actor-binding design reviewed.
- Database role grants, function owner, fixed search_path, RLS and Supabase Data API exposure verified.
- Definition-level reconstruction against a fresh production catalog export.
- Disposable PostgreSQL race, payload-binding, idempotency and rollback tests pass.
- Server-only code uses the authenticated human identity and derives company scope.
- No service-role key or privileged result reaches client bundles, browser responses or logs.
- Production migration and activation require a separate explicit approval after all gates pass.
