export type PalmaPermissionRisk = "low" | "medium" | "high" | "critical";
export interface PalmaPermissionGrant {
  companyId: string;
  subjectType: "user" | "role";
  subjectId: string;
  permissionId: string;
  effect: "allow" | "deny";
  active: boolean;
  validFrom?: string;
  validUntil?: string;
}
export interface PalmaPermissionPrincipal {
  userId: string;
  memberships: Array<{ company_id: string; role: string; active: boolean }>;
}
export interface PalmaApprovalEvidence {
  status: string;
  companyId: string;
  permissionId: string;
  resourceId: string;
  requestedBy: string;
  approvedBy: string;
  executorId?: string;
}
export interface PalmaPermissionDecision {
  allowed: boolean;
  code: string;
  permissionId: string | null;
  companyId?: string;
  role?: string;
}
export function evaluatePalmaPermission(input: {
  principal: PalmaPermissionPrincipal;
  companyId: string;
  resourceCompanyId: string;
  resourceId?: string;
  permissionId: string;
  grants: PalmaPermissionGrant[];
  approval?: PalmaApprovalEvidence | null;
  evaluatedAt: string;
}): PalmaPermissionDecision;
export function listPalmaPermissions(): Array<{
  id: string;
  description: string;
  resource: string;
  databaseOperations: string[];
  risk: PalmaPermissionRisk;
  approval: "none" | "maker_checker" | "maker_checker_independent_executor";
  approvalActor: "approver" | "executor" | null;
  implementationStatus: "catalog_only_no_role_grants";
}>;
