# Palma Agent Security Reference Implementation

Status: deterministic reference primitives; not yet connected to an autonomous agent or production action endpoint.

## Scope

This increment adds reusable server-side building blocks for the five controls in Home's Portfolio Agent Security Standard. It deliberately adds no LLM provider, agent framework, MCP server, new credential, production database table or autonomous execution path.

## Existing enforcement reused

Palma already has server-derived Supabase sessions, company membership checks, PostgreSQL RLS, a namespaced permission catalogue, company-scoped grant snapshots, server-side permission evaluation, maker-checker checks and deterministic finance/procurement functions. The new module supplements these controls; it does not replace them. The action-contract module is not an authorization engine.

## Implemented primitives

| Control | Palma primitive | Scope |
|---|---|---|
| Separation of authority | Existing membership/grant/policy layers; company and actor in action envelope | Envelope identifies scope; server policy and RLS must authorize it |
| Observation-bound actions | validatePalmaAgentObservation | Rejects changed resource or policy versions |
| Reconciliation instead of replay | classifyPalmaAgentRecovery | Blocks pending/unknown retries; retry requires authoritative no-effect confirmation |
| Exact-call approvals | Canonical SHA-256 action digest and validatePalmaAgentApproval | Binds approval to exact action, scope, requester, expiry and distinct checker |
| Evidence-gated completion | verifyPalmaAgentCompletion | Requires trusted passing verification and evidence reference for every postcondition |

Action arguments accept only JSON-safe values. Numbers must be safe integers; money/decimals should be integer minor-unit strings. Changes to company, actor, permission, action, resource, arguments, versions, idempotency key or expiry change the digest.

## Mandatory integration contract

1. Derive actor, company and role from trusted server authentication; never trust client-supplied identity.
2. Load grants from the trusted server repository and call evaluatePalmaPermission. Never accept model/client grants or approvals.
3. Persist immutable action envelope, digest, operation ID and idempotency key with durable database constraints and RLS.
4. Re-read resource and policy versions immediately before execution.
5. Load approval from trusted storage and validate digest, approver identity, expiry, permission and maker-checker rules.
6. Execute through a narrow server service; never expose service-role credentials to a browser, model or sandbox.
7. Reconcile authoritative database/provider state after timeouts before retrying.
8. Generate verification results from trusted database/provider reads, not model-authored claims.
9. Record actor, agent identity, digest, policy decision, approval, operation state, result and evidence reference.
10. Keep purchase approval, supplier verification, payments, financial posting and legal/tax rule activation behind independent domain controls.

## Explicit limitations

- No autonomous agent is connected or enabled by this PR.
- No purchase, invoice, journal, payment, refund or inventory mutation is executed.
- No Supabase migration or durable operation/approval/evidence store is included.
- The recovery classifier cannot establish provider truth; the caller must reconcile against the authoritative system.
- The completion gate validates trusted verifier output structure; it cannot prove the verifier itself is correct.
- These helpers are not production authorization until integrated into server-side handlers and tested with database/RLS/concurrency controls.

## Verification

Run `npm run test:agent-security`. The tests cover digest stability and mutation sensitivity, malformed actions, approval substitution/expiry/maker-checker failures, stale state, uncertain-operation recovery and missing completion evidence.

## Next milestone

Integrate one low-risk internal draft-only workflow through request → policy → durable operation → execution → reconciliation → evidence. Do not start with payments, supplier commitments, PO approval or journal posting. Production integration remains blocked until reviewed migrations, scratch-database RLS tests, concurrency/idempotency tests and human release approval exist.
