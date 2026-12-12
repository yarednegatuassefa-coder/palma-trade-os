import test from "node:test";
import assert from "node:assert/strict";
import { evaluatePalmaPermission, listPalmaPermissions } from "../src/lib/platform/server/permission-policy.mjs";

const userId = "user-1";
const companyA = "company-a";
const companyB = "company-b";
const principal = { userId, memberships: [{ company_id: companyA, role: "finance", active: true }] };
const now = "2026-12-13T12:00:00.000Z";
const grant = (overrides = {}) => ({ companyId: companyA, subjectType: "role", subjectId: "finance", permissionId: "finance.journal.draft", effect: "allow", active: true, ...overrides });
const evaluate = (overrides = {}) => evaluatePalmaPermission({ principal, companyId: companyA, resourceCompanyId: companyA, resourceId: "resource-1", permissionId: "finance.journal.draft", grants: [grant()], evaluatedAt: now, ...overrides });
const approvalFor = (permissionId, overrides = {}) => ({ status: "approved", companyId: companyA, permissionId, resourceId: "journal-1", requestedBy: "maker", approvedBy: userId, ...overrides });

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
  assert.equal(evaluate({ grants: [] }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ grants: [grant({ active: false })] }).code, "NO_EXPLICIT_GRANT");
  assert.equal(evaluate({ grants: [grant({ validUntil: "2026-12-13T12:00:00.000Z" })] }).code, "NO_EXPLICIT_GRANT");
});

test("permission engine gives explicit deny precedence over allow", () => {
  assert.equal(evaluate({ grants: [grant(), grant({ effect: "deny" })] }).code, "EXPLICIT_DENY");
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

test("permission engine denies unknown permissions and unavailable policy", () => {
  assert.equal(evaluate({ permissionId: "root.all" }).code, "UNKNOWN_PERMISSION");
  assert.equal(evaluate({ grants: null }).code, "POLICY_UNAVAILABLE");
});

test("user-specific grants work without widening other company or role access", () => {
  const userGrant = grant({ subjectType: "user", subjectId: userId });
  assert.equal(evaluate({ grants: [userGrant] }).allowed, true);
  assert.equal(evaluate({ grants: [grant({ subjectId: "founder_a" })] }).code, "NO_EXPLICIT_GRANT");
});

test("maker-checker permissions require distinct requester and approver", () => {
  const input = { permissionId: "finance.journal.approve", resourceId: "journal-1", grants: [grant({ permissionId: "finance.journal.approve" })] };
  assert.equal(evaluate(input).code, "INDEPENDENT_APPROVAL_REQUIRED");
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { requestedBy: userId, approvedBy: userId }) }).code, "MAKER_CHECKER_CONFLICT");
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId) }).allowed, true);
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { approvedBy: "someone-else" }) }).code, "APPROVER_IDENTITY_MISMATCH");
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { resourceId: "another-journal" }) }).code, "INDEPENDENT_APPROVAL_REQUIRED");
});

test("journal posting requires maker, checker and executor to be three distinct people", () => {
  const input = { permissionId: "finance.journal.post", resourceId: "journal-1", grants: [grant({ permissionId: "finance.journal.post" })] };
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { approvedBy: "checker", executorId: userId }) }).allowed, true);
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { requestedBy: userId, approvedBy: "checker", executorId: userId }) }).code, "INDEPENDENT_EXECUTOR_REQUIRED");
  assert.equal(evaluate({ ...input, approval: approvalFor(input.permissionId, { approvedBy: userId, executorId: userId }) }).code, "INDEPENDENT_EXECUTOR_REQUIRED");
});

test("permission engine rejects malformed principal and evaluation timestamp", () => {
  assert.equal(evaluate({ principal: null }).code, "INVALID_PRINCIPAL");
  assert.equal(evaluate({ evaluatedAt: "not-a-date" }).code, "INVALID_POLICY_EVALUATION_TIME");
});
