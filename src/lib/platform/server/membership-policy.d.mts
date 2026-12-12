export const PALMA_COMPANY_ROLES: readonly ["founder_a", "founder_b", "finance", "operations", "sales", "read_only"];
export type PalmaCompanyRole = "founder_a" | "founder_b" | "finance" | "operations" | "sales" | "read_only";
export interface PalmaCompanyMembership { company_id: string; role: PalmaCompanyRole; active: true }
export function parseActiveMemberships(rows: unknown): PalmaCompanyMembership[] | null;
export function findCompanyMembership(memberships: PalmaCompanyMembership[], companyId: string): PalmaCompanyMembership | null;
export function getAuthorizedCompanyIds(memberships: PalmaCompanyMembership[]): string[];
