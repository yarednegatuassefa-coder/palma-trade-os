# PALMA Software Factory — Architecture and Operating Contract

**Status:** Proposed foundation; implementation is incremental and evidence-gated.  
**Owner:** PALMA engineering governance.  
**Scope:** PALMA-owned software repositories. This document does not grant access to sister-company or portfolio-company production systems.

## 1. Mission

Build a continuously improving software engineering system that identifies high-value opportunities, investigates them, produces isolated changes, verifies them independently, and measures their production outcomes.

The factory optimizes durable customer and business value—not code volume, agent count, pull-request count, token throughput, or benchmark scores in isolation.

The factory is a separate engineering capability from PALMA ERP/OS. It may improve PALMA products, but it must not become an alternate business system of record or bypass PALMA's application controls.

## 2. Operating model

### 2.1 Strategic controller ("mastermind")

A strategic controller maintains the approved objectives, reads permitted product/engineering telemetry, ranks candidate opportunities, allocates bounded experiment budgets, and dispatches work to specialist agents.

It may:
- Read explicitly allowlisted repositories, documentation, sanitized telemetry and approved product metrics.
- Create experiment proposals and isolated work items.
- Delegate scoped tasks to specialist agents.
- Compare evidence, reject weak hypotheses and update the experiment backlog.
- Recommend pull requests and staged release candidates.

It may not:
- Grant itself permissions, expand its own allowlists or modify release policy.
- access production secrets, unrestricted customer records, patient records or payment credentials;
- merge its own consequential changes or bypass required review;
- authorize financial transactions, legal commitments, production migrations or access-control changes;
- declare success based only on its own generated evaluation.

### 2.2 Specialist lanes

- **Product research:** customer problems, user friction, adoption and commercial hypotheses.
- **Engineering:** architecture, implementation, refactoring and performance.
- **Verification:** deterministic tests, type checks, security analysis, migration and regression tests.
- **AI evaluation:** tool trajectories, structured output, groundedness, policy adherence and model drift.
- **Operations:** staged deployment, telemetry, incident detection and rollback readiness.
- **Factory improvement:** evaluates the factory's own throughput, defect escape rate, cost, review quality and reliability. It cannot change its own authority boundaries.

Agents are workers, not principals with inherent business authority. Every action is constrained by a server-side identity, repository scope, tool allowlist, budget and policy.

## 3. Control plane and execution plane

### Control plane
- Approved goals, constraints and metric definitions.
- Opportunity backlog and prioritization.
- Agent registry, role/tool allowlists and model/provider policy.
- Compute budgets, concurrency limits and stop conditions.
- Evaluation policy and release decision records.
- Human ownership, escalation and exception approval.

### Execution plane
- Disposable branches, worktrees or isolated sandboxes.
- Synthetic or explicitly approved scrubbed datasets.
- Deterministic build/test/security pipelines.
- Model-behaviour evaluation and load tests.
- Preview deployments and controlled production canaries.
- Read-only production telemetry and rollback mechanisms.

Control-plane policy must not be writable by ordinary execution agents. A compromised worker must not be able to promote itself to controller or release authority.

## 4. Opportunity allocation

Every candidate must have a written hypothesis with:
1. Customer or operator problem.
2. Affected product and permitted data source.
3. Baseline metric and measurement window.
4. Expected outcome and causal mechanism.
5. Confidence and evidence quality.
6. Implementation and ongoing compute cost.
7. Risk tier, privacy classification and rollback plan.
8. Falsification criteria and maximum experiment budget.

Rank opportunities by expected durable value, confidence, time-to-evidence, implementation cost, operational risk and reversibility. Do not let an LLM invent numeric expected value. Unknown values remain unknown until measured.

Initial prioritization rubric (decision aid, not a financial forecast):
- Customer/business impact: 30%
- Evidence strength: 20%
- Strategic leverage/reuse: 15%
- Time to validate: 10%
- Engineering effort: 10%
- Risk/reversibility: 10%
- Compute and operating cost: 5%

Critical security, privacy, financial-integrity and compliance remediation overrides ordinary scoring.

## 5. Verification gates: pull request to production

