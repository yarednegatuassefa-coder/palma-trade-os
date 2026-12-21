import test from "node:test";
import assert from "node:assert/strict";
import { createPalmaAgentActionEnvelope, validatePalmaAgentApproval, validatePalmaAgentObservation, classifyPalmaAgentRecovery, verifyPalmaAgentCompletion } from "../src/lib/agent-security/action-contract.mjs";
const now = "2026-12-21T12:00:00.000Z";
const input = (overrides = {}) => ({
  companyId: "company-a", requestedBy: "maker-1", permissionId: "procurement.purchase_order.submit",
  actionType: "purchase_order.submit", resourceId: "po-123",
  arguments: { amountMinor: "5000000", currency: "ETB", supplierId: "supplier-7", lines: [{ sku: "SKU-1", qtyMilli: 1000 }] },
  expectedResourceVersion: 7, policyVersion: 3, idempotencyKey: "idempotency-key-0001",
  expiresAt: "2026-12-21T13:00:00.000Z", ...overrides,
});
const envelope = (overrides = {}) => createPalmaAgentActionEnvelope(input(overrides));
const approval = (actionDigest, overrides = {}) => ({
  approvalId: "approval-1", status: "approved", actionDigest, companyId: "company-a",
  permissionId: "procurement.purchase_order.submit", resourceId: "po-123", requestedBy: "maker-1",
  approvedBy: "checker-1", approvedAt: "2026-12-21T11:59:00.000Z", expiresAt: "2026-12-21T12:30:00.000Z", ...overrides,
});

