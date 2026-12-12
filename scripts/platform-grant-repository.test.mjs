import test from "node:test";
import assert from "node:assert/strict";
import { validatePalmaGrantSnapshotPayload } from "../src/lib/platform/server/grant-repository-policy.mjs";

const companyId = "company-a";
const payload = {
  companyId,
  policyVersion: 3,
  loadedAt: "2026-12-13T12:00:00.000Z",
  grants: [{
    grantId: "grant-1",
    companyId,
    subjectType: "role",
    subjectId: "finance",
    permissionId: "finance.journal.draft",
    effect: "allow",
    active: true,
    grantVersion: 1,
    createdBy: "founder-a",
    createdAt: "2026-12-13T11:59:00.000Z",
  }],
};

test("trusted repository payload validator accepts a valid company-scoped snapshot", () => {
  const result = validatePalmaGrantSnapshotPayload(companyId, payload);
  assert.equal(result.ok, true);
  assert.equal(result.snapshot.grantCount, 1);
});

test("trusted repository payload validator fails closed on unavailable or malformed payloads", () => {
  assert.equal(validatePalmaGrantSnapshotPayload(companyId, null).code, "POLICY_UNAVAILABLE");
  assert.equal(validatePalmaGrantSnapshotPayload(companyId, []).code, "POLICY_UNAVAILABLE");
  assert.equal(validatePalmaGrantSnapshotPayload("", payload).code, "INVALID_REQUEST_COMPANY");
});

test("trusted repository payload validator rejects cross-company snapshots", () => {
  assert.equal(validatePalmaGrantSnapshotPayload("company-b", payload).code, "POLICY_SCOPE_MISMATCH");
});

test("trusted repository payload validator propagates malformed grant rejection", () => {
  const invalid = { ...payload, grants: [{ ...payload.grants[0], permissionId: "root.all" }] };
  assert.equal(validatePalmaGrantSnapshotPayload(companyId, invalid).code, "INVALID_GRANT_VALUE");
});
