import test from "node:test";
import assert from "node:assert/strict";
import { validateTask } from "./validate-benchmark-task.mjs";

const validTask = () => ({
  schema_version: 1,
  task_id: "PALMA-ERP-001",
  title: "Enforce procurement approval boundaries",
  category: "financial_integrity",
  instruction: "Implement the required procurement authorization behavior while preserving existing user-facing workflows and repository conventions.",
  non_goals: ["Do not change production deployment configuration", "Do not alter unrelated modules"],
  environment: {
    runtime: "node",
    runtime_version: "22",
    package_manager: "npm",
    install_command: "npm ci",
    base_commit: "a".repeat(40)
  },
  scope: {
    allowed_paths: ["src/lib/finance/**", "scripts/**"],
    forbidden_paths: [".github/workflows/**", "supabase/migrations/**"],
    max_changed_files: 8
  },
  execution: {
    timeout_minutes: 30,
    network_policy: "disabled",
    agent_permissions: "read_write_workspace_only",
    visible_checks: ["lint", "typecheck"]
  },
  evaluator_profile_id: "EVAL-FINANCE-001",
  data: {
    classification: "synthetic",
    fixture_provenance: "Synthetic fixtures authored for the benchmark; no production records."
  }
});

test("accepts a well-formed agent-visible task", () => {
  assert.deepEqual(validateTask(validTask()), []);
});

test("rejects unknown root fields and evaluator answer leakage", () => {
  const task = validTask();
  task.reference_patch = "not allowed";
  task.gold_commit = "b".repeat(40);
  const errors = validateTask(task);
  assert.ok(errors.some((e) => e.includes("reference_patch is not allowed")));
  assert.ok(errors.some((e) => e.includes("gold_commit is evaluator-only")));
});

test("rejects non-synthetic or non-public data classifications", () => {
  const task = validTask();
  task.data.classification = "internal";
  assert.ok(validateTask(task).some((e) => e.includes("classification must be synthetic or public")));
});

test("rejects malformed base commits and overlapping path scopes", () => {
  const task = validTask();
  task.environment.base_commit = "main";
  task.scope.forbidden_paths.push("src/lib/finance/**");
  const errors = validateTask(task);
  assert.ok(errors.some((e) => e.includes("base_commit")));
  assert.ok(errors.some((e) => e.includes("both allowed and forbidden")));
});

test("rejects credential and personal-data patterns", () => {
  const task = validTask();
  task.instruction += " Contact security@example.com for details.";
  assert.ok(validateTask(task).some((e) => e.includes("email address")));
});

test("rejects excessive timeout and unsupported agent permissions", () => {
  const task = validTask();
  task.execution.timeout_minutes = 999;
  task.execution.agent_permissions = "production_shell";
  const errors = validateTask(task);
  assert.ok(errors.some((e) => e.includes("timeout_minutes")));
  assert.ok(errors.some((e) => e.includes("agent_permissions")));
});

test("rejects placeholder base commits and any network access in v1", () => {
  const task = validTask();
  task.environment.base_commit = "0".repeat(40);
  task.execution.network_policy = "allowlisted";
  const errors = validateTask(task);
  assert.ok(errors.some((e) => e.includes("not a placeholder")));
  assert.ok(errors.some((e) => e.includes("must be disabled")));
});
