import test from "node:test";
import assert from "node:assert/strict";
import { validate } from "./validate-experiment-ledger.mjs";

const valid = {
  schema_version: 1,
  experiment_id: "EXP-2026-001",
  created_at_utc: "2026-12-17T00:00:00Z",
  repository: "yarednegatuassefa-coder/palma-trade-os",
  commit_sha: "a".repeat(40),
  environment: "ci",
  hypothesis: { problem: "CI evidence is fragmented", proposed_change: "Store normalized run evidence", primary_metric: "traceability coverage", guardrail_metrics: [] },
  baseline: { measurement_status: "unavailable", value: null, measurement_window: "Not yet measured", source: "Unavailable", sample_size: null, limitations: ["Baseline not established"] },
  risk: { data_classification: "internal", allowed_data_sources: ["GitHub Actions metadata"], risk_tier: "low", human_approver: null },
  budget: { max_wall_clock_minutes: null, max_calls: null, max_spend: null, actual_cost: null },
  decision_criteria: { success_threshold: "All required metadata present", failure_threshold: "Missing commit provenance", stop_conditions: [] },
  verification: { checks_run: ["node --test"], evidence_links: [] },
  outcome: { result: "NOT RUN", decision: "PENDING", measured_outcome: "Not run" },
  learning: { what_was_learned: "None yet", reuse: [], avoid: [] }
};

test("accepts a complete record with explicitly unavailable measurements", () => {
  assert.deepEqual(validate(valid), []);
});

test("requires a commit SHA and rejects unsupported versions", () => {
  const record = structuredClone(valid);
  record.schema_version = 2;
  record.commit_sha = null;
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("schema_version")));
  assert.ok(errors.some((e) => e.includes("commit_sha")));
});

test("requires evidence for a completed experiment", () => {
  const record = structuredClone(valid);
  record.outcome.result = "SUPPORTED";
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("evidence link")));
  record.verification.evidence_links = ["https://github.com/example/repo/actions/runs/1"];
  assert.ok(!validate(record).some((e) => e.includes("evidence link")));
});

test("rejects inferred or malformed cost entries", () => {
  const record = structuredClone(valid);
  record.budget.actual_cost = { amount: -1, currency: "USD", provider: "unknown", model: null, billing_window: "month", method: "estimated" };
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("amount")));
  assert.ok(errors.some((e) => e.includes("method")));
});

test("rejects unsupported risk and outcome values", () => {
  const record = structuredClone(valid);
  record.risk.risk_tier = "autonomous";
  record.outcome.decision = "DEPLOY";
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("risk_tier")));
  assert.ok(errors.some((e) => e.includes("decision")));
});

test("rejects secret-like values and PII fields", () => {
  const record = structuredClone(valid);
  record.risk.allowed_data_sources = ["owner@example.com", "ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890"];
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("email address")));
  assert.ok(errors.some((e) => e.includes("GitHub credential")));
  record.risk.allowed_data_sources = ["GitHub Actions metadata"];
  record.patient_id = "synthetic-123";
  assert.ok(validate(record).some((e) => e.includes("patient_id")));
});

test("rejects unknown fields and inconsistent metric classifications", () => {
  const record = structuredClone(valid);
  record.baseline.measurement_status = "observed";
  record.baseline.value = null;
  record.unreviewed_metric = 12;
  const errors = validate(record);
  assert.ok(errors.some((e) => e.includes("observed or derived")));
  assert.ok(errors.some((e) => e.includes("not allowed")));
});
