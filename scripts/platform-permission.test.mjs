import test from "node:test";
import assert from "node:assert/strict";
import { evaluatePalmaPermission, listPalmaPermissions, PALMA_INITIAL_POLICY_VERSION } from "../src/lib/platform/server/permission-policy.mjs";
import { createPalmaGrantSnapshot } from "../src/lib/platform/server/grant-snapshot.mjs";

const userId = "user-1";
const companyA = "company-a";
const companyB = "company-b";
const principal = { userId, memberships: [{ company_id: companyA, role: "finance", active: true }] };
const now = "2026-12-13T12:00:00.000Z";
const grant = (overrides = {}) => ({
  grantId: "grant-1",
  companyId: companyA,
  subjectType: "role",
  subjectId: "finance",
  permissionId: "finance.journal.draft",
  effect: "allow",
  active: true,
  grantVersion: 1,
  createdBy: "founder-user",
  createdAt: "2026-12-01T00:00:00.000Z",
  ...overrides,
});
const snapshot = (grants = [grant()], overrides = {}) => {
  const result = createPalmaGrantSnapshot({
    companyId: companyA,
    policyVersion: PALMA_INITIAL_POLICY_VERSION,
    loadedAt: now,
    grants,
    ...overrides,
  });
  assert.equal(result.ok, true, result.code);
  return result.snapshot;
};
const evaluate = (overrides = {}) => evaluatePalmaPermission({
  principal,
  companyId: companyA,
  resourceCompanyId: companyA,
  resourceId: "resource-1",
  permissionId: "finance.journal.draft",
  grantSnapshot: snapshot(),
  evaluatedAt: now,
  ...overrides,
});
const approvalFor = (permissionId, overrides = {}) => ({
  status: "approved",
  companyId: companyA,
  permissionId,
  resourceId: "journal-1",
  requestedBy: "maker",
  approvedBy: userId,
  ...overrides,
});

test("permission catalogue has unique, namespaced identifiers and makes no role grants", () => {
  const permissions = listPalmaPermissions();
  const ids = permissions.map((item) => item.id);
  assert.equal(new Set(ids).size, ids.length);
  assert.ok(ids.every((id) => /^[a-z]+(?:\.[a-z_]+)+$/.test(id)));
  assert.ok(permissions.every((item) => item.implementationStatus === "catalog_only_no_role_grants"));
});

test("permission engine allows only an explicit active company-scoped role grant", () => {
  assert.equal(evaluate().allowed, true);
});

test("permission engine denies missing, inactive and expired grants", () => {
  assert.equal(evaluate({ grantSnapshot: snapshot([]) }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant({ active: false, revokedAt: now })]) }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant({ validUntil: now })]) }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant({ validFrom: "2026-12-13T12:00:01.000Z" })]) }).code, "NO_EXPLICIT_GRANT");
});

test("permission engine gives explicit deny precedence over allow", () => {
  const deny = grant({ grantId: "grant-2", subjectType: "user", subjectId: userId, effect: "deny" });
  assert.equal(evaluate({ grantSnapshot: snapshot([grant(), deny]) }).code, "EXPLICIT_DENY");
});

test("permission engine rejects ambiguous duplicate company memberships", () => {
  const ambiguous = { userId, memberships: [
    { company_id: companyA, role: "finance", active: true },
    { company_id: companyA, role: "founder_a", active: true },
  ] };
  assert.equal(evaluate({ principal: ambiguous }).code, "AMBIGUOUS_MEMBERSHIP_CONTEXT");
});

test("permission engine denies cross-company resources and unassigned companies", () => {
  assert.equal(evaluate({ resourceCompanyId: companyB }).code, "CROSS_COMPANY_RESOURCE");
  assert.equal(evaluate({ resourceCompanyId: undefined }).code, "INVALID_RESOURCE_COMPANY");
  assert.equal(evaluate({ companyId: companyB, resourceCompanyId: companyB }).code, "NO_ACTIVE_COMPANY_MEMBERSHIP");
});

test("permission engine denies unknown permissions and unavailable or malformed policy", () => {
  assert.equal(evaluate({ permissionId: "root.all" }).code, "UNKNOWN_PERMISSION");
  assert.equal(evaluate({ grantSnapshot: null }).code, "POLICY_UNAVAILABLE");
  assert.equal(evaluate({ grantSnapshot: { ...snapshot(), grantCount: 99 } }).code, "POLICY_MALFORMED");
  assert.equal(evaluate({ grantSnapshot: { ...snapshot(), policyVersion: 0 } }).code, "POLICY_MALFORMED");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant()], { policyVersion: 2 }) }).allowed, true);
  assert.equal(evaluate({ grantSnapshot: snapshot([grant()], { policyVersion: 99 }) }).allowed, true);
  assert.equal(evaluate({ grantSnapshot: { ...snapshot(), companyId: companyB } }).code, "POLICY_SCOPE_MISMATCH");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant()], { loadedAt: "2026-12-13T11:59:29.000Z" }) }).code, "POLICY_SNAPSHOT_STALE");
  assert.equal(evaluate({ grantSnapshot: snapshot([grant()], { loadedAt: "2026-12-13T12:00:01.000Z" }) }).code, "POLICY_SNAPSHOT_FROM_FUTURE");
});

