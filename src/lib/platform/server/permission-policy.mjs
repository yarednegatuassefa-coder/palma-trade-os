import catalog from "./permission-catalog.json" with { type: "json" };
import { createPalmaGrantSnapshot } from "./grant-snapshot.mjs";

export const PALMA_INITIAL_POLICY_VERSION = 1;
export const PALMA_GRANT_SNAPSHOT_MAX_AGE_MS = 30_000;

const CATALOG = new Map(catalog.map((permission) => [permission.id, permission]));

const deny = (code, permissionId = null) => Object.freeze({ allowed: false, code, permissionId });

/**
 * Evaluate an action against a trusted, server-loaded grant snapshot.
 * This is an application policy check; PostgreSQL RLS and domain invariants
 * remain independent enforcement layers.
 *
 * Never accept grants or approval evidence directly from an untrusted client.
 */
export function evaluatePalmaPermission({ principal, companyId, resourceCompanyId, resourceId, permissionId, grantSnapshot, approval = null, approvalStage = "execute", evaluatedAt }) {
  if (approvalStage !== "request" && approvalStage !== "execute") return deny("INVALID_APPROVAL_STAGE", permissionId ?? null);
  if (!principal || typeof principal.userId !== "string" || !principal.userId) return deny("INVALID_PRINCIPAL", permissionId ?? null);
  if (typeof companyId !== "string" || !companyId) return deny("INVALID_COMPANY", permissionId ?? null);
  if (typeof resourceCompanyId !== "string" || !resourceCompanyId) return deny("INVALID_RESOURCE_COMPANY", permissionId ?? null);
  if (resourceCompanyId !== companyId) return deny("CROSS_COMPANY_RESOURCE", permissionId ?? null);
  if (!Array.isArray(principal.memberships)) return deny("INVALID_MEMBERSHIP_CONTEXT", permissionId ?? null);

  const matchingMemberships = principal.memberships.filter((item) => item && item.active === true && item.company_id === companyId);
  if (matchingMemberships.length === 0) return deny("NO_ACTIVE_COMPANY_MEMBERSHIP", permissionId ?? null);
  if (matchingMemberships.length !== 1) return deny("AMBIGUOUS_MEMBERSHIP_CONTEXT", permissionId ?? null);
  const membership = matchingMemberships[0];
  if (typeof membership.role !== "string" || !["founder_a", "founder_b", "finance", "operations", "sales", "read_only"].includes(membership.role)) return deny("NO_ACTIVE_COMPANY_MEMBERSHIP", permissionId ?? null);

  const permission = CATALOG.get(permissionId);
  if (!permission) return deny("UNKNOWN_PERMISSION", permissionId ?? null);
  if (!grantSnapshot || typeof grantSnapshot !== "object") return deny("POLICY_UNAVAILABLE", permissionId);
  if (grantSnapshot.companyId !== companyId) return deny("POLICY_SCOPE_MISMATCH", permissionId);
  const validated = createPalmaGrantSnapshot({
    companyId: grantSnapshot.companyId,
    policyVersion: grantSnapshot.policyVersion,
    loadedAt: grantSnapshot.loadedAt,
    grants: grantSnapshot.grants,
  });
  if (!validated.ok || grantSnapshot.grantCount !== validated.snapshot.grantCount) return deny("POLICY_MALFORMED", permissionId);
  const grants = validated.snapshot.grants;

  const now = Date.parse(evaluatedAt);
  const snapshotLoadedAt = Date.parse(validated.snapshot.loadedAt);
  if (!Number.isFinite(now)) return deny("INVALID_POLICY_EVALUATION_TIME", permissionId);
  if (snapshotLoadedAt > now) return deny("POLICY_SNAPSHOT_FROM_FUTURE", permissionId);
  if (now - snapshotLoadedAt > PALMA_GRANT_SNAPSHOT_MAX_AGE_MS) return deny("POLICY_SNAPSHOT_STALE", permissionId);

  const applicable = grants.filter((grant) => {
    if (!grant || grant.companyId !== companyId || grant.permissionId !== permissionId || grant.active !== true) return false;
    const subjectMatches = grant.subjectType === "user"
      ? grant.subjectId === principal.userId
      : grant.subjectType === "role" && grant.subjectId === membership.role;
    if (!subjectMatches) return false;
    if (grant.validFrom && (!Number.isFinite(Date.parse(grant.validFrom)) || now < Date.parse(grant.validFrom))) return false;
    if (grant.validUntil && (!Number.isFinite(Date.parse(grant.validUntil)) || now >= Date.parse(grant.validUntil))) return false;
    return grant.effect === "allow" || grant.effect === "deny";
  });

  if (applicable.some((grant) => grant.effect === "deny")) return deny("EXPLICIT_DENY", permissionId);
  if (!applicable.some((grant) => grant.effect === "allow")) return deny("NO_EXPLICIT_GRANT", permissionId);

  if (approvalStage === "execute" && (permission.approval === "maker_checker" || permission.approval === "maker_checker_independent_executor")) {
    if (typeof resourceId !== "string" || !resourceId) return deny("APPROVAL_RESOURCE_REQUIRED", permissionId);
    if (!approval || approval.status !== "approved" ||
        approval.companyId !== companyId || approval.permissionId !== permissionId || approval.resourceId !== resourceId ||
        typeof approval.requestedBy !== "string" || !approval.requestedBy ||
        typeof approval.approvedBy !== "string" || !approval.approvedBy) {
      return deny("INDEPENDENT_APPROVAL_REQUIRED", permissionId);
    }
    if (approval.requestedBy === approval.approvedBy) return deny("MAKER_CHECKER_CONFLICT", permissionId);
    if (permission.approvalActor === "approver" && approval.approvedBy !== principal.userId) return deny("APPROVER_IDENTITY_MISMATCH", permissionId);
    if (permission.approval === "maker_checker_independent_executor") {
      if (approval.executorId !== principal.userId) return deny("EXECUTOR_IDENTITY_MISMATCH", permissionId);
      if (approval.executorId === approval.requestedBy || approval.executorId === approval.approvedBy) {
        return deny("INDEPENDENT_EXECUTOR_REQUIRED", permissionId);
      }
    }
  }

  return Object.freeze({ allowed: true, code: "EXPLICIT_GRANT", permissionId, companyId, role: membership.role });
}

export function listPalmaPermissions() {
  return catalog.map((permission) => ({ ...permission }));
}
