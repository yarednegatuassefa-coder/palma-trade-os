#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const sha40 = (v) => typeof v === "string" && /^[0-9a-f]{40}$/.test(v) && !/^0{40}$/.test(v);
const sha64 = (v) => typeof v === "string" && /^[0-9a-f]{64}$/.test(v);
const obj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const exact = (v, keys) => obj(v) && Object.keys(v).length === keys.length && keys.every((k) => Object.hasOwn(v, k));
const runKeys = ["run_id", "commit", "acceptance_suite_sha256", "environment_fingerprint", "outcome", "failure_kind", "passed", "failed", "infrastructure_errors"];
const rootKeys = ["schema_version", "task_id", "base_commit", "reference_commit", "acceptance_suite_sha256", "environment_fingerprint", "base_run", "reference_run", "evaluator", "evaluated_at"];

function validateValidityEvidence(evidence) {
  const errors = [];
  if (!obj(evidence)) return ["evidence must be a JSON object"];
  for (const key of Object.keys(evidence)) if (!rootKeys.includes(key)) errors.push("root." + key + " is not allowed");
  for (const key of rootKeys) if (!Object.hasOwn(evidence, key)) errors.push("root." + key + " is required");
  if (evidence.schema_version !== 1) errors.push("schema_version must equal 1");
  if (typeof evidence.task_id !== "string" || !/^PALMA-[A-Z0-9-]{3,40}$/.test(evidence.task_id)) errors.push("task_id is invalid");
  if (!sha40(evidence.base_commit)) errors.push("base_commit must be a real 40-character lowercase SHA");
  if (!sha40(evidence.reference_commit)) errors.push("reference_commit must be a real 40-character lowercase SHA");
  if (evidence.base_commit === evidence.reference_commit) errors.push("base_commit and reference_commit must differ");
  if (!sha64(evidence.acceptance_suite_sha256)) errors.push("acceptance_suite_sha256 must be a 64-character SHA-256 digest");
  if (typeof evidence.environment_fingerprint !== "string" || evidence.environment_fingerprint.length < 16 || evidence.environment_fingerprint.length > 128) errors.push("environment_fingerprint must contain 16–128 characters");
  if (typeof evidence.evaluator !== "string" || evidence.evaluator.trim().length < 3 || evidence.evaluator.length > 80) errors.push("evaluator must contain 3–80 characters");
  if (typeof evidence.evaluated_at !== "string" || Number.isNaN(Date.parse(evidence.evaluated_at)) || !/(Z|[+-]\d{2}:\d{2})$/.test(evidence.evaluated_at)) errors.push("evaluated_at must be an ISO timestamp with timezone");

  for (const name of ["base_run", "reference_run"]) {
    const run = evidence[name];
    if (!exact(run, runKeys)) {
      errors.push(name + " must contain exactly: " + runKeys.join(", "));
      continue;
    }
    if (typeof run.run_id !== "string" || run.run_id.length < 8 || run.run_id.length > 128) errors.push(name + ".run_id is invalid");
    if (!sha40(run.commit)) errors.push(name + ".commit must be a real 40-character lowercase SHA");
    if (!sha64(run.acceptance_suite_sha256)) errors.push(name + ".acceptance_suite_sha256 must be SHA-256");
    if (typeof run.environment_fingerprint !== "string" || run.environment_fingerprint.length < 16 || run.environment_fingerprint.length > 128) errors.push(name + ".environment_fingerprint is invalid");
    if (!["passed", "failed", "error"].includes(run.outcome)) errors.push(name + ".outcome is invalid");
    if (!["none", "assertion", "infrastructure", "unknown"].includes(run.failure_kind)) errors.push(name + ".failure_kind is invalid");
    for (const field of ["passed", "failed", "infrastructure_errors"]) if (!Number.isInteger(run[field]) || run[field] < 0) errors.push(name + "." + field + " must be a non-negative integer");
    if (Number.isInteger(run.passed) && Number.isInteger(run.failed) && run.passed + run.failed === 0) errors.push(name + " must report at least one executed acceptance test");
  }

  const base = evidence.base_run, reference = evidence.reference_run;
  if (exact(base, runKeys) && exact(reference, runKeys)) {
    if (base.run_id === reference.run_id) errors.push("base_run and reference_run must be separate executions");
    if (base.commit !== evidence.base_commit) errors.push("base_run.commit must match base_commit");
    if (reference.commit !== evidence.reference_commit) errors.push("reference_run.commit must match reference_commit");
    for (const [name, run] of [["base_run", base], ["reference_run", reference]]) {
      if (run.acceptance_suite_sha256 !== evidence.acceptance_suite_sha256) errors.push(name + " must use the pinned acceptance suite digest");
      if (run.environment_fingerprint !== evidence.environment_fingerprint) errors.push(name + " must use the pinned environment fingerprint");
      if (run.infrastructure_errors !== 0 || run.outcome === "error" || run.failure_kind === "infrastructure" || run.failure_kind === "unknown") errors.push(name + " contains infrastructure/unknown failure and cannot establish task validity");
    }
    if (base.outcome !== "failed" || base.failed < 1 || base.failure_kind !== "assertion") errors.push("base_run must fail at least one acceptance assertion (not infrastructure)");
    if (reference.outcome !== "passed" || reference.failed !== 0 || reference.passed < 1 || reference.failure_kind !== "none") errors.push("reference_run must pass every acceptance test with no failures");
  }
  return [...new Set(errors)];
}

async function main() {
  const file = process.argv[2];
  if (!file) {
    process.stderr.write("Usage: node scripts/software-factory/validate-benchmark-validity.mjs <evidence.json>\n");
    process.exitCode = 2;
    return;
  }
  try {
    const evidence = JSON.parse(await readFile(file, "utf8"));
    const errors = validateValidityEvidence(evidence);
    if (errors.length) {
      process.stderr.write("Benchmark validity evidence rejected:\n" + errors.map((e) => "- " + e).join("\n") + "\n");
      process.exitCode = 1;
      return;
    }
    process.stdout.write("Benchmark task validity evidence accepted: " + evidence.task_id + "\n");
  } catch (error) {
    process.stderr.write("Unable to validate benchmark validity evidence: " + error.message + "\n");
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
export { validateValidityEvidence };
