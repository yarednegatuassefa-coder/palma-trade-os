#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const required = {
  root: ["schema_version", "experiment_id", "created_at_utc", "repository", "commit_sha", "environment", "hypothesis", "baseline", "risk", "budget", "decision_criteria", "verification", "outcome", "learning"],
  hypothesis: ["problem", "proposed_change", "primary_metric", "guardrail_metrics"],
  baseline: ["measurement_status", "value", "measurement_window", "source", "sample_size"],
  risk: ["data_classification", "allowed_data_sources", "risk_tier", "human_approver"],
  budget: ["max_wall_clock_minutes", "max_calls", "max_spend", "actual_cost"],
  decision_criteria: ["success_threshold", "failure_threshold", "stop_conditions"],
  verification: ["checks_run", "evidence_links"],
  outcome: ["result", "decision", "measured_outcome"],
  learning: ["what_was_learned", "reuse", "avoid"]
};
const allowedKeys = {
  root: [...required.root, "pull_request"],
  hypothesis: [...required.hypothesis],
  baseline: [...required.baseline, "limitations"],
  risk: [...required.risk],
  budget: [...required.budget],
  decision_criteria: [...required.decision_criteria],
  verification: [...required.verification],
  outcome: [...required.outcome],
  learning: [...required.learning],
  actual_cost: ["amount", "currency", "provider", "model", "billing_window", "method"]
};
const enums = {
  environment: ["local", "ci", "staging", "production"],
  data_classification: ["public", "internal", "confidential", "restricted", "synthetic"],
  risk_tier: ["low", "medium", "high", "critical"],
  result: ["SUPPORTED", "REJECTED", "INCONCLUSIVE", "NOT RUN"],
  decision: ["ACCEPT", "REVISE", "ROLLBACK", "ARCHIVE", "PENDING"],
  measurement_status: ["observed", "derived", "unavailable"]
};
const object = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const nonEmpty = (v) => typeof v === "string" && v.trim().length > 0;
const arrayOfStrings = (v) => Array.isArray(v) && v.every(nonEmpty);

function privacyFindings(value, path = "root", findings = []) {
  if (Array.isArray(value)) {
    value.forEach((item, i) => privacyFindings(item, path + "[" + i + "]", findings));
  } else if (object(value)) {
    for (const [key, item] of Object.entries(value)) {
      if (/(password|secret|token|authorization|api[_-]?key|private[_-]?key|access[_-]?key|credential|patient|medical[_-]?record|payment[_-]?card|card[_-]?number|cvv|ssn|phone|mobile|email[_-]?address)/i.test(key)) {
        findings.push(path + "." + key + " is a prohibited sensitive-data field");
      }
      privacyFindings(item, path + "." + key, findings);
    }
  } else if (typeof value === "string") {
    const patterns = [
      [/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i, "email address"],
      [/\b(?:gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,})\b/, "GitHub credential"],
      [/\bAKIA[0-9A-Z]{16}\b/, "AWS access key"],
      [/\bsk-[A-Za-z0-9_-]{20,}\b/, "API secret"],
      [/\bBearer\s+[A-Za-z0-9._~+/-]{12,}/i, "bearer token"],
      [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, "private key"]
    ];
    for (const [pattern, label] of patterns) if (pattern.test(value)) findings.push(path + " contains a possible " + label);
    if (/\b(?:phone|mobile|telephone)\b/i.test(path) && /\+?\d[\d ()-]{6,}\d/.test(value)) findings.push(path + " contains a possible phone number");
  }
  return findings;
}

