#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const required = {
  root: ["schema_version", "experiment_id", "created_at_utc", "repository", "commit_sha", "environment", "hypothesis", "baseline", "risk", "budget", "decision_criteria", "verification", "outcome", "learning"],
  hypothesis: ["problem", "proposed_change", "primary_metric"],
  baseline: ["value", "measurement_window", "source", "sample_size"],
  risk: ["data_classification", "allowed_data_sources", "risk_tier", "human_approver"],
  budget: ["max_wall_clock_minutes", "max_calls", "max_spend", "actual_cost"],
  decision_criteria: ["success_threshold", "failure_threshold", "stop_conditions"],
  verification: ["checks_run", "evidence_links"],
  outcome: ["result", "decision", "measured_outcome"],
  learning: ["what_was_learned", "reuse", "avoid"]
};
const enums = {
  environment: ["local", "ci", "staging", "production"],
  data_classification: ["public", "internal", "confidential", "restricted", "synthetic"],
  risk_tier: ["low", "medium", "high", "critical"],
  result: ["SUPPORTED", "REJECTED", "INCONCLUSIVE", "NOT RUN"],
  decision: ["ACCEPT", "REVISE", "ROLLBACK", "ARCHIVE", "PENDING"]
};

function validate(record) {
  const errors = [];
  const object = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
  const nonEmpty = (v) => typeof v === "string" && v.trim().length > 0;
  const need = (obj, keys, path) => {
    for (const key of keys) if (!(key in obj)) errors.push(path + "." + key + " is required");
  };
  if (!object(record)) return ["record must be a JSON object"];
  need(record, required.root, "root");
  if (record.schema_version !== 1) errors.push("schema_version must equal 1");
  for (const key of ["experiment_id", "repository"]) if (!nonEmpty(record[key])) errors.push(key + " must be a non-empty string");
  if (typeof record.created_at_utc !== "string" || Number.isNaN(Date.parse(record.created_at_utc))) errors.push("created_at_utc must be a valid date-time");
  if (record.commit_sha !== null && (typeof record.commit_sha !== "string" || !/^[0-9a-f]{40}$/.test(record.commit_sha))) errors.push("commit_sha must be null or a 40-character lowercase hexadecimal SHA");
  for (const [key, allowed] of Object.entries(enums)) {
    const value = key === "data_classification" || key === "risk_tier" ? record.risk?.[key] : key === "result" || key === "decision" ? record.outcome?.[key] : record[key];
    if (!allowed.includes(value)) errors.push(key + " has an unsupported value");
  }
  for (const [section, keys] of Object.entries(required).filter(([k]) => k !== "root")) {
    const value = record[section];
    if (!object(value)) { errors.push(section + " must be an object"); continue; }
    need(value, keys, section);
  }
  if (object(record.hypothesis)) for (const k of required.hypothesis) if (!nonEmpty(record.hypothesis[k])) errors.push("hypothesis." + k + " must be non-empty");
  if (object(record.baseline)) {
    if (!nonEmpty(record.baseline.measurement_window) || !nonEmpty(record.baseline.source)) errors.push("baseline measurement_window and source are required");
    if (record.baseline.sample_size !== null && (!Number.isInteger(record.baseline.sample_size) || record.baseline.sample_size < 0)) errors.push("baseline.sample_size must be a non-negative integer or null");
  }
  if (object(record.risk) && !Array.isArray(record.risk.allowed_data_sources)) errors.push("risk.allowed_data_sources must be an array");
  if (object(record.budget)) {
    for (const k of ["max_wall_clock_minutes", "max_calls", "max_spend"]) if (record.budget[k] !== null && (typeof record.budget[k] !== "number" || record.budget[k] < 0)) errors.push("budget." + k + " must be non-negative or null");
    const cost = record.budget.actual_cost;
    if (cost !== null) {
      if (!object(cost)) errors.push("budget.actual_cost must be null or an object");
      else {
        for (const k of ["amount", "currency", "provider", "billing_window", "method"]) if (!(k in cost)) errors.push("budget.actual_cost." + k + " is required");
        if (typeof cost.amount !== "number" || cost.amount < 0) errors.push("budget.actual_cost.amount must be a non-negative number");
        if (!nonEmpty(cost.currency) || !nonEmpty(cost.provider) || !nonEmpty(cost.billing_window)) errors.push("actual cost currency, provider, and billing_window must be non-empty");
        if (!["provider_reported", "invoice", "manual_record"].includes(cost.method)) errors.push("budget.actual_cost.method is unsupported");
      }
    }
  }
  if (object(record.decision_criteria) && (!nonEmpty(record.decision_criteria.success_threshold) || !nonEmpty(record.decision_criteria.failure_threshold) || !Array.isArray(record.decision_criteria.stop_conditions))) errors.push("decision criteria require thresholds and a stop_conditions array");
  if (object(record.verification) && (!Array.isArray(record.verification.checks_run) || !Array.isArray(record.verification.evidence_links))) errors.push("verification checks_run and evidence_links must be arrays");
  if (object(record.outcome) && !nonEmpty(record.outcome.measured_outcome)) errors.push("outcome.measured_outcome must be non-empty");
  if (object(record.learning) && (!nonEmpty(record.learning.what_was_learned) || !Array.isArray(record.learning.reuse) || !Array.isArray(record.learning.avoid))) errors.push("learning fields are incomplete");
  return errors;
}

async function main() {
  const file = process.argv[2];
  if (!file) {
    process.stderr.write("Usage: node scripts/software-factory/validate-experiment-ledger.mjs <record.json>\\n");
    process.exitCode = 2;
    return;
  }
  try {
    const record = JSON.parse(await readFile(file, "utf8"));
    const errors = validate(record);
    if (errors.length) {
      process.stderr.write("Experiment record invalid:\\n" + errors.map((e) => "- " + e).join("\\n") + "\\n");
      process.exitCode = 1;
      return;
    }
    process.stdout.write("Experiment record valid: " + record.experiment_id + "\\n");
  } catch (error) {
    process.stderr.write("Unable to validate experiment record: " + error.message + "\\n");
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
export { validate };