test("action digest is stable across object key insertion order", () => {
  const a = envelope();
  const b = envelope({ arguments: { lines: [{ qtyMilli: 1000, sku: "SKU-1" }], supplierId: "supplier-7", currency: "ETB", amountMinor: "5000000" } });
  assert.equal(a.ok, true); assert.equal(a.actionDigest, b.actionDigest);
  assert.equal(Object.isFrozen(a.action.arguments), true);
  assert.equal(Object.isFrozen(a.action.arguments.lines), true);
  assert.throws(() => { a.action.arguments.amountMinor = "1"; }, TypeError);
});
test("digest changes when any material action field changes", () => {
  const base = envelope();
  for (const overrides of [
    { companyId: "company-b" }, { requestedBy: "maker-2" }, { permissionId: "procurement.purchase_order.approve" },
    { resourceId: "po-999" }, { arguments: { amountMinor: "5000001" } }, { expectedResourceVersion: 8 },
    { policyVersion: 4 }, { idempotencyKey: "idempotency-key-0002" },
  ]) assert.notEqual(envelope(overrides).actionDigest, base.actionDigest);
});
test("timestamps require canonical UTC millisecond precision", () => {
  assert.equal(envelope({ expiresAt: "2026-12-21T13:00:00Z" }).code, "INVALID_ACTION_EXPIRY");
  assert.equal(envelope({ expiresAt: "2026-12-21T13:00:00.000Z" }).ok, true);
  assert.equal(envelope({ expiresAt: "2026-12-21T13:00:00.1Z" }).code, "INVALID_ACTION_EXPIRY");
});
test("malformed action inputs fail closed", () => {
  assert.equal(createPalmaAgentActionEnvelope(null).code, "INVALID_ACTION");
  assert.equal(envelope({ companyId: "" }).code, "MISSING_ACTION_FIELD");
  assert.equal(envelope({ policyVersion: 0 }).code, "INVALID_POLICY_VERSION");
  assert.equal(envelope({ expectedResourceVersion: undefined }).code, "INVALID_EXPECTED_RESOURCE_VERSION");
  assert.equal(envelope({ expectedResourceVersion: "" }).code, "INVALID_EXPECTED_RESOURCE_VERSION");
  assert.equal(envelope({ arguments: [] }).code, "INVALID_ACTION_ARGUMENTS");
  assert.equal(envelope({ expiresAt: "tomorrow" }).code, "INVALID_ACTION_EXPIRY");
  assert.equal(envelope({ idempotencyKey: "short" }).code, "INVALID_IDEMPOTENCY_KEY");
  assert.equal(envelope({ arguments: { amount: 1.5 } }).code, "INVALID_ACTION_ARGUMENTS");
  assert.equal(envelope({ arguments: { amount: undefined } }).code, "INVALID_ACTION_ARGUMENTS");
  assert.equal(envelope({ arguments: { constructor: "polluted" } }).code, "INVALID_ACTION_ARGUMENTS");
});
test("exact approval requires digest, scope, expiry and distinct checker", () => {
  const e = envelope();
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval(e.actionDigest), now }).ok, true);
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval("wrong"), now }).code, "APPROVAL_ACTION_MISMATCH");
  assert.equal(validatePalmaAgentApproval({ action: { ...e.action, resourceId: "tampered" }, actionDigest: e.actionDigest, approval: approval(e.actionDigest), now }).code, "ACTION_DIGEST_MISMATCH");
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval(e.actionDigest, { resourceId: "po-other" }), now }).code, "APPROVAL_SCOPE_MISMATCH");
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval(e.actionDigest, { approvedBy: "maker-1" }), now }).code, "MAKER_CHECKER_CONFLICT");
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval(e.actionDigest, { expiresAt: now }), now }).code, "APPROVAL_EXPIRED_OR_INVALID");
  assert.equal(validatePalmaAgentApproval({ action: e.action, actionDigest: e.actionDigest, approval: approval(e.actionDigest, { status: "pending" }), now }).code, "APPROVAL_NOT_APPROVED");
});
test("observation guard rejects stale resource or policy versions", () => {
  assert.equal(validatePalmaAgentObservation({ expectedResourceVersion: 7, actualResourceVersion: 7, expectedPolicyVersion: 3, actualPolicyVersion: 3 }).ok, true);
  assert.equal(validatePalmaAgentObservation({ expectedResourceVersion: "7", actualResourceVersion: 7, expectedPolicyVersion: 3, actualPolicyVersion: 3 }).code, "INVALID_OBSERVATION_CONTEXT");
  assert.equal(validatePalmaAgentObservation({ expectedResourceVersion: 7, actualResourceVersion: 8, expectedPolicyVersion: 3, actualPolicyVersion: 3 }).code, "STALE_RESOURCE_OBSERVATION");
  assert.equal(validatePalmaAgentObservation({ expectedResourceVersion: 7, actualResourceVersion: 7, expectedPolicyVersion: 3, actualPolicyVersion: 4 }).code, "STALE_POLICY_OBSERVATION");
});
test("recovery reconciles uncertain outcomes before retry", () => {
  assert.equal(classifyPalmaAgentRecovery({ operationState: "succeeded" }).decision, "reconcile_before_retry");
  assert.equal(classifyPalmaAgentRecovery({ operationState: "succeeded", authoritativeState: "succeeded" }).decision, "return_existing_result");
  assert.equal(classifyPalmaAgentRecovery({ operationState: "pending" }).mayExecute, false);
  assert.equal(classifyPalmaAgentRecovery({ operationState: "unknown_requires_reconciliation" }).decision, "reconcile_before_retry");
  assert.equal(classifyPalmaAgentRecovery({ operationState: "failed_no_effect" }).mayExecute, false);
  assert.equal(classifyPalmaAgentRecovery({ operationState: "failed_no_effect", authoritativeState: "no_effect_confirmed" }).decision, "retry_same_idempotency_key");
  assert.equal(classifyPalmaAgentRecovery({ operationState: "not_started" }).mayExecute, true);
  assert.equal(classifyPalmaAgentRecovery({ operationState: "mystery" }).code, "UNKNOWN_OPERATION_STATE");
});
test("completion gate requires trusted passing evidence for every postcondition", () => {
  const requiredPostconditions = [{ id: "po-created" }, { id: "audit-recorded" }];
  const verificationResults = [
    { postconditionId: "po-created", passed: true, source: "database", evidenceRef: "purchase_orders/po-123", verifiedAt: now },
    { postconditionId: "audit-recorded", passed: true, source: "audit_log", evidenceRef: "audit_events/event-9", verifiedAt: now },
  ];
  assert.equal(verifyPalmaAgentCompletion({ requiredPostconditions, verificationResults }).ok, true);
  assert.equal(verifyPalmaAgentCompletion({ requiredPostconditions, verificationResults: verificationResults.slice(0, 1) }).code, "POSTCONDITION_NOT_VERIFIED");
  assert.equal(verifyPalmaAgentCompletion({ requiredPostconditions, verificationResults: verificationResults.map((x) => ({ ...x, evidenceRef: "" })) }).code, "POSTCONDITION_NOT_VERIFIED");
  assert.equal(verifyPalmaAgentCompletion({ requiredPostconditions, verificationResults: verificationResults.map((x) => ({ ...x, passed: false })) }).code, "POSTCONDITION_NOT_VERIFIED");
});
