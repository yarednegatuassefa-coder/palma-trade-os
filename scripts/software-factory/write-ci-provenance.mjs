#!/usr/bin/env node
import { mkdir, writeFile, appendFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

function buildProvenance(env, generatedAt = new Date().toISOString()) {
  const required = ["GITHUB_REPOSITORY", "GITHUB_SHA", "GITHUB_REF", "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_WORKFLOW", "GITHUB_EVENT_NAME", "GITHUB_SERVER_URL", "PALMA_JOB_STATUS"];
  const missing = required.filter((key) => !env[key]);
  if (missing.length) throw new Error("Missing required GitHub Actions metadata: " + missing.join(", "));
  if (!/^[0-9a-f]{40}$/.test(env.GITHUB_SHA)) throw new Error("GITHUB_SHA must be a 40-character lowercase hexadecimal SHA");
  if (!/^\d+$/.test(env.GITHUB_RUN_ID) || !/^\d+$/.test(env.GITHUB_RUN_ATTEMPT)) throw new Error("Workflow run identifiers must be numeric");
  if (!["success", "failure", "cancelled"].includes(env.PALMA_JOB_STATUS)) throw new Error("PALMA_JOB_STATUS is unsupported");
  const server = env.GITHUB_SERVER_URL.replace(/\/$/, "");
  return {
    schema_version: 1,
    generated_at_utc: generatedAt,
    repository: env.GITHUB_REPOSITORY,
    commit_sha: env.GITHUB_SHA,
    ref: env.GITHUB_REF,
    event_name: env.GITHUB_EVENT_NAME,
    workflow: env.GITHUB_WORKFLOW,
    run_id: Number(env.GITHUB_RUN_ID),
    run_attempt: Number(env.GITHUB_RUN_ATTEMPT),
    job: "verify",
    job_status: env.PALMA_JOB_STATUS,
    run_url: server + "/" + env.GITHUB_REPOSITORY + "/actions/runs/" + env.GITHUB_RUN_ID
  };
}

function safeCell(value) {
  return String(value).replace(/[|\r\n\x00-\x1f]/g, " ").replace(/`/g, "\\`");
}

function renderSummary(record) {
  return [
    "## CI provenance",
    "",
    "| Field | Value |",
    "|---|---|",
    "| Repository | " + safeCell(record.repository) + " |",
    "| Commit | `" + safeCell(record.commit_sha) + "` |",
    "| Ref | " + safeCell(record.ref) + " |",
    "| Workflow | " + safeCell(record.workflow) + " |",
    "| Event | " + safeCell(record.event_name) + " |",
    "| Verify job | " + safeCell(record.job_status) + " |",
    "| Run | " + safeCell(record.run_url) + " |",
    "| Generated (UTC) | " + safeCell(record.generated_at_utc) + " |",
    "",
    "This record contains GitHub Actions provenance only; it contains no application/customer telemetry or secret values.",
    ""
  ].join("\n");
}

async function main() {
  const record = buildProvenance(process.env);
  await mkdir("artifacts/software-factory", { recursive: true });
  await writeFile("artifacts/software-factory/ci-provenance.json", JSON.stringify(record, null, 2) + "\n");
  if (process.env.GITHUB_STEP_SUMMARY) await appendFile(process.env.GITHUB_STEP_SUMMARY, renderSummary(record));
  process.stdout.write("Wrote CI provenance for " + record.repository + "@" + record.commit_sha + "\n");
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    process.stderr.write(error.message + "\n");
    process.exitCode = 1;
  });
}

export { buildProvenance, renderSummary };
