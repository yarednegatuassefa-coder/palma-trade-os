export interface PalmaGrantRecord {
  grantId: string;
  companyId: string;
  subjectType: "user" | "role";
  subjectId: string;
  permissionId: string;
  effect: "allow" | "deny";
  active: boolean;
  grantVersion: number;
  createdBy: string;
  createdAt: string;
  validFrom?: string;
  validUntil?: string;
  revokedAt?: string;
}
export interface PalmaGrantSnapshot {
  companyId: string;
  policyVersion: number;
  loadedAt: string;
  grants: ReadonlyArray<Readonly<PalmaGrantRecord>>;
  grantCount: number;
}
export type PalmaGrantSnapshotResult =
  | { ok: true; snapshot: PalmaGrantSnapshot }
  | { ok: false; code: string; index: number | null };
export function createPalmaGrantSnapshot(input: {
  companyId: string;
  policyVersion: number;
  loadedAt: string;
  grants: PalmaGrantRecord[];
}): PalmaGrantSnapshotResult;
