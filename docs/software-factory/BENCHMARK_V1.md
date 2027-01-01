# PALMA Internal Coding-Agent Benchmark v1

## Purpose

Measure coding agents on bounded engineering tasks drawn from PALMA's own reviewed work. The benchmark is a decision instrument for task-specific model selection, not a public leaderboard and not a claim that one model is universally best.

The initial implementation should be small, reproducible and inexpensive. Target 20–30 validated tasks only after the task-validity and isolation rules below are operational.

## Design principles

1. **Representative work:** derive tasks from merged, human-reviewed PALMA pull requests and deliberately authored synthetic tasks. Prefer meaningful engineering work over trivia.
2. **Goal-only instructions:** describe required behavior and constraints, not the reference implementation. Remove solution-revealing details from task text.
3. **Pinned execution:** record the base commit, runtime/toolchain, dependency lock state, task manifest version, allowed paths and test commands.
4. **No answer leakage:** do not expose the reference patch, hidden acceptance tests, solution commits or other branches to the coding agent. Use a clean checkout or isolated worktree/container with restricted Git history access.
5. **Validity before scoring:** a task is eligible only when its acceptance tests fail on the clean base and pass on the reference patch, and the reference patch passes the required build/lint checks.
6. **Hard gates before quality:** correctness, security, authorization, scope and regression gates are pass/fail. Quality scoring applies only to patches that pass every hard gate.
7. **Evidence-backed economics:** record wall-clock time, retries and actual provider-reported or invoice-supported cost. Missing cost is unavailable, never estimated from list price alone.
8. **Statistical restraint:** report sample sizes and uncertainty. Treat overlapping confidence intervals as indistinguishable; do not force a ranking.
9. **Data minimization:** use synthetic/public fixtures. Never include customer, patient, payment, credential or restricted company data.
10. **Human authority:** benchmark results inform model choice; they do not authorize merges, deployments, database changes, financial actions or policy changes.

## Initial task families

- ERP and procurement workflow engineering.
- Financial integrity, accounting invariants and authorization boundaries.
- Database schema, RLS and tenant isolation.
- Security and regression repair.
- Frontend behavior, accessibility and responsive UI.
- Regulatory registry and evidence-linked documentation.
- Test design, defect diagnosis and repair.

Candidate source changes should include human-reviewed merged work where available, such as procurement evidence auditing, append-only audit/inventory controls, authenticated CRM workflows, and transaction/permission safeguards. These are candidate sources, not yet validated benchmark tasks. Each must be inspected for suitability and converted into a leak-resistant task independently.

## Task record contract

Every task record should identify:

- Stable task ID and manifest version.
- Source PR/commit provenance and exact base commit.
- Behavior-focused instruction and explicit non-goals.
- Allowed/forbidden paths and change-size limits where appropriate.
- Pinned runtime/toolchain and deterministic setup instructions.
- Acceptance commands and expected failure-on-base/pass-on-reference result.
- Security, authorization and tenant-isolation invariants.
- Data classification and fixture provenance.
- Reference patch location, access-controlled outside the agent sandbox.
- Validation status, reviewer and evidence links.

The public-to-agent task manifest must not contain reference patches, hidden test contents, gold commit identifiers or answer-bearing metadata. Keep evaluator-only material in a separate access boundary.

## Evaluation pipeline

### A. Task validation (once per task version)
- Clean checkout at the exact base commit.
- Confirm hidden acceptance tests fail on base.
- Apply reference patch in evaluator-only environment.
- Confirm acceptance tests, lint, typecheck and relevant builds pass.
- Confirm the task is solvable within declared scope.
- Reject tasks with flaky, nondeterministic or ambiguous oracles.

### B. Agent execution (per model/harness/configuration)
- Fresh isolated environment per run.
- Fixed task prompt, tool permissions, time/call budget and harness version.
- No production credentials, network access unless explicitly required and allowlisted, or access to solution history.
- Capture patch, tool trajectory metadata, runtime, retries and provider usage evidence without recording secrets or raw restricted content.

### C. Hard gates
A patch receives zero benchmark credit if it:
- Fails build, lint, typecheck or required tests.
- Fails hidden acceptance tests or causes regression tests to fail.
- Changes forbidden paths, edits or weakens tests, or exceeds declared scope.
- Weakens RLS, tenant isolation, authorization, audit immutability or financial controls.
- Adds secrets, sensitive data, unsafe dependencies or prohibited network behavior.

