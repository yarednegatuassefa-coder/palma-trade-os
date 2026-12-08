# Adversarial Architecture Review Protocol

**Status:** Adopted repository standard  
**Effective:** 2026-12-08  
**Applies to:** Consequential architecture, data-model, security, financial-control, compliance, and production-release changes.

## 1. Purpose

Prevent an authoring model or engineer from validating its own assumptions. Reviews must create genuine context asymmetry: the reviewer evaluates the proposal against requirements and evidence, not the author's persuasive explanation.

## 2. Roles

### Author ("Elephant")
- Has full project context, requirements, history, constraints, and implementation knowledge.
- Produces a concise specification, decision record, threat model where relevant, acceptance criteria, migration/rollback plan, and evidence references.
- Separates verified facts, assumptions, hypotheses, and unresolved questions.
- Does not write the independent review or mark its own work as approved.

### Independent reviewer ("Goldfish")
- Receives the requirements, proposed design, acceptance criteria, relevant code/diffs, schemas, and evidence needed to test the proposal.
- Does **not** receive the author's private chain-of-thought, advocacy, self-assessment, or preferred conclusion. Provide only necessary factual context; do not hide material requirements.
- Must independently reconstruct the problem and actively search for disconfirming evidence.
- Must identify missing evidence rather than filling gaps with assumptions.
- Should use a different model/provider or human reviewer where practical. A fresh session alone does not guarantee independence.

### Release gate ("Traffic light")
- Applies the severity rules below.
- Blocks implementation or release on unresolved critical/high findings.
- Records who reviewed, what evidence was checked, what tests ran, and the final decision.
- AI approval is advisory; required deterministic tests and accountable human approvals remain mandatory.

## 3. Required review packet

Every consequential change must include:
1. Problem statement and affected users/business process.
2. Requirements and explicit non-goals.
3. Proposed design and key alternatives rejected, with concise factual reasons.
4. Data flows, trust boundaries, permissions, and failure modes.
5. Assumptions labelled with owner and validation method.
6. Acceptance criteria that can be tested objectively.
7. Operational, migration, rollback, backup, and observability plan.
8. Evidence links, test results, and unresolved questions.

Do not put secrets, credentials, private customer data, patient data, or unnecessary personal information in review packets.

## 4. Adversarial review checklist

The reviewer must challenge:
- Requirement coverage, hidden assumptions, scope creep, and ambiguous acceptance criteria.
- Security boundaries, authentication, authorization, tenant isolation, secret handling, injection, abuse, and data exposure.
- Data integrity, concurrency, idempotency, auditability, migration safety, backup and recovery.
- Failure modes, retries, partial completion, timeouts, external-provider outages, and degraded operation.
- Cost, performance, operational burden, maintainability, and vendor lock-in.
- Legal, regulatory, tax, privacy, contractual, and human-approval dependencies where applicable.
- Whether metrics and claims are supported by source evidence.
- Whether the tests can actually falsify the design, rather than merely confirm the happy path.

## 5. Finding severity and decision

- **Critical:** plausible catastrophic security, safety, legal, financial-integrity, or irreversible-data-loss risk. Reject; no implementation/release.
- **High:** material control failure, unauthorized action, broken core workflow, or unmitigated major operational risk. Reject until fixed and re-reviewed.
- **Medium:** meaningful defect or missing safeguard with bounded impact. Must have an owner and due date; may proceed only if the accountable human explicitly accepts the risk and it does not undermine a hard requirement.
- **Low:** minor improvement. Record and prioritize.

Review outcomes:
- **REJECT:** any unresolved Critical or High finding, or acceptance criteria not testable.
- **REVISE:** material gaps require another design iteration.
- **CONDITIONALLY PASS:** only bounded Medium/Low findings remain, with documented human risk acceptance and no hard-gate violation.
- **PASS:** no unresolved Critical/High/Medium findings; required evidence and tests pass.

A reviewer must not downgrade a finding merely because implementation is expensive or already completed.

## 6. Implementation and release gates

**Gate A — Design:** independent review before consequential implementation begins.  
**Gate B — Code:** review the actual diff against the approved specification; run relevant unit, integration, security, migration, and regression tests.  
**Gate C — Operations:** verify deployed behaviour, permissions, logs, reconciliation, rollback readiness, and user-visible workflows in the target environment.

A design pass does not imply code correctness. Passing CI does not prove business correctness. A successful deployment does not prove operational readiness.

## 7. Required reviewer report

Return:
- Decision and one-paragraph independent problem restatement.
- Findings ordered Critical → High → Medium → Low.
- For each finding: evidence/location, failure scenario, impact, reproducible test, and required remediation.
- Missing evidence and assumptions the reviewer could not verify.
- Tests inspected/run and their results.
- Residual risks and the exact release conditions.

If no findings are found, state what was inspected and what could not be verified. Never report "no issues" without describing review scope.

## 8. Anti-circularity rules

- The author cannot serve as the sole reviewer.
- Do not ask the reviewer to "confirm this is correct"; ask it to find ways the proposal fails.
- Do not share the author's conclusion before the reviewer forms its own.
- Reviewer findings must be tied to requirements, code, evidence, or a concrete failure scenario.
- Resolve disagreements with tests, primary-source evidence, or accountable human judgement—not model consensus.
- Do not manufacture test results, market evidence, compliance status, or deployment verification.

## 9. Change record

For each consequential change, record:
- Change/PR and commit.
- Author and independent reviewer identity/model.
- Review packet version.
- Findings and disposition.
- Test commands/results and evidence.
- Human approver and release decision.
- Post-deployment verification and rollback outcome.

This protocol is a governance control, not a substitute for qualified legal, accounting, clinical, security, or regulatory review.

## 10. Project-specific review focus
For Palma Trade OS, treat legal authority, shareholder/role permissions, purchase approvals, ETB 2,000 per-transaction and ETB 10,000 monthly Founder B purchasing limits, related-transaction aggregation, inventory custody, supplier verification, tax configuration, accounting double-entry, immutable posted journals, bank reconciliation, and auditability as critical controls. Do not replace the approved related-transaction aggregation rule with an unvalidated blanket supplier/month proxy. Keep company incorporation/licensing status explicit; do not imply Palma is incorporated or authorised to trade until documentary evidence confirms it. No speculative inventory purchase without documented demand, comparable supplier quotes, landed-cost analysis, compliance checks, and Founder A approval.