### Gate 0 — Scope and budget
- Confirm repository, task, data classification and authorized tools.
- Set wall-clock, token/compute, concurrency and spend ceilings.
- Refuse access to production secrets and real sensitive customer data by default.
- Stop on policy conflict, ambiguous authority or budget exhaustion.

### Gate 1 — Cheap deterministic pre-merge checks
Run before any paid model evaluation or cloud staging:
- Formatting, lint, type checking and static analysis.
- Unit and deterministic domain tests.
- Dependency and secret scanning.
- Schema, migration and generated-artifact checks where relevant.
- Changed-file and policy-scope checks.

Known deterministic failures stop the pipeline before expensive evaluation.

### Gate 2 — Isolated build and staging
- Build from the exact commit SHA.
- Deploy preview or private zero-traffic candidate where the application supports it.
- Use synthetic data or a formally approved, de-identified snapshot.
- Never copy raw production conversations, patient information, payment data or secrets into golden evaluation sets.
- Record image/build digest, commit, configuration and dependency versions.

### Gate 3 — AI behaviour evaluation (only for AI-affecting changes)
Keep the agent under test separate from the judge. The judge is an independent evaluator and is not allowed to silently approve its own output.

Required checks as applicable:
- Exact tool name, call order, arguments and schema conformance.
- Semantic correctness and numerical/unit correctness.
- Groundedness against authoritative tool outputs.
- Tool-use efficiency, retry limits and turn budgets.
- Refusal and policy compliance.
- Prompt-injection and untrusted-content resistance.
- Tenant isolation and permission boundaries.
- Model/prompt/provider drift against a versioned golden set.

Use deterministic assertions for exact invariants. Use an independent LLM judge only for semantic criteria that cannot be reliably expressed as deterministic assertions. Calibrate the judge against human-labelled cases, record judge model/version and rubric, and require human review for disputed or high-impact cases. A judge score is evidence, not authority.

### Gate 4 — Performance, cost and concurrency
- Measure end-to-end p50/p95/p99 latency by task class, not one universal latency number.
- Measure concurrency, throughput, timeout rate, retries and queue depth.
- Measure tokens, model calls, tool calls and cost per successful task.
- Enforce per-run and per-feature budgets.
- Test overload and graceful degradation with synthetic sessions.
- Derive capacity from observed service rates and concurrency tests; do not copy illustrative vendor assumptions as production capacity facts.

### Gate 5 — Release decision
- Verify all required gates against the exact candidate commit and configuration.
- Require independent code review for consequential changes.
- Require accountable human approval for production release until a separately approved release policy explicitly delegates a narrow, reversible category.
- Use canary/gradual rollout when supported, monitor predeclared guardrails, and automatically halt/rollback on threshold breach.
- A successful build or deployment is not proof of business success or operational readiness.

### Gate 6 — Outcome measurement
- Compare against the documented baseline and, where feasible, a control cohort or experiment.
- Attribute effects cautiously; record confounders and sample size.
- Evaluate customer outcomes, reliability, cost and security—not just model quality.
- Mark the hypothesis supported, rejected or inconclusive.
- Update the backlog and preserve the result.

## 6. Data and telemetry contract

Default telemetry is aggregate, purpose-limited and read-only. Collect only fields necessary for the declared objective.

Minimum event envelope:
- event_id, occurred_at, environment, repository, commit_sha;
- product/domain and event_name;
- pseudonymous actor/session identifier where necessary;
- tenant scope where authorized and essential;
- experiment_id, hypothesis_id and correlation_id;
- model/provider/version, prompt_version and tool_version when relevant;
- latency_ms, token/input/output counts and estimated_cost when available;
- outcome/status, error_class and retry_count;
- source provenance and data classification.

Do not log raw prompts, raw customer content, access tokens, passwords, API keys, payment details, patient information or unnecessary personal data. Prefer aggregate counters, redacted structured events and synthetic test fixtures. Retention and access must follow the source system's policy and applicable agreements.

Data from Cloud L, Melat, MMV or another separately owned entity is not automatically available to the factory. Access requires explicit authority, purpose limitation, minimization and tenant/company isolation. No cross-company training or data pooling by default.

