# Palma Durable Agent Transaction Control — Proposal

Status: schema and API proposals only. They are not migrations, have not been applied to any Supabase project, and do not enable agent execution.

## Why this remains a proposal

Palma's original pre-migration application-schema baseline has not been fully reconstructed. The live production database currently records nine migrations, but that is not sufficient evidence that a clean database can reproduce the complete application schema. Keep all SQL under `supabase/proposals/`; do not move it into `supabase/migrations/` or apply it to production.

The production inspection was read-only. It found no `palma_agent_*` tables. No production schema or data was changed.

## Durable records

| Table | Responsibility | Mutability |
|---|---|---|
| `palma_agent_operations` | Immutable action envelope, digest, tenant, actor, policy/resource versions, idempotency scope, state and executor lease | Identity immutable; controlled state transitions |
| `palma_agent_approvals` | Exact digest, requester, distinct approver, decision, reason, policy version and expiry | Append-only |
| `palma_agent_operation_events` | Ordered state, policy, execution and reconciliation history | Append-only |
| `palma_agent_evidence` | Independent verifier outcome for a postcondition and execution attempt | Append-only |
| `palma_agent_postcondition_manifests` | Versioned manifest header bound to the exact operation digest and policy version; records manifest digest and sealed state | Draft → sealed once; immutable thereafter |
| `palma_agent_required_postconditions` | Required postcondition IDs and the exact verifier ID/version expected for each check | Append-only; inserts blocked after manifest sealing |

The manifest digest is computed over the sorted postcondition ID, verifier ID, verifier version and required flag values. The database seal function recomputes the digest and refuses to seal a mismatched or empty manifest.

## Atomic execution API

The combined proposals define three `SECURITY INVOKER` functions. Execute permission is revoked from `PUBLIC`, `anon` and `authenticated`, and granted only to `service_role`.

- `palma_agent_claim_operation`: locks the operation row with `SELECT ... FOR UPDATE`; accepts only a non-expired `ready` operation; locks and compares the company's current permission-policy version; verifies the requester remains an active company member; checks canonical catalog risk/approval metadata; re-evaluates a currently effective allow grant and explicit-deny override against current user/role membership; requires a sealed manifest bound to the same operation digest and policy version; validates a current persisted exact-digest approval when required; increments execution attempt and fencing generation; assigns a bounded lease; and appends the claim event in the same transaction. The shared policy-version lock serializes claim validation against permission-change application. Because the service role is not granted direct table access to the policy-version table, the lock is obtained through the narrow `SECURITY DEFINER` helper `palma_agent_lock_current_policy_version(uuid)`, executable only by `service_role`; the helper exposes only the locked integer version.
- `palma_agent_complete_operation`: locks the operation row; verifies worker identity, current fencing generation and unexpired lease; loads the sealed manifest from trusted storage; requires passing evidence for every required postcondition from the current execution attempt and the verifier ID/version declared by the manifest; then marks success and appends the event in the same transaction. The caller cannot supply or omit the required postcondition set.
- `palma_agent_mark_unknown`: locks an abandoned operation; verifies the lease has expired; clears the lease; changes the state to `unknown_requires_reconciliation`; preserves the previous worker and fencing generation in the event; and appends the event atomically.

The API proposal removes the earlier `palma_agent_finish_execution` function, which could mark an operation successful without manifest-bound evidence, and removes the earlier duplicate expired-lease transition function.

Event sequence allocation is serialized through the operation-row lock, provided every writer follows the same locking protocol. Direct table writes outside the API can invalidate that assumption.

## Non-negotiable retry rule

An expired `executing` lease is not automatically reclaimed. The external action may have succeeded even if the worker lost its response. The sweeper moves it to `unknown_requires_reconciliation`; a trusted reconciliation handler must inspect authoritative provider/resource state. Retry is permitted only after confirmed no-effect, through `reconciled_no_effect`, reusing the original idempotency key.

## Approval and evidence boundary

