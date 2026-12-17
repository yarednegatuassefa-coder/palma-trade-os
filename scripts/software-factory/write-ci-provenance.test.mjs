import test from "node:test";
import assert from "node:assert/strict";
import { buildProvenance, renderSummary } from "./write-ci-provenance.mjs";

const env = {
  GITHUB_REPOSITORY: "owner/repository",
  GITHUB_SHA: "a".repeat(40),
  GITHUB_REF: "refs/pull/83/merge",
  GITHUB_RUN_ID: "123456",
  GITHUB_RUN_ATTEMPT: "2",
  GITHUB_WORKFLOW: "Palma Control Tower CI",
  GITHUB_EVENT_NAME: "pull_request",
  GITHUB_SERVER_URL: "https://github.com/",
  PALMA_JOB_STATUS: "success"
};

test("builds a commit-linked provenance record from explicit workflow metadata", () => {
  const record = buildProvenance(env, "2026-12-17T00:00:00.000Z");
  assert.equal(record.repository, "owner/repository");
  assert.equal(record.commit_sha, "a".repeat(40));
  assert.equal(record.run_id, 123456);
  assert.equal(record.run_url, "https://github.com/owner/repository/actions/runs/123456");
  assert.equal(record.job_status, "success");
  assert.deepEqual(Object.keys(record).sort(), [
    "commit_sha", "event_name", "generated_at_utc", "job", "job_status",
    "ref", "repository", "run_attempt", "run_id", "run_url", "schema_version", "workflow"
  ].sort());
});

test("rejects incomplete or malformed workflow metadata", () => {
  assert.throws(() => buildProvenance({ ...env, GITHUB_SHA: "unknown" }), /GITHUB_SHA/);
  assert.throws(() => buildProvenance({ ...env, GITHUB_RUN_ID: "run-1" }), /numeric/);
  assert.throws(() => buildProvenance({ ...env, PALMA_JOB_STATUS: "unknown" }), /unsupported/);
  const { GITHUB_SHA, ...missing } = env;
  assert.throws(() => buildProvenance(missing), /GITHUB_SHA/);
});

test("renders a compact summary with the immutable commit and run link", () => {
  const summary = renderSummary(buildProvenance(env, "2026-12-17T00:00:00.000Z"));
  assert.match(summary, /a{40}/);
  assert.match(summary, /actions\/runs\/123456/);
  assert.match(summary, /no application\/customer telemetry/);
});

test("escapes untrusted ref text before placing it in the Markdown summary", () => {
  const record = buildProvenance({ ...env, GITHUB_REF: "refs/heads/test|injected\n|row" });
  const summary = renderSummary(record);
  assert.doesNotMatch(summary, /test\|injected/);
  assert.equal((summary.match(/\| Field \| Value \|/g) || []).length, 1);
});
