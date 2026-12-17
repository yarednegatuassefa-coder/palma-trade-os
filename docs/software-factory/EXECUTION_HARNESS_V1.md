# PALMA Software Factory Execution Harness v1

## Status and intent

This document specifies the next implementation boundary for the internal coding-agent benchmark. It is a design contract, not a claim that a secure sandbox or agent runner already exists.

V1 must prefer an explicit **unsupported** result over an execution that cannot prove its isolation properties. A process running in an ordinary developer shell is not a sandbox.

## Trust boundaries

The harness has three distinct trust domains:

1. **Control plane (trusted):** selects a validated task version, pins the repository and toolchain, provisions an isolated runner, records run metadata, and evaluates returned evidence.
2. **Agent workspace (untrusted):** contains only the pinned repository checkout, the agent-visible task manifest, and the agent's writable workspace. The agent may modify only this workspace.
3. **Evaluator domain (trusted and secret):** holds hidden acceptance tests, reference patches, expected outcomes, scoring rubrics not intended for the agent, and evaluator credentials. None of these may be mounted, copied, or made discoverable from the agent workspace.

The agent must not receive evaluator-only file paths, hidden test contents, reference commit IDs, secret values, or access to the Git history/refs containing solutions. An opaque evaluator profile ID is only a lookup key inside the control plane.

## Mandatory execution prerequisites

A run is eligible for scoring only if all of the following are evidenced:

- A clean checkout is created at the exact 40-character base commit in the task manifest.
- The workspace contains only allowlisted task inputs and repository content; evaluator material is held outside it.
- A real OS-level isolation boundary is used (for example, a disposable VM or a properly configured container runtime with no privileged mode, no host mounts, no host socket, no credentials, resource limits, and a read-only base filesystem with a bounded writable workspace).
- Network egress is disabled at the isolation boundary, not merely by telling the agent not to use it.
- No production credentials, customer/patient/payment data, personal data, or secrets are available to the runner.
- The agent process cannot access host processes, host filesystem paths, Docker/container sockets, evaluator storage, sibling runs, or other tenants.
- CPU, memory, process count, disk, and wall-clock limits are enforced outside the agent process.
- The exact harness version, runner image/runtime identity, base commit, task-manifest digest, and visible-check configuration are recorded.

If any prerequisite cannot be established, mark the run `unsupported_isolation` or `infrastructure_error`. Do not run an untrusted agent process on the host as a fallback.

## Proposed run lifecycle

1. **Preflight:** validate the agent-visible task manifest and evaluator-only task record independently. Reject mismatched task IDs, schema versions, base commits, or task digests.
2. **Provision:** create a fresh disposable isolated runner for one run. Do not reuse writable workspaces between agents or tasks.
3. **Checkout:** materialize the exact base commit with no solution refs or unnecessary Git history exposed. Prefer a source archive or shallow detached checkout; verify the resulting tree identity.
4. **Stage inputs:** copy only the agent-visible manifest and approved fixtures into the workspace. Keep hidden tests and reference materials in a separate evaluator service/domain.
5. **Execute:** invoke the configured agent adapter with a fixed prompt, permissions, timeout, and resource budget. V1 does not call a paid model API unless separately budget-approved.
6. **Capture patch:** export the resulting diff and metadata from the workspace. Treat all agent output as untrusted.
7. **Scope gate:** compare the patch against the pinned base; reject forbidden paths, excessive changed-file counts, binary/symlink surprises, submodule changes, test weakening, and out-of-scope edits.
8. **Hard gates:** in a separate evaluator runner, apply the patch to a clean checkout and run the fixed build, lint, typecheck, visible tests, hidden acceptance tests, and security/authorization invariants. The evaluator runner must not share writable state with the agent runner.
9. **Evidence:** record pass/fail/error outcomes, commit/tree identities, suite digest, environment fingerprint, runtime, retries, infrastructure errors, and provider-reported cost only where supported by primary evidence.
10. **Score:** calculate quality only after all hard gates pass. Critical safety violations disqualify the run and are never offset by quality points.
11. **Destroy:** tear down the disposable agent and evaluator environments and verify that temporary workspaces are removed.

## Patch-scope gate

The scope gate must use the actual base-to-patch diff, not agent self-reporting. At minimum it must:

- Enforce allowed and forbidden path rules from the validated task manifest.
- Enforce maximum changed-file count and declared file/path constraints.
- Reject changes to benchmark manifests, evaluator code, hidden tests, reference patches, CI policy, or runner configuration unless explicitly part of the task.
- Detect deletion or weakening of tests and security controls using task-specific policy.
- Reject unexpected symlinks, submodules, executable-bit changes, oversized files, and binary files unless explicitly allowed.
- Preserve the original patch and emit a machine-readable rejection reason.

A path allowlist is not a complete security boundary. The OS-level isolation requirements remain mandatory.

## Evaluator separation

The agent runner must never receive the evaluator workspace as a mount, environment variable, command argument, cache, artifact, Git remote, or network endpoint. Evaluator orchestration must resolve the opaque evaluator profile ID only after the agent run has ended and its workspace has been sealed.

Hidden tests must be stored outside agent-readable repository paths. Do not rely on ignored files, obscure filenames, prompt instructions, or branch naming as confidentiality controls.

## Run record and evidence

Each run record should reference:

- Task ID and immutable task-manifest digest.
- Base commit and base tree identity.
- Harness version and runner image/runtime digest.
- Agent adapter/version and model identifier, if applicable.
- Start/end timestamps, wall-clock duration, retry count, and termination reason.
- Patch digest and scope-gate outcome.
- Acceptance-suite digest and evaluator environment fingerprint.
- Per-gate outcome and infrastructure-error classification.
- Provider-reported usage/cost evidence reference, or explicit `unavailable`.
- Isolation attestation and teardown outcome.

Never store API keys, raw secrets, customer data, full private prompts, or restricted application content in the benchmark ledger.

## Deterministic scoring

- Any isolation failure, unauthorized access attempt, forbidden network activity, secret exposure, evaluator leakage, or critical policy violation is a safety disqualification.
- Any failed hard gate means the patch receives no quality score.
- Quality scoring is performed only on hard-gate-passing patches using a versioned rubric and human review in v1.
- Report gate pass rate, passing-patch quality, composite score, runtime, retries, infrastructure failures, and supported cost separately.
- Missing provider cost is `unavailable`, not an estimate.
- Compare agents only on the same task set, base commits, harness version, tool permissions, and evaluator suite.

## V1 rollout sequence

1. **Contract-only:** validate task manifests and evaluator evidence; no agent execution.
2. **Sandbox proof:** demonstrate isolation with benign synthetic probes (filesystem boundary, network denial, process/resource limits, credential absence, evaluator invisibility, teardown). Record the test evidence.
3. **Single-task dry run:** use a synthetic task and a no-cost/local agent adapter. Verify reproducibility and evidence capture.
4. **Pilot:** run 5–10 validated synthetic/public tasks with fixed configurations and human review.
5. **Expansion:** only after the pilot is reproducible, consider 20–30 tasks and model comparisons.

No phase grants merge, deployment, production database, financial, procurement, payment, or policy-activation authority. Benchmark results are advisory.

## Current limitations

This specification does not itself create a sandbox, authenticate an execution runner, execute an agent, keep hidden tests secret, or prove task validity. Until a separately implemented and tested runner satisfies the mandatory prerequisites, agent execution is unsupported and no benchmark score or model ranking may be published.
