import test from "node:test";
import assert from "node:assert/strict";
import { validateValidityEvidence } from "./validate-benchmark-validity.mjs";

const evidence = () => {
  const suite = "a".repeat(64), env = "node22-linux-x64-npm-lock-v1";
  return {
    schema_version: 1,
    task_id: "PALMA-ERP-001",
    base_commit: "1".repeat(40),
    reference_commit: "2".repeat(40),
    acceptance_suite_sha256: suite,
    environment_fingerprint: env,
    base_run: { run_id: "base-run-0001", commit: "1".repeat(40), acceptance_suite_sha256: suite, environment_fingerprint: env, outcome: "failed", failure_kind: "assertion", passed: 2, failed: 1, infrastructure_errors: 0 },
    reference_run: { run_id: "reference-run-01", commit: "2".repeat(40), acceptance_suite_sha256: suite, environment_fingerprint: env, outcome: "passed", failure_kind: "none", passed: 3, failed: 0, infrastructure_errors: 0 },
    evaluator: "PALMA evaluator v1",
    evaluated_at: "2026-12-17T08:00:00+03:00"
  };
};

test("accepts valid separate baseline-fail and reference-pass evidence", () => {
  assert.deepEqual(validateValidityEvidence(evidence()), []);
});

test("rejects a baseline that passes the acceptance suite", () => {
  const e = evidence();
  e.base_run.outcome = "passed";
  e.base_run.failed = 0;
  e.base_run.failure_kind = "none";
  assert.ok(validateValidityEvidence(e).some((x) => x.includes("base_run must fail")));
});

test("rejects reference patches that fail acceptance tests", () => {
  const e = evidence();
  e.reference_run.outcome = "failed";
  e.reference_run.failed = 1;
  e.reference_run.failure_kind = "assertion";
  assert.ok(validateValidityEvidence(e).some((x) => x.includes("reference_run must pass")));
});

test("rejects suite or environment drift between runs", () => {
  const e = evidence();
  e.reference_run.acceptance_suite_sha256 = "b".repeat(64);
  e.reference_run.environment_fingerprint = "different-environment-v2";
  const errors = validateValidityEvidence(e);
  assert.ok(errors.some((x) => x.includes("pinned acceptance suite")));
  assert.ok(errors.some((x) => x.includes("pinned environment")));
});

test("rejects reused run IDs and infrastructure failures", () => {
  const e = evidence();
  e.reference_run.run_id = e.base_run.run_id;
  e.base_run.infrastructure_errors = 1;
  const errors = validateValidityEvidence(e);
  assert.ok(errors.some((x) => x.includes("separate executions")));
  assert.ok(errors.some((x) => x.includes("infrastructure/unknown")));
});

test("rejects mismatched commit provenance and unknown fields", () => {
  const e = evidence();
  e.base_run.commit = "3".repeat(40);
  e.answer_key = "leaked";
  const errors = validateValidityEvidence(e);
  assert.ok(errors.some((x) => x.includes("base_run.commit")));
  assert.ok(errors.some((x) => x.includes("answer_key is not allowed")));
});