## 7. Institutional memory

Every experiment is recorded in Git using `docs/software-factory/EXPERIMENT_TEMPLATE.md` or a compatible machine-readable record.

The record must preserve:
- hypothesis, baseline, objective and predeclared success/failure criteria;
- experiment owner, agent/model versions and permissions;
- commit SHA, PR, evaluation-set and configuration versions;
- compute budget and actual measured cost;
- deterministic, security, AI-quality and load-test results;
- staged/production exposure and observation window;
- measured outcome, confidence and limitations;
- decision, rollback or follow-up.

Failed experiments are retained as learning evidence. Do not rewrite history to make failed hypotheses appear successful. Correct records with a dated addendum.

## 8. Economics and scorecard

The factory should report at least:

**Engineering system**
- Lead time from accepted hypothesis to verified PR.
- Review latency and rework rate.
- Escaped defect rate and rollback rate.
- Deterministic gate pass rate.
- AI evaluation pass rate and judge disagreement rate.
- Cost per verified change and cost per successful experiment.

**Product/business system**
- The product's declared north-star metric.
- Retention/adoption/conversion where applicable.
- Reliability and customer-impact guardrails.
- Cost-to-serve and contribution economics where available.

**Capital efficiency**
- Compute and provider cost per successful task.
- Incremental measured value divided by incremental factory operating cost, only when a defensible causal estimate exists.
- No ROI claim when baseline, attribution or cost data are missing.

Avoid optimizing a single metric. Revenue/conversion gains cannot compensate for privacy breaches, unsafe financial actions, degraded reliability or misleading customer experience.

## 9. Autonomy ladder

- **A0 Observe:** read approved documentation and aggregate telemetry.
- **A1 Recommend:** rank hypotheses and draft experiment plans.
- **A2 Build:** create isolated branches, code changes and PRs; no merge.
- **A3 Verify:** run approved tests and preview deployments; no production traffic.
- **A4 Limited release:** only narrowly defined, reversible, low-risk changes after separate human authorization and tested rollback.
- **A5 Self-improvement:** propose changes to the factory itself; independent review and human approval remain mandatory for control-plane, credential, policy, budget and release-boundary changes.

The initial PALMA implementation is A0–A2. Any higher level requires a documented security review, threat model, rollback proof and explicit human authorization. No agent is permitted to change its own autonomy level.

## 10. Initial implementation sequence

1. **Foundation (this proposal):** architecture, experiment template, explicit autonomy boundary and release-gate contract.
2. **Instrumentation:** establish read-only aggregate product/engineering metrics, commit/build provenance and cost accounting. Do not add invasive tracking.
3. **PR verification:** strengthen existing CI with deterministic quality/security checks and commit-linked evidence.
4. **Experiment ledger:** store hypothesis, baseline, budget, run metadata and results as versioned Git artifacts.
5. **Sandboxed coding worker:** allowlisted repository access, ephemeral branch, limited tool permissions and mandatory PR creation.
6. **Independent verification:** separate reviewer/evaluator, adversarial test suite and AI-specific golden evaluations when applicable.
7. **Staging and canary:** only after telemetry, data boundaries, rollback and budget controls are proven.
8. **Factory self-improvement:** evaluate the factory using its own scorecard; never let it modify its own guardrails.

## 11. PALMA-specific boundaries

- ERP calculations and accounting remain deterministic and authoritative.
- AI may explain, classify, detect anomalies and propose; it does not post journals, release payments or approve its own purchase proposals.
- The current procurement evidence audit is read-only and is not a supplier verification or purchase recommendation engine.
- Production migrations, permission changes, legal commitments, payment execution and financial posting require their existing human and technical controls.
- Preserve company ownership boundaries: Cloud L is a separate operating company/customer, not a PALMA-owned subsidiary by implication.
- No paid provider, new cloud platform, data export or new production credential is authorized by this architecture proposal.

## 12. Decision record

This document establishes a proposed operating contract. It does not assert that the factory has been implemented, that telemetry is connected, that any agent is running autonomously, or that production releases are automated.

Implementation proceeds incrementally through reviewed pull requests. Each stage must show its own test evidence, risk review and measured result.