function validate(record) {
  const errors = [];
  const need = (obj, keys, path) => {
    for (const key of keys) if (!(key in obj)) errors.push(path + "." + key + " is required");
  };
  if (!object(record)) return ["record must be a JSON object"];
  need(record, required.root, "root");
  for (const key of Object.keys(record)) if (!allowedKeys.root.includes(key)) errors.push("root." + key + " is not allowed");
  if (record.schema_version !== 1) errors.push("schema_version must equal 1");
  if (!nonEmpty(record.experiment_id) || !nonEmpty(record.repository)) errors.push("experiment_id and repository must be non-empty strings");
  if (typeof record.created_at_utc !== "string" || Number.isNaN(Date.parse(record.created_at_utc)) || !/(Z|[+-]\d{2}:\d{2})$/.test(record.created_at_utc)) errors.push("created_at_utc must be an ISO date-time with timezone");
  if (typeof record.commit_sha !== "string" || !/^[0-9a-f]{40}$/.test(record.commit_sha)) errors.push("commit_sha must be a 40-character lowercase hexadecimal SHA");
  for (const [key, allowed] of Object.entries(enums)) {
    const value = ["data_classification", "risk_tier"].includes(key) ? record.risk?.[key]
      : ["result", "decision"].includes(key) ? record.outcome?.[key]
      : key === "measurement_status" ? record.baseline?.[key] : record[key];
    if (!allowed.includes(value)) errors.push(key + " has an unsupported value");
  }
  for (const [section, keys] of Object.entries(required).filter(([k]) => k !== "root")) {
    const value = record[section];
    if (!object(value)) { errors.push(section + " must be an object"); continue; }
    need(value, keys, section);
    for (const key of Object.keys(value)) if (!allowedKeys[section].includes(key)) errors.push(section + "." + key + " is not allowed");
  }
  if (object(record.hypothesis)) {
    for (const k of ["problem", "proposed_change", "primary_metric"]) if (!nonEmpty(record.hypothesis[k])) errors.push("hypothesis." + k + " must be non-empty");
    if (!arrayOfStrings(record.hypothesis.guardrail_metrics)) errors.push("hypothesis.guardrail_metrics must be an array of non-empty strings");
  }
  if (object(record.baseline)) {
    if (!nonEmpty(record.baseline.measurement_window) || !nonEmpty(record.baseline.source)) errors.push("baseline measurement_window and source are required");
    if (record.baseline.sample_size !== null && (!Number.isInteger(record.baseline.sample_size) || record.baseline.sample_size < 0)) errors.push("baseline.sample_size must be a non-negative integer or null");
    if (record.baseline.measurement_status === "unavailable" && record.baseline.value !== null) errors.push("unavailable baseline must have a null value");
    if (["observed", "derived"].includes(record.baseline.measurement_status) && record.baseline.value === null) errors.push("observed or derived baseline must include a value");
    if (record.baseline.limitations !== undefined && !arrayOfStrings(record.baseline.limitations)) errors.push("baseline.limitations must be an array of non-empty strings");
  }
  if (object(record.risk) && !arrayOfStrings(record.risk.allowed_data_sources)) errors.push("risk.allowed_data_sources must be an array of non-empty strings");
  if (object(record.budget)) {
    for (const k of ["max_wall_clock_minutes", "max_calls", "max_spend"]) if (record.budget[k] !== null && (typeof record.budget[k] !== "number" || !Number.isFinite(record.budget[k]) || record.budget[k] < 0)) errors.push("budget." + k + " must be non-negative or null");
    if (record.budget.max_calls !== null && !Number.isInteger(record.budget.max_calls)) errors.push("budget.max_calls must be an integer or null");
    const cost = record.budget.actual_cost;
    if (cost !== null) {
      if (!object(cost)) errors.push("budget.actual_cost must be null or an object");
      else {
        for (const k of ["amount", "currency", "provider", "model", "billing_window", "method"]) if (!(k in cost)) errors.push("budget.actual_cost." + k + " is required");
        for (const k of Object.keys(cost)) if (!allowedKeys.actual_cost.includes(k)) errors.push("budget.actual_cost." + k + " is not allowed");
        if (typeof cost.amount !== "number" || !Number.isFinite(cost.amount) || cost.amount < 0) errors.push("budget.actual_cost.amount must be a non-negative number");
        for (const k of ["currency", "provider", "billing_window"]) if (!nonEmpty(cost[k])) errors.push("budget.actual_cost." + k + " must be non-empty");
        if (cost.model !== null && !nonEmpty(cost.model)) errors.push("budget.actual_cost.model must be a non-empty string or null");
        if (!["provider_reported", "invoice", "manual_record"].includes(cost.method)) errors.push("budget.actual_cost.method is unsupported");
      }
    }
  }
  if (object(record.decision_criteria) && (!nonEmpty(record.decision_criteria.success_threshold) || !nonEmpty(record.decision_criteria.failure_threshold) || !arrayOfStrings(record.decision_criteria.stop_conditions))) errors.push("decision criteria require thresholds and a stop_conditions array of non-empty strings");
  if (object(record.verification)) {
    if (!arrayOfStrings(record.verification.checks_run) || !arrayOfStrings(record.verification.evidence_links)) errors.push("verification checks_run and evidence_links must be arrays of non-empty strings");
    if (object(record.outcome) && record.outcome.result !== "NOT RUN" && Array.isArray(record.verification.evidence_links) && record.verification.evidence_links.length === 0) errors.push("completed experiment outcomes require at least one evidence link");
  }
  if (object(record.outcome) && !nonEmpty(record.outcome.measured_outcome)) errors.push("outcome.measured_outcome must be non-empty");
  if (object(record.learning) && (!nonEmpty(record.learning.what_was_learned) || !arrayOfStrings(record.learning.reuse) || !arrayOfStrings(record.learning.avoid))) errors.push("learning fields are incomplete");
  errors.push(...privacyFindings(record));
  return [...new Set(errors)];
}

async function main() {
  const file = process.argv[2];
  if (!file) {
    process.stderr.write("Usage: node scripts/software-factory/validate-experiment-ledger.mjs <record.json>\n");
    process.exitCode = 2;
    return;
  }
  try {
    const record = JSON.parse(await readFile(file, "utf8"));
    const errors = validate(record);
    if (errors.length) {
      process.stderr.write("Experiment record invalid:\n" + errors.map((e) => "- " + e).join("\n") + "\n");
      process.exitCode = 1;
      return;
    }
    process.stdout.write("Experiment record valid: " + record.experiment_id + "\n");
  } catch (error) {
    process.stderr.write("Unable to validate experiment record: " + error.message + "\n");
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
export { validate };
