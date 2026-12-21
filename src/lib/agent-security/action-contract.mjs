import { createHash } from "node:crypto";
const fail = (code) => Object.freeze({ ok: false, code });
const nonBlank = (value) => typeof value === "string" && value.trim().length > 0;
const ISO = /^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d{1,3})?Z$/;
const isInstant = (value) => typeof value === "string" && ISO.test(value) && Number.isFinite(Date.parse(value)) && new Date(Date.parse(value)).toISOString() === value;
const FORBIDDEN = new Set(["__proto__", "prototype", "constructor"]);
function canonicalize(value, depth = 0) {
  if (depth > 32) throw new TypeError("Maximum action argument nesting exceeded");
  if (value === null || typeof value === "string" || typeof value === "boolean") return JSON.stringify(value);
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value)) throw new TypeError("Numbers must be safe integers; encode money as integer minor-unit strings");
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) return "[" + value.map((item) => canonicalize(item, depth + 1)).join(",") + "]";
  if (typeof value !== "object" || Object.getPrototypeOf(value) !== Object.prototype) throw new TypeError("Only plain JSON values are allowed");
  const keys = Object.keys(value).sort();
  if (keys.some((key) => FORBIDDEN.has(key))) throw new TypeError("Forbidden object key");
  return "{" + keys.map((key) => JSON.stringify(key) + ":" + canonicalize(value[key], depth + 1)).join(",") + "}";
}
const sha256 = (value) => createHash("sha256").update(canonicalize(value), "utf8").digest("hex");
function deepFreeze(value) {
  if (value && typeof value === "object" && !Object.isFrozen(value)) {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

/** Creates an immutable action contract; it does not authorize or execute it. */
export function createPalmaAgentActionEnvelope(input) {
  if (!input || typeof input !== "object" || Array.isArray(input)) return fail("INVALID_ACTION");
  const required = ["companyId", "requestedBy", "permissionId", "actionType", "resourceId", "idempotencyKey"];
  if (required.some((key) => !nonBlank(input[key]))) return fail("MISSING_ACTION_FIELD");
  if (!Number.isSafeInteger(input.policyVersion) || input.policyVersion < 1) return fail("INVALID_POLICY_VERSION");
  if (input.expectedResourceVersion === undefined || input.expectedResourceVersion === null ||
      !["string", "number"].includes(typeof input.expectedResourceVersion) ||
      (typeof input.expectedResourceVersion === "string" && !nonBlank(input.expectedResourceVersion)) ||
      (typeof input.expectedResourceVersion === "number" && !Number.isSafeInteger(input.expectedResourceVersion))) return fail("INVALID_EXPECTED_RESOURCE_VERSION");
  if (input.arguments !== undefined && (!input.arguments || typeof input.arguments !== "object" || Array.isArray(input.arguments))) return fail("INVALID_ACTION_ARGUMENTS");
  if (!isInstant(input.expiresAt)) return fail("INVALID_ACTION_EXPIRY");
  if (input.idempotencyKey.length < 16 || input.idempotencyKey.length > 200) return fail("INVALID_IDEMPOTENCY_KEY");
  let args;
  try { args = JSON.parse(canonicalize(input.arguments ?? {})); } catch { return fail("INVALID_ACTION_ARGUMENTS"); }
  const action = Object.freeze({
    companyId: input.companyId, requestedBy: input.requestedBy, permissionId: input.permissionId,
    actionType: input.actionType, resourceId: input.resourceId, arguments: deepFreeze(args),
    expectedResourceVersion: input.expectedResourceVersion, policyVersion: input.policyVersion,
    idempotencyKey: input.idempotencyKey, expiresAt: input.expiresAt,
  });
  return Object.freeze({ ok: true, action, actionDigest: sha256(action) });
}

/** Approval must be loaded from trusted storage; caller separately enforces identity and role policy. */
export function validatePalmaAgentApproval({ action, actionDigest, approval, now }) {
  if (!action || typeof action !== "object" || !nonBlank(actionDigest)) return fail("INVALID_APPROVAL_CONTEXT");
  try { if (sha256(action) !== actionDigest) return fail("ACTION_DIGEST_MISMATCH"); } catch { return fail("ACTION_DIGEST_MISMATCH"); }
  if (!isInstant(now)) return fail("INVALID_APPROVAL_TIME");
  if (!approval || typeof approval !== "object" || Array.isArray(approval)) return fail("APPROVAL_REQUIRED");
  if (approval.status !== "approved") return fail("APPROVAL_NOT_APPROVED");
  if (approval.actionDigest !== actionDigest) return fail("APPROVAL_ACTION_MISMATCH");
  if (approval.companyId !== action.companyId || approval.permissionId !== action.permissionId ||
      approval.resourceId !== action.resourceId || approval.requestedBy !== action.requestedBy) return fail("APPROVAL_SCOPE_MISMATCH");
  if (!nonBlank(approval.approvedBy) || !nonBlank(approval.requestedBy)) return fail("INVALID_APPROVER_IDENTITY");
  if (approval.approvedBy === approval.requestedBy) return fail("MAKER_CHECKER_CONFLICT");
  if (!isInstant(approval.expiresAt) || Date.parse(approval.expiresAt) <= Date.parse(now) ||
      Date.parse(approval.expiresAt) > Date.parse(action.expiresAt)) return fail("APPROVAL_EXPIRED_OR_INVALID");
  if (!isInstant(approval.approvedAt) || Date.parse(approval.approvedAt) > Date.parse(now)) return fail("INVALID_APPROVAL_TIMESTAMP");
  if (!nonBlank(approval.approvalId)) return fail("APPROVAL_ID_REQUIRED");
  return Object.freeze({ ok: true, code: "EXACT_ACTION_APPROVED", approvalId: approval.approvalId });
}

/** Reject execution when resource or policy state changed after observation. */
export function validatePalmaAgentObservation({ expectedResourceVersion, actualResourceVersion, expectedPolicyVersion, actualPolicyVersion }) {
  if (expectedResourceVersion === undefined || actualResourceVersion === undefined ||
      (typeof expectedResourceVersion === "string" && !nonBlank(expectedResourceVersion)) ||
      (typeof actualResourceVersion === "string" && !nonBlank(actualResourceVersion)) ||
      (typeof expectedResourceVersion === "number" && !Number.isSafeInteger(expectedResourceVersion)) ||
      (typeof actualResourceVersion === "number" && !Number.isSafeInteger(actualResourceVersion)) ||
      typeof expectedResourceVersion !== typeof actualResourceVersion ||
      !Number.isSafeInteger(expectedPolicyVersion) || !Number.isSafeInteger(actualPolicyVersion)) return fail("INVALID_OBSERVATION_CONTEXT");
  if (expectedResourceVersion !== actualResourceVersion) return fail("STALE_RESOURCE_OBSERVATION");
  if (expectedPolicyVersion !== actualPolicyVersion) return fail("STALE_POLICY_OBSERVATION");
  return Object.freeze({ ok: true, code: "OBSERVATION_CURRENT" });
}

/** Classify recovery from a durable operation record and authoritative reconciliation result. */
export function classifyPalmaAgentRecovery({ operationState, authoritativeState = "not_checked" }) {
  const known = new Set(["not_started", "pending", "succeeded", "failed_no_effect", "unknown_requires_reconciliation"]);
  if (!known.has(operationState)) return fail("UNKNOWN_OPERATION_STATE");
  if (authoritativeState === "succeeded") return Object.freeze({ ok: true, decision: "return_existing_result", mayExecute: false });
  if (operationState === "succeeded") return Object.freeze({ ok: true, decision: "reconcile_before_retry", mayExecute: false });
  if (operationState === "pending" || operationState === "unknown_requires_reconciliation" ||
      authoritativeState === "pending" || authoritativeState === "unknown") return Object.freeze({ ok: true, decision: "reconcile_before_retry", mayExecute: false });
  if (authoritativeState === "failed_with_effect") return Object.freeze({ ok: true, decision: "manual_review", mayExecute: false });
  if (operationState === "failed_no_effect" && authoritativeState === "no_effect_confirmed") return Object.freeze({ ok: true, decision: "retry_same_idempotency_key", mayExecute: true });
  if (operationState === "not_started" && authoritativeState === "not_checked") return Object.freeze({ ok: true, decision: "first_execution_allowed", mayExecute: true });
  return Object.freeze({ ok: true, decision: "reconcile_before_retry", mayExecute: false });
}

/** Only trusted server-side verifier output may be supplied here, never model-authored claims. */
export function verifyPalmaAgentCompletion({ requiredPostconditions, verificationResults }) {
  if (!Array.isArray(requiredPostconditions) || requiredPostconditions.length === 0 || !Array.isArray(verificationResults)) return fail("INVALID_COMPLETION_EVIDENCE");
  const byId = new Map();
  for (const result of verificationResults) {
    if (!result || !nonBlank(result.postconditionId) || byId.has(result.postconditionId)) return fail("INVALID_COMPLETION_EVIDENCE");
    byId.set(result.postconditionId, result);
  }
  for (const condition of requiredPostconditions) {
    if (!nonBlank(condition?.id)) return fail("INVALID_COMPLETION_EVIDENCE");
    const result = byId.get(condition.id);
    if (!result || result.passed !== true || !nonBlank(result.source) || !nonBlank(result.evidenceRef) || !isInstant(result.verifiedAt)) return fail("POSTCONDITION_NOT_VERIFIED");
  }
  return Object.freeze({ ok: true, code: "ALL_POSTCONDITIONS_VERIFIED", verifiedCount: requiredPostconditions.length });
}
