# PALMA Core v4 — Registry Administrator Bootstrap Runbook

**Status:** Design and release gate only. No administrator has been provisioned. No production SQL has been run.

## Purpose

Provision the first company-scoped registry administrators without deriving authority from a membership role, founder title, application UI, AI recommendation, or the existence of a service-role key.

The bootstrap is a one-time governance operation. It is not a routine application endpoint and must never be exposed through a browser, public API, ordinary server action, or AI agent.

## Non-negotiable controls

1. **Explicit named principals:** identify each administrator by immutable Supabase Auth user UUID and confirm that the account belongs to the intended human using an out-of-band identity check.
2. **Active membership:** each candidate must be an active member of the exact company at the time of provisioning.
3. **Two-person authorization:** one operator prepares the bootstrap manifest; a different authorized human reviews and approves it. Neither operator may approve their own preparation.
4. **Least privilege:** provision `can_propose` and `can_approve` separately. Do not grant both capabilities by default. A proposer and approver must be distinct people for each permission change.
5. **No implicit founder elevation:** founder_a, founder_b, finance, operations and other membership roles receive no registry-administration capability merely because of their role.
6. **Append-only evidence:** preserve the approved manifest, operator identities, company UUID, target user UUIDs, exact capability flags, reason, timestamp, SQL execution result and resulting grant IDs in a restricted audit location.
7. **One-time controlled execution:** use a reviewed, parameterized script from a trusted operator environment. Do not paste service-role credentials into chat, source code, SQL files, browser tools or CI logs.
8. **Verify and stop:** read back the resulting rows and verify exact company, user, capability flags and grant versions. Any mismatch means stop and revoke through a separately reviewed append-only revocation event.

## Required manifest

The signed/reviewed manifest must contain:

- change ticket / approval reference;
- company UUID;
- each candidate's Supabase Auth user UUID;
- independently verified human identity reference (do not store unnecessary identity documents);
- requested capability: proposer, approver, or both only when separately justified;
- business reason and scope;
- preparer identity and timestamp;
- independent approver identity and timestamp;
- expected initial grant version;
- expiry/review date for the administrative assignment.

The manifest must not contain passwords, access tokens, service-role keys or other secrets.

## Execution sequence

1. Confirm the registry schema has been installed only in a disposable environment and has passed its security, privilege, concurrency and rollback gates.
2. Obtain a fresh read-only company-membership check using the human's authenticated session; confirm the target UUID is active in the exact company.
3. Obtain independent approval of the complete manifest.
4. Review the exact SQL/script diff and verify that it inserts only the approved rows into `palma_registry_admin_grants`. It must not modify membership, business roles, permission grants, or company data.
5. Execute once from the trusted operator environment with a transaction and explicit expected-state assertions. The runtime must not accept arbitrary actor IDs from a client.
6. Record the transaction result and grant IDs in the restricted governance record.
7. Read back the rows using a separate read-only query and compare every field with the approved manifest.
8. Test proposer-only and approver-only boundaries in disposable tests. Verify self-approval and unauthorized application fail.
9. Schedule a periodic access review. Changes and revocations must use the registry's proposal/approval workflow, not UPDATE or DELETE.

## Critical trust-boundary issue in the current proposal

The current proposal RPCs accept `p_actor_id` as an argument and are callable by the service-role database principal. PostgreSQL cannot infer the human caller from a service-role JWT in the same way it can from an end-user JWT. Therefore, **the actor UUID parameter is not cryptographic proof of human identity**.

Before runtime activation, the trusted server boundary must authenticate the cookie-bound human, resolve active company membership, and bind the verified user UUID to the command. The RPC must be reachable only through that trusted server boundary. Prefer a design that makes actor binding verifiable at the database boundary (for example, a narrowly scoped transaction context set by a trusted gateway with a non-forgeable mechanism); do not mistake a client-supplied UUID or a service-role secret for human authentication. Test that no browser caller or alternate server route can spoof another actor.

If this actor-binding guarantee cannot be demonstrated, do not bootstrap administrators and do not activate the registry.

## Stop conditions

Stop without writing if any of the following is true:

- the production schema has not passed definition-level baseline comparison and reviewed migration replay;
- the registry SQL has unresolved SECURITY DEFINER, owner, search_path, grant, RLS or Data API exposure findings;
- either operator identity or independent approval is missing;
- a candidate is not an active member of the target company;
- a candidate's identity cannot be confirmed;
- the exact manifest does not match the SQL parameters;
- the actor-binding trust boundary is unresolved;
- rollback/revocation and audit verification have not passed in disposable PostgreSQL.

## Current decision

No initial registry administrator is selected or provisioned by this runbook. That decision requires an explicit company-governance approval after the technical gates are closed.
