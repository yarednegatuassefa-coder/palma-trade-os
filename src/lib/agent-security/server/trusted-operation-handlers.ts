import "server-only";

import { createClient as createSupabaseClient } from "@supabase/supabase-js";
import approvalAuthorityMap from "../approval-authority-map.json";
import { createPalmaAgentActionEnvelope, validatePalmaAgentObservation } from "../action-contract.mjs";
import { evaluatePalmaPermission, listPalmaPermissions } from "../../platform/server/permission-policy.mjs";
import { loadPalmaGrantSnapshot } from "../../platform/server/grant-repository";
import { findCompanyMembership } from "../../platform/server/membership-policy.mjs";
import { resolvePalmaPrincipal } from "../../platform/server/principal";

const AGENT_PRINCIPAL = "palma-core-agent";
const OPERATION_TTL_MS = 15 * 60 * 1000;
const APPROVAL_TTL_MS = 15 * 60 * 1000;
const SENSITIVE_KEY = /(password|secret|token|authorization|api[_-]?key|private[_-]?key|credential)/i;

export interface PalmaAgentResourceObservation {
  companyId: string;
  resourceVersion: string | number;
}

export type PalmaAgentResourceResolver = (input: {
  companyId: string;
  resourceType: string;
  resourceId: string;
  action: "intake" | "approval";
  actorUserId: string;
}) => Promise<
  | { status: "resolved"; observation: PalmaAgentResourceObservation }
  | { status: "not-found" }
  | { status: "unavailable" }
>;

export type PalmaAgentHandlerResult =
  | { status: "created" | "awaiting-approval" | "approved" | "rejected"; operationId: string; actionDigest?: string }
  | { status: "denied"; code: string }
  | { status: "invalid"; code: string }
  | { status: "unavailable"; code: string };

function serviceRoleClient() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return null;
  return createSupabaseClient(url, key, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}

function containsSensitiveKey(value: unknown, depth = 0): boolean {
  if (depth > 32) return true;
  if (!value || typeof value !== "object") return false;
  if (Array.isArray(value)) return value.some((item) => containsSensitiveKey(item, depth + 1));
  return Object.entries(value as Record<string, unknown>).some(
    ([key, child]) => SENSITIVE_KEY.test(key) || containsSensitiveKey(child, depth + 1),
  );
}

function validResourceVersion(value: unknown): value is string | number {
  return (typeof value === "string" && value.trim().length > 0 && value.length <= 200)
    || (typeof value === "number" && Number.isSafeInteger(value));
}

/**
 * Create a durable operation request. The actor, role, policy version, risk tier,
 * resource type, resource version and approval requirement are all derived from
 * trusted server/database state. The resource resolver must be a server-only
 * domain adapter; never pass a resolver built from model or browser assertions.
 *
 * This persists an operation request only. It does not claim, execute or mutate
 * the business resource.
 */
