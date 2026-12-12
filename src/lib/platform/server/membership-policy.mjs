export const PALMA_COMPANY_ROLES = Object.freeze(["founder_a", "founder_b", "finance", "operations", "sales", "read_only"]);
const ALLOWED_ROLES = new Set(PALMA_COMPANY_ROLES);

/**
 * Validate the exact membership projection returned by Supabase.
 * Returns null on malformed data so callers fail closed rather than infer access.
 * @param {unknown} rows
 * @returns {Array<{company_id:string, role:string, active:true}> | null}
 */
export function parseActiveMemberships(rows) {
  if (!Array.isArray(rows)) return null;
  const parsed = [];
  for (const row of rows) {
    if (!row || typeof row !== "object") return null;
    const value = /** @type {{company_id?:unknown, role?:unknown, active?:unknown}} */ (row);
    if (typeof value.company_id !== "string" || value.company_id.length === 0) return null;
    if (typeof value.role !== "string" || !ALLOWED_ROLES.has(value.role)) return null;
    if (typeof value.active !== "boolean") return null;
    if (value.active) parsed.push({ company_id: value.company_id, role: value.role, active: true });
  }
  const seen = new Set();
  for (const membership of parsed) {
    if (seen.has(membership.company_id)) return null;
    seen.add(membership.company_id);
  }
  return parsed;
}

/**
 * Return an active membership only for an exact company ID.
 * @param {Array<{company_id:string, role:string, active:true}>} memberships
 * @param {string} companyId
 */
export function findCompanyMembership(memberships, companyId) {
  if (typeof companyId !== "string" || companyId.length === 0) return null;
  return memberships.find((membership) => membership.active && membership.company_id === companyId) ?? null;
}

/**
 * Return the company IDs represented by validated active memberships.
 * @param {Array<{company_id:string, role:string, active:true}>} memberships
 */
export function getAuthorizedCompanyIds(memberships) {
  return memberships.map((membership) => membership.company_id);
}
