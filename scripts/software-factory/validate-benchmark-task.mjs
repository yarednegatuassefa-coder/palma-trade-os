#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const rootKeys = ["schema_version", "task_id", "title", "category", "instruction", "non_goals", "environment", "scope", "execution", "evaluator_profile_id", "data"];
const categories = ["erp_workflow", "financial_integrity", "database_tenant_isolation", "security_regression", "frontend_accessibility", "regulatory_documentation", "testing_defect_repair"];
const forbiddenNames = /^(?:gold|gold_patch|gold_commit|reference_patch|reference_commit|solution|solution_commit|hidden_tests?|hidden_test_path|oracle_path|answer|expected_diff|grader_secret|source_pull_request)$/i;
const object = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const str = (v, min = 1, max = Infinity) => typeof v === "string" && v.trim().length >= min && v.length <= max;
const arr = (v, predicate = (x) => str(x)) => Array.isArray(v) && v.every(predicate);
const exact = (value, keys) => object(value) && Object.keys(value).length === keys.length && keys.every((k) => Object.hasOwn(value, k));

function validateTask(task) {
  const errors = [];
  if (!object(task)) return ["task must be a JSON object"];
  for (const key of Object.keys(task)) if (!rootKeys.includes(key)) errors.push("root." + key + " is not allowed");
  for (const key of rootKeys) if (!Object.hasOwn(task, key)) errors.push("root." + key + " is required");

  const scanForbidden = (value, path = "root") => {
    if (Array.isArray(value)) value.forEach((v, i) => scanForbidden(v, path + "[" + i + "]"));
    else if (object(value)) for (const [k, v] of Object.entries(value)) {
      if (forbiddenNames.test(k)) errors.push(path + "." + k + " is evaluator-only and cannot appear in the agent-visible task");
      scanForbidden(v, path + "." + k);
    }
    else if (typeof value === "string") {
      const patterns = [
        [/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i, "email address"],
        [/\b(?:gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,})\b/, "GitHub credential"],
        [/\bAKIA[0-9A-Z]{16}\b/, "AWS access key"],
        [/\bsk-[A-Za-z0-9_-]{20,}\b/, "API secret"],
        [/\bBearer\s+[A-Za-z0-9._~+/-]{12,}/i, "bearer token"],
        [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, "private key"]
      ];
      for (const [pattern, label] of patterns) if (pattern.test(value)) errors.push(path + " contains a possible " + label);
    }
  };
  scanForbidden(task);

  if (task.schema_version !== 1) errors.push("schema_version must equal 1");
  if (!str(task.task_id, 8, 45) || !/^PALMA-[A-Z0-9-]{3,40}$/.test(task.task_id)) errors.push("task_id must match PALMA-[A-Z0-9-]{3,40}");
  if (!str(task.title, 5, 120)) errors.push("title must contain 5–120 characters");
  if (!categories.includes(task.category)) errors.push("category is unsupported");
  if (!str(task.instruction, 30, 8000)) errors.push("instruction must contain 30–8000 characters");
  if (!arr(task.non_goals, (v) => str(v, 3, 500)) || task.non_goals.length < 1) errors.push("non_goals must contain at least one non-empty string");

  const envKeys = ["runtime", "runtime_version", "package_manager", "install_command", "base_commit"];
  if (!exact(task.environment, envKeys)) errors.push("environment must contain exactly: " + envKeys.join(", "));
  else {
    if (!["node", "python", "go", "java", "other"].includes(task.environment.runtime)) errors.push("environment.runtime is unsupported");
    for (const key of ["runtime_version", "package_manager", "install_command"]) if (!str(task.environment[key], 1, key === "install_command" ? 500 : 40)) errors.push("environment." + key + " must be non-empty and within its length limit");
    if (!/^[0-9a-f]{40}$/.test(task.environment.base_commit) || /^0{40}$/.test(task.environment.base_commit)) errors.push("environment.base_commit must be a real 40-character lowercase commit SHA, not a placeholder");
  }

  const scopeKeys = ["allowed_paths", "forbidden_paths", "max_changed_files"];
  if (!exact(task.scope, scopeKeys)) errors.push("scope must contain exactly: " + scopeKeys.join(", "));
  else {
    if (!arr(task.scope.allowed_paths) || task.scope.allowed_paths.length < 1) errors.push("scope.allowed_paths must contain at least one path");
    if (!arr(task.scope.forbidden_paths)) errors.push("scope.forbidden_paths must be an array of paths");
    if (!Number.isInteger(task.scope.max_changed_files) || task.scope.max_changed_files < 1 || task.scope.max_changed_files > 100) errors.push("scope.max_changed_files must be an integer from 1 to 100");
    if (Array.isArray(task.scope.allowed_paths) && Array.isArray(task.scope.forbidden_paths) && task.scope.allowed_paths.some((p) => task.scope.forbidden_paths.includes(p))) errors.push("a path cannot be both allowed and forbidden");
  }

  const executionKeys = ["timeout_minutes", "network_policy", "agent_permissions", "visible_checks"];
  if (!exact(task.execution, executionKeys)) errors.push("execution must contain exactly: " + executionKeys.join(", "));
  else {
    if (!Number.isInteger(task.execution.timeout_minutes) || task.execution.timeout_minutes < 1 || task.execution.timeout_minutes > 240) errors.push("execution.timeout_minutes must be an integer from 1 to 240");
    if (task.execution.network_policy !== "disabled") errors.push("execution.network_policy must be disabled in benchmark v1");
    if (task.execution.agent_permissions !== "read_write_workspace_only") errors.push("execution.agent_permissions must be read_write_workspace_only");
    if (!arr(task.execution.visible_checks, (v) => ["lint", "typecheck", "build"].includes(v))) errors.push("execution.visible_checks contains an unsupported check");
  }

  if (!str(task.evaluator_profile_id, 8, 45) || !/^EVAL-[A-Z0-9-]{3,40}$/.test(task.evaluator_profile_id)) errors.push("evaluator_profile_id must match EVAL-[A-Z0-9-]{3,40}");

  const dataKeys = ["classification", "fixture_provenance"];
  if (!exact(task.data, dataKeys)) errors.push("data must contain exactly: " + dataKeys.join(", "));
  else {
    if (!["synthetic", "public"].includes(task.data.classification)) errors.push("data.classification must be synthetic or public");
    if (!str(task.data.fixture_provenance, 3, 500)) errors.push("data.fixture_provenance must be a non-empty description");
  }
  return [...new Set(errors)];
}

async function main() {
  const file = process.argv[2];
  if (!file) {
    process.stderr.write("Usage: node scripts/software-factory/validate-benchmark-task.mjs <task.json>\n");
    process.exitCode = 2;
    return;
  }
  try {
    const task = JSON.parse(await readFile(file, "utf8"));
    const errors = validateTask(task);
    if (errors.length) {
      process.stderr.write("Benchmark task invalid:\n" + errors.map((e) => "- " + e).join("\n") + "\n");
      process.exitCode = 1;
      return;
    }
    process.stdout.write("Benchmark task valid: " + task.task_id + "\n");
  } catch (error) {
    process.stderr.write("Unable to validate benchmark task: " + error.message + "\n");
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
export { validateTask };