export async function createPalmaAgentOperationRequest(
  input: {
    companyId: string;
    permissionId: string;
    resourceId: string;
    arguments: Record<string, unknown>;
    idempotencyKey: string;
  },
  resolveResource: PalmaAgentResourceResolver,
): Promise<PalmaAgentHandlerResult> {
  if (!input || typeof input.companyId !== "string" || !input.companyId.trim()
      || typeof input.permissionId !== "string" || !input.permissionId.trim()
      || typeof input.resourceId !== "string" || !input.resourceId.trim()
      || typeof input.idempotencyKey !== "string"
      || input.idempotencyKey.length < 16 || input.idempotencyKey.length > 200
      || !input.arguments || typeof input.arguments !== "object" || Array.isArray(input.arguments)) {
    return { status: "invalid", code: "INVALID_OPERATION_REQUEST" };
  }
  if (containsSensitiveKey(input.arguments)) return { status: "invalid", code: "SENSITIVE_ACTION_ARGUMENT" };
  if (Buffer.byteLength(JSON.stringify(input.arguments), "utf8") > 60_000) {
    return { status: "invalid", code: "ACTION_ARGUMENTS_TOO_LARGE" };
  }

  const repository = await loadPalmaGrantSnapshot(input.companyId);
  if (repository.status !== "authorized") return { status: "denied", code: repository.status };
  const actorId = repository.principal.user.id;
  const permission = listPalmaPermissions().find((item) => item.id === input.permissionId);
  if (!permission) return { status: "denied", code: "UNKNOWN_PERMISSION" };
  if (permission.approval === "maker_checker_independent_executor") {
    return { status: "denied", code: "INDEPENDENT_EXECUTOR_FLOW_NOT_IMPLEMENTED" };
  }
  if (permission.approval === "maker_checker" && permission.approvalActor !== "approver") {
    return { status: "denied", code: "UNSUPPORTED_APPROVAL_ACTOR" };
  }

  let resource: Awaited<ReturnType<PalmaAgentResourceResolver>>;
  try {
    resource = await resolveResource({
      companyId: input.companyId,
      resourceType: permission.resource,
      resourceId: input.resourceId,
      action: "intake",
      actorUserId: actorId,
    });
  } catch {
    return { status: "unavailable", code: "RESOURCE_AUTHORITY_UNAVAILABLE" };
  }
  if (resource.status !== "resolved") return { status: "denied", code: resource.status === "not-found" ? "RESOURCE_NOT_FOUND" : "RESOURCE_AUTHORITY_UNAVAILABLE" };
  if (resource.observation.companyId !== input.companyId || !validResourceVersion(resource.observation.resourceVersion)) {
    return { status: "denied", code: "RESOURCE_SCOPE_OR_VERSION_INVALID" };
  }

  const now = new Date();
  const decision = evaluatePalmaPermission({
    principal: { userId: actorId, memberships: repository.principal.memberships as Array<{ company_id: string; role: string; active: boolean }> },
    companyId: input.companyId,
    resourceCompanyId: resource.observation.companyId,
    resourceId: input.resourceId,
    permissionId: input.permissionId,
    grantSnapshot: repository.grantSnapshot,
    approvalStage: "request",
    evaluatedAt: now.toISOString(),
  });
  if (!decision.allowed) return { status: "denied", code: decision.code };

  const expiresAt = new Date(now.getTime() + OPERATION_TTL_MS).toISOString();
  const envelope = createPalmaAgentActionEnvelope({
    companyId: input.companyId,
    requestedBy: actorId,
    permissionId: permission.id,
    actionType: permission.id,
    resourceId: input.resourceId,
    arguments: input.arguments,
    expectedResourceVersion: String(resource.observation.resourceVersion),
    policyVersion: repository.grantSnapshot.policyVersion,
    idempotencyKey: input.idempotencyKey,
    expiresAt,
  });
  if (!envelope.ok) return { status: "invalid", code: envelope.code };
  if (Buffer.byteLength(JSON.stringify(envelope.action), "utf8") > 65_536) {
    return { status: "invalid", code: "ACTION_ENVELOPE_TOO_LARGE" };
  }

  const client = serviceRoleClient();
  if (!client) return { status: "unavailable", code: "TRUSTED_DATABASE_CONFIGURATION_MISSING" };
  const { data, error } = await client.rpc("palma_agent_create_operation", {
    p_company_id: input.companyId,
    p_requested_by: actorId,
    p_agent_principal: AGENT_PRINCIPAL,
    p_permission_id: permission.id,
    p_action_type: permission.id,
    p_resource_type: permission.resource,
    p_resource_id: input.resourceId,
    p_action_digest: envelope.actionDigest,
    p_action_payload: envelope.action,
    p_expected_resource_version: String(resource.observation.resourceVersion),
    p_expected_policy_version: repository.grantSnapshot.policyVersion,
    p_idempotency_key: input.idempotencyKey,
    p_risk_tier: permission.risk,
    p_approval_required: permission.approval !== "none",
    p_expires_at: expiresAt,
  });
  if (error || !data || typeof data !== "object") return { status: "denied", code: "OPERATION_PERSISTENCE_REJECTED" };
  const operation = (Array.isArray(data) ? data[0] : data) as { operation_id?: unknown; status?: unknown };
  if (typeof operation.operation_id !== "string" || typeof operation.status !== "string") {
    return { status: "unavailable", code: "INVALID_OPERATION_PERSISTENCE_RESPONSE" };
  }
  return {
    status: operation.status === "awaiting_approval" ? "awaiting-approval" : "created",
    operationId: operation.operation_id,
    actionDigest: envelope.actionDigest,
  };
}

/**
 * Submit an independent checker decision for an existing operation.
 * Approval authority is mapped explicitly in approval-authority-map.json.
 * Independent-executor permissions are intentionally unsupported until their
 * separate executor identity is persisted and verified end to end.
 */