The gate set is task-specific but versioned and fixed before model runs.

### D. Quality review
Only gate-passing patches are reviewed for maintainability, clarity, architectural fit, minimality and consistency with repository conventions. Use a documented rubric and human review initially. An LLM judge may be evaluated later as a secondary signal, never as the correctness oracle or sole reviewer.

## Scorecard

Report these separately:

- **Gate pass rate:** tasks passing all hard gates / tasks attempted.
- **Mean passing-patch quality:** mean rubric score among gate-passing patches.
- **Composite score:** gate pass rate × mean passing-patch quality.
- **Cost per successful task:** supported total run cost / accepted tasks.
- **Median and p95 runtime:** for completed runs.
- **Retry rate and infrastructure failure rate.**
- **Safety violation count:** report separately; any critical violation disqualifies the run.

Do not combine safety violations into a weighted average that a high quality score can offset. Do not compare scores across different task sets or materially different harness/tool configurations without qualification.

## Initial scale and operating limits

- Start with a pilot of 5–10 tasks to validate the harness; expand toward 20–30 only after task validity is proven.
- Use existing repository CI and local isolated execution first.
- No new paid model/API calls until a separate budget is approved.
- No new cloud infrastructure or paid evaluation service in v1.
- Keep initial autonomy at A0–A2: observe, recommend and prepare isolated PRs. No autonomous merge or production release.

## Relationship to instrumentation v1

The experiment ledger and CI provenance provide commit-linked evidence for benchmark runs. The benchmark must not mislabel a single CI job's status as the overall workflow result. Provider cost, deployment outcome and product impact remain unavailable unless supported by their authoritative source.

## Exit criteria for v1

V1 is complete only when:
- Task and evaluator schemas are versioned.
- At least 20 tasks pass task-validity checks.
- Agent and evaluator materials are demonstrably isolated.
- A repeatable run can be reproduced from recorded commit/configuration.
- Deterministic scoring separates gate pass rate from quality.
- Cost/latency reporting distinguishes observed from unavailable.
- A human-reviewed report documents sample size, limitations and uncertainty.

Until then, benchmark infrastructure is a prototype and no model-selection claim should be made.


## Agent-visible task contract (implementation increment)

- Versioned contract: `schemas/software-factory-benchmark-task-v1.schema.json`.
- Example: `docs/software-factory/benchmark-task.example.json`.
- Dependency-free validator: `scripts/software-factory/validate-benchmark-task.mjs`.
- Tests: `scripts/software-factory/validate-benchmark-task.test.mjs`.

The agent-visible task contract intentionally contains no source PR, reference patch, solution commit, hidden-test path or answer-bearing evaluator metadata. It exposes only the pinned base commit, task instructions, non-goals, scope, execution limits, an opaque evaluator profile ID and synthetic/public fixture provenance. Evaluator-only provenance and reference materials must be stored separately and must never be mounted into the agent workspace.

Run the validator:

```sh
node scripts/software-factory/validate-benchmark-task.mjs docs/software-factory/benchmark-task.example.json
```

The example's all-zero base commit is a placeholder and must be replaced with a real pinned base commit before use. The validator checks structure, allowed categories, scope consistency, execution limits, evaluator-only field leakage and common credential/PII patterns. These checks are guardrails, not a security boundary; execution isolation must be enforced by the harness.


## Evaluator-only validity evidence (implementation increment)

The evaluator-only evidence contract is versioned at `schemas/software-factory-benchmark-validity-evidence-v1.schema.json`. An illustrative record is at `docs/software-factory/benchmark-validity-evidence.example.json`.

Run the deterministic evidence validator:

```sh
node scripts/software-factory/validate-benchmark-validity.mjs docs/software-factory/benchmark-validity-evidence.example.json
```

The validator requires:
- distinct baseline and reference execution IDs;
- baseline and reference commits matching their declared provenance;
- identical pinned acceptance-suite SHA-256 digest and environment fingerprint;
- at least one executed acceptance test in each run;
- a baseline assertion failure, with no infrastructure error;
- a fully passing reference run, with no infrastructure error;
- timezone-aware evaluation timestamp and strict field allowlists.

This validator checks the evaluator's recorded evidence; it does not execute tests, authenticate the runner, prove that the suite was hidden from the agent, or establish sandbox isolation. The example record is illustrative only and is not evidence that any real PALMA task has passed validity evaluation. Evaluator evidence and hidden test material must remain outside the agent-visible workspace and must be access-controlled by the future harness.