test("user-specific grants work without widening other company or role access", () => {
  const userGrant = grant({ subjectType: "user", subjectId: userId });
  assert.equal(evaluate({ grantSnapshot: snapshot([userGrant]) }).allowed, true);
  assert.equal(evaluate({ grantSnapshot: snapshot([grant({ subjectId: "founder_a" })]) }).code, "NO_EXPLICIT_GRANT");
});

test("maker-checker request phase checks the maker grant without pretending approval exists", () => {
  const permissionId = "finance.journal.approve";
  const input = { permissionId, grantSnapshot: snapshot([grant({ permissionId })]), resourceId: "journal-1", approvalStage: "request" };
  assert.equal(evaluate(input).allowed, true);
  assert.equal(evaluate({ ...input, grantSnapshot: snapshot([]) }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ ...input, grantSnapshot: snapshot([grant({ permissionId }), grant({ grantId: "deny", permissionId, subjectType: "user", subjectId: userId, effect: "deny" })]) }).code, "EXPLICIT_DENY");
  assert.equal(evaluate({ ...input, approvalStage: "invalid" }).code, "INVALID_APPROVAL_STAGE");
});

test("maker-checker permissions require distinct requester and approver", () => {
  const permissionId = "finance.journal.approve";
  const input = { permissionId, grantSnapshot: snapshot([grant({ permissionId })]), resourceId: "journal-1" };
  assert.equal(evaluate(input).code, "INDEPENDENT_APPROVAL_REQUIRED");
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { requestedBy: userId, approvedBy: userId }) }).code, "MAKER_CHECKER_CONFLICT");
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId) }).allowed, true);
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { approvedBy: "someone-else" }) }).code, "APPROVER_IDENTITY_MISMATCH");
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { resourceId: "another-journal" }) }).code, "INDEPENDENT_APPROVAL_REQUIRED");
});

test("journal posting requires maker, checker and executor to be three distinct people", () => {
  const permissionId = "finance.journal.post";
  const input = { permissionId, grantSnapshot: snapshot([grant({ permissionId })]), resourceId: "journal-1" };
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { approvedBy: "checker", executorId: userId }) }).allowed, true);
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { requestedBy: userId, approvedBy: "checker", executorId: userId }) }).code, "INDEPENDENT_EXECUTOR_REQUIRED");
  assert.equal(evaluate({ ...input, approval: approvalFor(permissionId, { approvedBy: userId, executorId: userId }) }).code, "INDEPENDENT_EXECUTOR_REQUIRED");
});

test("permission engine rejects malformed principal and evaluation timestamp", () => {
  assert.equal(evaluate({ principal: null }).code, "INVALID_PRINCIPAL");
  assert.equal(evaluate({ evaluatedAt: "not-a-date" }).code, "INVALID_POLICY_EVALUATION_TIME");
});

test("grant snapshot rejects malformed, cross-company, duplicate and invalid records", () => {
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ companyId: companyB })] }).code, "INVALID_GRANT_VALUE");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant(), grant({ grantId: "grant-2" })] }).code, "DUPLICATE_GRANT_SUBJECT_PERMISSION");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant(), grant({ grantId: "grant-1", subjectId: "founder_a" })] }).code, "DUPLICATE_GRANT_ID");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ validFrom: "2026-12-14T00:00:00.000Z", validUntil: "2026-12-13T00:00:00.000Z" })] }).code, "INVALID_GRANT_VALIDITY_WINDOW");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ createdAt: "2026-02-31T00:00:00.000Z" })] }).code, "INVALID_GRANT_VALUE");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ extra: "not-allowed" })] }).code, "INVALID_GRANT_FIELDS");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ active: false })] }).code, "INACTIVE_GRANT_MISSING_REVOCATION");
  assert.equal(createPalmaGrantSnapshot({ companyId: companyA, policyVersion: 1, loadedAt: now, grants: [grant({ active: false, revokedAt: "2026-11-30T00:00:00.000Z" })] }).code, "REVOCATION_PRECEDES_CREATION");
});

test("grant snapshot is immutable and deterministically ordered", () => {
  const result = createPalmaGrantSnapshot({
    companyId: companyA,
    policyVersion: 1,
    loadedAt: now,
    grants: [
      grant({ grantId: "grant-b", subjectId: "founder_a" }),
      grant({ grantId: "grant-a", subjectId: "finance" }),
    ],
  });
  assert.equal(result.ok, true);
  assert.deepEqual(result.snapshot.grants.map((item) => item.grantId), ["grant-a", "grant-b"]);
  assert.equal(Object.isFrozen(result.snapshot), true);
  assert.equal(Object.isFrozen(result.snapshot.grants), true);
  assert.equal(Object.isFrozen(result.snapshot.grants[0]), true);
});

test("grant snapshot rejects records whose creation or revocation occurs after snapshot load", () => {
  const base = { companyId: companyA, policyVersion: 1, loadedAt: now };
  assert.equal(createPalmaGrantSnapshot({
    ...base,
    grants: [grant({ createdAt: "2026-12-13T12:00:01.000Z" })],
  }).code, "GRANT_CREATED_AFTER_SNAPSHOT");
  assert.equal(createPalmaGrantSnapshot({
    ...base,
    grants: [grant({ active: false, revokedAt: "2026-12-13T12:00:01.000Z" })],
  }).code, "REVOCATION_AFTER_SNAPSHOT");
});

test("permission engine accepts monotonically advanced company policy versions", () => {
  for (const policyVersion of [2, 3, 17, 999]) {
    assert.equal(evaluate({ grantSnapshot: snapshot([grant()], { policyVersion }) }).allowed, true);
  }
});