export async function submitPalmaAgentApproval(
  input: { operationId: string; decision: "approved" | "rejected"; reason: string },
  resolveResource: PalmaAgentResourceResolver,
): Promise<PalmaAgentHandlerResult> {
  if (!input || typeof input.operationId !== "string" || !input.operationId.trim()
      || !["approved", "rejected"].includes(input.decision)
      || typeof input.reason !== "string" || input.reason.trim().length < 1 || input.reason.length > 2000) {
    return { status: "invalid", code: "INVALID_APPROVAL_REQUEST" };
  }

  const principalResolution = await resolvePalmaPrincipal();
  if (principalResolution.status !== "authorized") return { status: "denied", code: principalResolution.status };
  const actorId = principalResolution.principal.user.id;
  const client = serviceRoleClient();
  if (!client) return { status: "unavailable", code: "TRUSTED_DATABASE_CONFIGURATION_MISSING" };

  const { data: operation, error: operationError } = await client
    .from("palma_agent_operations")
    .select("operation_id, company_id, requested_by, permission_id, resource_type, resource_id, action_digest, expected_resource_version, expected_policy_version, approval_required, status, expires_at")
    .eq("operation_id", input.operationId)
    .maybeSingle();
  if (operationError || !operation) return { status: "denied", code: "OPERATION_NOT_FOUND" };

  const membership = findCompanyMembership(principalResolution.principal.memberships, operation.company_id);
  if (!membership) return { status: "denied", code: "COMPANY_NOT_AUTHORIZED" };
  if (operation.requested_by === actorId) return { status: "denied", code: "MAKER_CHECKER_CONFLICT" };
  if (operation.status !== "awaiting_approval" || operation.approval_required !== true) {
    return { status: "denied", code: "OPERATION_NOT_AWAITING_APPROVAL" };
  }
  if (Date.parse(operation.expires_at) <= Date.now()) return { status: "denied", code: "OPERATION_EXPIRED" };

  const actionPermission = listPalmaPermissions().find((item) => item.id === operation.permission_id);
  if (!actionPermission || actionPermission.approval !== "maker_checker" || actionPermission.approvalActor !== "approver") {
    return { status: "denied", code: "UNSUPPORTED_APPROVAL_MODE" };
  }
  if (operation.resource_type !== actionPermission.resource) {
    return { status: "denied", code: "OPERATION_RESOURCE_TYPE_MISMATCH" };
  }
  const approvalPermissionId = (approvalAuthorityMap as Record<string, string>)[operation.permission_id];
  if (!approvalPermissionId) return { status: "denied", code: "APPROVAL_AUTHORITY_NOT_MAPPED" };

  const repository = await loadPalmaGrantSnapshot(operation.company_id);
  if (repository.status !== "authorized" || repository.principal.user.id !== actorId) {
    return { status: "denied", code: repository.status === "authorized" ? "AUTHENTICATED_ACTOR_CHANGED" : repository.status };
  }
  if (Number(operation.expected_policy_version) !== repository.grantSnapshot.policyVersion) {
    return { status: "denied", code: "STALE_OPERATION_POLICY" };
  }

  const { data: requesterMembership, error: requesterError } = await client
    .from("company_memberships")
    .select("user_id")
    .eq("company_id", operation.company_id)
    .eq("user_id", operation.requested_by)
    .eq("active", true)
    .maybeSingle();
  if (requesterError || !requesterMembership) return { status: "denied", code: "REQUESTER_NO_LONGER_ACTIVE" };

  let resource: Awaited<ReturnType<PalmaAgentResourceResolver>>;
  try {
    resource = await resolveResource({
      companyId: operation.company_id,
      resourceType: actionPermission.resource,
      resourceId: operation.resource_id,
      action: "approval",
      actorUserId: actorId,
    });
  } catch {
    return { status: "unavailable", code: "RESOURCE_AUTHORITY_UNAVAILABLE" };
  }
  if (resource.status !== "resolved" || resource.observation.companyId !== operation.company_id
      || !validResourceVersion(resource.observation.resourceVersion)) {
    return { status: "denied", code: "RESOURCE_NOT_CURRENT_OR_AUTHORIZED" };
  }

  const observation = validatePalmaAgentObservation({
    expectedResourceVersion: operation.expected_resource_version,
    actualResourceVersion: String(resource.observation.resourceVersion),
    expectedPolicyVersion: Number(operation.expected_policy_version),
    actualPolicyVersion: repository.grantSnapshot.policyVersion,
  });
  if (!observation.ok) return { status: "denied", code: observation.code };

  const permissionDecision = evaluatePalmaPermission({
    principal: { userId: actorId, memberships: repository.principal.memberships as Array<{ company_id: string; role: string; active: boolean }> },
    companyId: operation.company_id,
    resourceCompanyId: resource.observation.companyId,
    resourceId: operation.resource_id,
    permissionId: approvalPermissionId,
    grantSnapshot: repository.grantSnapshot,
    approvalStage: "request",
    evaluatedAt: new Date().toISOString(),
  });
  if (!permissionDecision.allowed) return { status: "denied", code: permissionDecision.code };

  const expiresAt = new Date(Math.min(Date.now() + APPROVAL_TTL_MS, Date.parse(operation.expires_at))).toISOString();
  const { data, error } = await client.rpc("palma_agent_submit_approval", {
    p_operation_id: operation.operation_id,
    p_action_digest: operation.action_digest,
    p_approved_by: actorId,
    p_approval_permission_id: approvalPermissionId,
    p_decision: input.decision,
    p_reason: input.reason.trim(),
    p_expires_at: expiresAt,
  });
  if (error || !data || typeof data !== "object") return { status: "denied", code: "APPROVAL_PERSISTENCE_REJECTED" };
  const result = (Array.isArray(data) ? data[0] : data) as { operation_id?: unknown; status?: unknown };
  if (typeof result.operation_id !== "string" || typeof result.status !== "string") {
    return { status: "unavailable", code: "INVALID_APPROVAL_PERSISTENCE_RESPONSE" };
  }
  return {
    status: result.status === "ready" ? "approved" : "rejected",
    operationId: result.operation_id,
  };
}
