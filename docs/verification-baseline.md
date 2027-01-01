# Palma Verification Baseline

**Baseline date:** 2027-01-01  
**Status:** Initial documentation baseline; timings and current pass rates are not measured.  
**Authority:** Repository AGENTS.md, business rules, database policies and founder approval limits remain controlling.

Shared method: [Portfolio Agent Verification Loop](https://github.com/yarednegatuassefa-coder/home/blob/agent-verification-loop-2027/standards/agent-verification-loop.md), proposed in Home PR #73 and not yet merged.

## Critical workflows and invariants

| Priority | Workflow | Required invariant | Evidence |
|---|---|---|---|
| P0 | Journal posting | Debits equal credits; posting is authorized, atomic and idempotent | Independent arithmetic/property tests, database integration, authorization-negative tests |
| P0 | Monetary calculations | ETB values use exact decimal/minor-unit semantics; no binary floating-point drift | Boundary/property tests with independent oracle |
| P0 | Tenant and role boundary | Company data is visible/mutable only to authorized memberships and roles | RLS/database integration and adversarial cross-tenant tests |
| P1 | Procurement authority | Related transactions respect Founder B per-transaction/monthly limits; no split-request bypass | Database-level concurrency and authorization tests |
| P1 | Inventory valuation | Receipts, issues, returns and valuation reconcile without duplicate stock/liability effects | Transactional integration and ledger invariants |
| P1 | Evidence import | Invalid/duplicate records are rejected or safely skipped; source evidence remains recoverable | Property tests, malformed-input corpus and idempotent re-import tests |

Do not represent PO approval, GRN, AP, three-way match or journal posting as implemented merely because a design or partial screen exists. Respect the documented schema gaps and release gates.

## Existing verification surface

The current package metadata declares:
- npm run lint — ESLint.
- npm run typecheck — TypeScript.
- npm run build — Next.js production build.
- npm test — sequential domain suites for finance, procurement, fieldwork, regulatory monitoring, supplier-call, platform permissions/grants, software-factory and TinyASR evaluation.
- Focused commands include npm run test:finance and npm run test:procurement.

These are configured commands, not proof that they pass on the current commit. This documentation-only change did not execute them. Runtime, coverage and flake baselines remain unmeasured.

## Test strategy

- Keep exact-money arithmetic and journal/stock ledger properties independent from implementation details.
- Add database-backed tests for RLS, role grants, transaction atomicity and concurrent authorization; mocks alone cannot establish database enforcement.
- Replay the same business operation and assert no duplicate journal, stock movement or supplier liability.
- Generate ETB amounts, quantities, tax/rounding boundaries, malformed imports, large records and Unicode inputs where properties are defined.
- Preserve regression tests for observed financial, permission and integrity defects.
- Do not prune tests until equivalent or stronger business-behavior coverage is demonstrated.

## QA, staging and performance

Use isolated synthetic company tenants and disposable database fixtures. Browser QA should cover login, membership denial, role-restricted procurement/accounting views and implemented user journeys. Never perform real purchasing, approve a PO, post a journal, import production records or write to a production database.

Measure cold/warm lint, typecheck, build, focused finance/procurement tests and full npm test durations before optimizing. Preserve serial execution for tests sharing mutable database state unless isolation is demonstrated. No Oxlint/Vitest migration is prescribed.

## Required PR evidence and initial status

Report exact commit, changed behavior, invariant IDs, commands/exit codes, database fixture model, property seeds/run bounds, concurrency cases, independent review, skipped checks and residual risks. A green lint/build does not prove accounting, RLS, purchasing authority or production readiness.

- Commands: declared, not run for this documentation-only PR.
- CI timing, reliability and coverage: not measured here.
- Property/fuzz coverage: not audited.
- Browser QA: not performed.
- Model checking: revisit concurrent procurement approval and journal/stock transitions after executable invariants and database models are clear.
- Human approval remains mandatory for financial authority, production data, migrations, merge and deployment.


## Recursive failure learning and factory governance

Every confirmed defect found in review, CI, QA, staging or production must improve the detector as well as the code. Follow the shared [Portfolio Agent Verification Loop](https://github.com/yarednegatuassefa-coder/home/blob/agent-verification-loop-2027/standards/agent-verification-loop.md), especially its recursive verification and software-factory sections. Record material escaped defects using the [Verification Incident Record](https://github.com/yarednegatuassefa-coder/home/blob/agent-verification-loop-2027/templates/verification-incident.md).

For each defect: reproduce safely; fix it; ask exactly why the agent's checks missed it; classify the failed detection layer; add the cheapest durable control (regression test, property/fuzz case, independent oracle, database/E2E test, model invariant, lint/architecture rule, runner fix or explicit agent-skill/blueprint gate); demonstrate that the new control catches the old failure where feasible; test adjacent cases; and obtain human review of the verifier itself. Preserve a sanitized, replayable case in the project evaluation corpus. Do not treat a passing test written from the same faulty assumption as independent proof.

Agents must state whether they executed the actual application/built artifact for user-visible changes. If not, they must explain the environment limitation and supply compensating evidence. The reviewer must challenge the verification claims, not merely read the implementation. No agent may approve its own fix or its own verification-policy change.

Keep factory workflow configuration versioned with the project: stages and transitions, human gates, worker roles, isolated runners, skills, allowlisted triggers, evaluation criteria and pinned benchmark tasks. Factory changes require PR review, security/permission review and a controlled baseline-versus-candidate evaluation. Scorers remain advisory until validated against human-labeled cases. A self-improvement agent may propose a PR but cannot merge it, weaken gates, grant itself permissions or change its own grader/holdout. No new vendor, paid service or external agent runtime is implied by this documentation.

Track correctness, escaped-defect recurrence, verification completeness, human corrections, cost per accepted change, latency and security/privacy violations separately. Speed or cost gains never compensate for weaker business invariants or safety controls.


## Project benchmark seeds (proposed; not yet executable)

Use the shared [benchmark catalog](https://github.com/yarednegatuassefa-coder/home/blob/agent-verification-loop-2027/factory/benchmarks/README.md) as the source of case contracts. Initial Palma cases:
- `PALMA-FIN-001`: journal posting must require authorized approval; posted entries must balance and retain source traceability.
- `PALMA-PROC-001`: procurement, receipt, invoice and payment references must reconcile without duplicate liabilities or inventory recognition.

Build synthetic fixtures from approved domain rules. Keep proposed invariants separate from current implementation claims. Validate against deterministic accounting rules and independent role/approval tests; do not allow an LLM scorer to determine financial correctness.