- The approval table's composite foreign key binds approval to the exact operation digest, requester and policy version. The schema prevents self-approval.
- The claim function checks that a current, unexpired approved row exists when `approval_required` is true, the approver remains an active company member, and the approver's recorded approval permission still has an effective allow grant with no applicable deny.
- Approval creation still requires a trusted server handler to validate current membership, approver permissions, current grants, maker-checker rules and policy version.
- The sealed manifest prevents the completion caller from choosing a smaller required-check list at completion time.
- Evidence must match the manifest's verifier ID/version and the current execution attempt. The model cannot create approvals or verifier evidence.
- A trusted server must still establish that each verifier is authoritative and correctly implemented; the database cannot prove the verifier's external observation is truthful.

## RLS and service boundary

- RLS is enabled and forced on all six tables.
- Authenticated users receive scoped read access only when they have an active company membership and are the requester/approver or hold the specified finance/founder role.
- Browser clients receive no direct INSERT, UPDATE or DELETE privileges.
- `service_role` bypasses RLS and retains table DML in this proposal. That is a broad trust boundary, not protection against a compromised service-role credential. Before production, evaluate a dedicated restricted executor role and remove unnecessary direct DML.
- Server handlers must derive actor and company from verified authentication, re-check permissions and grants, and never expose privileged credentials to browser code, models or sandboxes.

## Disposable PostgreSQL integration tests

The existing `.github/workflows/ci.yml` production-baseline reconstruction job applies the schema, manifest and API proposals to its disposable PostgreSQL 17 instance. The integration tests cover:

- Composite foreign keys, manifest digest verification and one-way sealing.
- Exact approval and expiry checks.
- Required manifest presence before a worker can claim an operation.
- Current policy-version, active-membership, canonical permission metadata and effective grant checks at claim time.
- A stale operation created before a permission revocation cannot be claimed after the policy version advances.
- Evidence completeness, attempt binding and verifier ID/version matching.
- Successful completion and atomic event append.
- Expired-lease quarantine and stale-worker rejection.
- Append-only approval, event, evidence and manifest-item records.
- Rejection of postcondition additions after sealing and prevention of manifest reopening.
- Denied browser-role writes and tenant-scoped reads.
- Two independent PostgreSQL sessions competing to claim the same operation; exactly one must win.

GitHub Actions run 1049 completed successfully on commit `ab96e94a7ec3025279fc9b53505bace567ca3b47`, including the PostgreSQL 17 schema replay, manifest/API application, invariant tests, concurrent claim race, finance integration and full application verification. Earlier iterations exposed and corrected a missing composite foreign-key target and test-harness role/delimiter errors; those failures were in the disposable test path, not production.

## Trusted intake, approval and reconciliation proposal

The follow-on `palma_agent_trusted_intake_reconciliation_v1.sql` remains under `supabase/proposals/` and is applied only to the disposable PostgreSQL CI baseline. It adds three `SECURITY INVOKER` RPCs, executable only by `service_role`:

- `palma_agent_create_operation`: validates envelope bounds, persists the operation and initial event atomically, holds approval-required work in `awaiting_approval`, and returns the existing operation on same-key/same-digest replay. Reusing the key for a different digest is rejected.
- `palma_agent_submit_approval`: locks the operation; rechecks the current policy version; verifies the checker remains an active member with a current effective grant for the explicit approval-permission ID; enforces exact digest, independent checker, decision and expiry; records the approval-permission ID in immutable approval evidence; advances to `ready` or `rejected`; and records the event atomically.
- `palma_agent_reconcile_operation`: accepts only quarantined unknown operations and records a provider-authority label plus evidence reference. Confirmed no-effect becomes `reconciled_no_effect`; observed effect becomes `manual_review`; unresolved stays quarantined. It never retries or claims success.

These RPCs are persistence controls, not authorization by themselves. A future server-only handler must first derive the human and tenant from the cookie-bound Supabase session, load current membership and grant snapshots, evaluate the catalog permission, verify resource ownership/version, and then call the RPC with server-derived identities. The reconciliation adapter must obtain its result from an authoritative provider/resource query; model text is never evidence. The claim-time permission check closes stale-policy claims, but it does not eliminate a revocation race after a worker has claimed a lease. Any irreversible database mutation must recheck authorization and policy version inside the same transaction as the domain mutation; an external provider call needs its own just-in-time authorization and provider idempotency/reconciliation design. The server-only module `src/lib/agent-security/server/trusted-operation-handlers.ts` now exposes operation-request and maker-checker approval services. It resolves the human from the cookie-bound Supabase session, loads the current company grant snapshot, derives risk/resource/approval metadata from the permission catalogue, requires a server-only resource resolver for ownership/version checks, rejects sensitive argument keys, and invokes only the server-side RPCs. Approval authority is an explicit mapping in `approval-authority-map.json`; independent-executor permissions are deliberately rejected until a separate executor identity is persisted and verified. These are server library functions, not public HTTP routes; no agent runtime or business executor is wired.

## Mandatory release gates

1. Reconstruct and validate the missing pre-migration schema baseline in a disposable PostgreSQL database.
2. Keep the schema, manifest, API, concurrency and application checks green on every subsequent change.
3. Wire the server-only operation-request and maker-checker approval services to concrete domain resource resolvers. The services now verify the human session, tenant membership, current grants, resource ownership/version and explicit checker authority. Independent-executor permissions remain blocked.
4. Add a trusted provider reconciliation adapter and test no-effect, effect-observed and unresolved outcomes against authoritative state. Never retry unresolved outcomes.
5. Add restricted executor credentials/role; service-role table DML remains too broad for a production agent boundary.
6. Review read policies for sensitive payload/evidence disclosure.
7. Run Supabase security advisors and review grants, policies, function ownership and `search_path`.
8. Enforce final authorization/policy revalidation in the same transaction as every irreversible database command; claim-time validation alone cannot close a later revocation race.
9. Obtain successful application build evidence and human security review.
10. Only then generate a timestamped migration and validate it in a disposable environment. Production remains out of scope until separately authorized.

## Verification status

- Existing JavaScript action-security tests previously passed 8/8 in an isolated scratch directory.
- **GitHub Actions run 1094 passed all PostgreSQL jobs**, including the complete permission-registry/procurement sequence, trusted agent creation and checker approval, unauthorized actor/grant rejection, sealed-manifest evidence checks, tenant RLS, concurrent agent claim serialization, and stale-operation rejection after permission revocation.
- Run 1094 also passed lint, TypeScript type-check, the full Node test suite and the Palma application build. The corporate-site dependency install/build and CI provenance artifact upload were still running at last inspection.
- No SQL proposal has been applied to production.
- No production database schema/data, purchase, payment, journal, inventory or external action was changed or executed.
- No agent runtime or autonomous execution endpoint is connected.


## Current-policy revalidation and trusted server services

The server-only service functions are scaffolding for trusted domain routes, not a public endpoint or autonomous agent runtime. The resource resolver is deliberately injected so every domain must provide an authoritative company/resource/version lookup; no generic adapter trusts model-supplied resource ownership.

## Current-policy revalidation increment

The claim API now consults the live permission registry rather than trusting the operation's stored policy version alone. In one claim transaction it takes a shared lock on `palma_company_policy_versions`, requires exact version equality, confirms the requester still has an active membership, verifies risk and approval mode against `palma_permission_catalog`, requires an effective non-revoked allow grant for the requester's current user or role subject, and rejects any applicable effective deny. Permission changes use an exclusive lock on the same company policy row, so a concurrent change cannot slip between the claim's policy-version read and claim commit.

The disposable test fixture now seeds the agent permissions through the registry's own independent proposal/approval/application workflow. A separate final test creates an operation at policy version 6, revokes its grant through the registry, advances policy to version 7, and proves the old operation cannot be claimed. This remains CI-only proposal SQL; it does not establish a production deployment.
