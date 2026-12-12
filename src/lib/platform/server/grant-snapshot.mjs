import catalog from "./permission-catalog.json" with { type: "json" };

const PERMISSIONS = new Set(catalog.map((permission) => permission.id));
const ROLES = new Set(["founder_a", "founder_b", "finance", "operations", "sales", "read_only"]);
const ISO_INSTANT = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z$/;
const REQUIRED_GRANT_KEYS = ["grantId", "companyId", "subjectType", "subjectId", "permissionId", "effect", "active", "grantVersion", "createdBy", "createdAt"];
const OPTIONAL_GRANT_KEYS = ["validFrom", "validUntil", "revokedAt"];
const GRANT_KEYS = new Set([...REQUIRED_GRANT_KEYS, ...OPTIONAL_GRANT_KEYS]);

const failure = (code, index = null) => Object.freeze({ ok: false, code, index });
const isInstant = (value) => typeof value === "string" && ISO_INSTANT.test(value) && Number.isFinite(Date.parse(value)) && new Date(Date.parse(value)).toISOString() === value;

/**
 * Validate and freeze a complete server-loaded grant snapshot.
 * This validates structure and scope; it does not authenticate the source.
 * Only a trusted server-side repository may call this with database results.
 */
export function createPalmaGrantSnapshot({ companyId, policyVersion, loadedAt, grants }) {
  if (typeof companyId !== "string" || !companyId.trim()) return failure("INVALID_SNAPSHOT_COMPANY");
  if (!Number.isSafeInteger(policyVersion) || policyVersion < 1) return failure("INVALID_POLICY_VERSION");
  if (!isInstant(loadedAt)) return failure("INVALID_SNAPSHOT_TIMESTAMP");
  if (!Array.isArray(grants)) return failure("INVALID_GRANT_COLLECTION");

  const grantIds = new Set();
  const naturalKeys = new Set();
  const normalized = [];

  for (let index = 0; index < grants.length; index += 1) {
    const grant = grants[index];
    if (!grant || typeof grant !== "object" || Array.isArray(grant)) return failure("MALFORMED_GRANT", index);

    const keys = Object.keys(grant);
    if (keys.some((key) => !GRANT_KEYS.has(key)) || REQUIRED_GRANT_KEYS.some((key) => !Object.hasOwn(grant, key))) {
      return failure("INVALID_GRANT_FIELDS", index);
    }

    if (typeof grant.grantId !== "string" || !grant.grantId.trim() ||
        typeof grant.companyId !== "string" || grant.companyId !== companyId ||
        !["user", "role"].includes(grant.subjectType) ||
        typeof grant.subjectId !== "string" || !grant.subjectId.trim() ||
        (grant.subjectType === "role" && !ROLES.has(grant.subjectId)) ||
        !PERMISSIONS.has(grant.permissionId) ||
        !["allow", "deny"].includes(grant.effect) ||
        typeof grant.active !== "boolean" ||
        !Number.isSafeInteger(grant.grantVersion) || grant.grantVersion < 1 ||
        typeof grant.createdBy !== "string" || !grant.createdBy.trim() ||
        !isInstant(grant.createdAt)) {
      return failure("INVALID_GRANT_VALUE", index);
    }

    for (const field of ["validFrom", "validUntil", "revokedAt"]) {
      if (grant[field] !== undefined && !isInstant(grant[field])) return failure("INVALID_GRANT_TIMESTAMP", index);
    }

    if (grant.validFrom && grant.validUntil && Date.parse(grant.validFrom) >= Date.parse(grant.validUntil)) {
      return failure("INVALID_GRANT_VALIDITY_WINDOW", index);
    }
    if (grant.active && grant.revokedAt) return failure("ACTIVE_GRANT_HAS_REVOCATION", index);
    if (!grant.active && !grant.revokedAt) return failure("INACTIVE_GRANT_MISSING_REVOCATION", index);
    if (Date.parse(grant.createdAt) > Date.parse(loadedAt)) return failure("GRANT_CREATED_AFTER_SNAPSHOT", index);
    if (grant.revokedAt && Date.parse(grant.revokedAt) < Date.parse(grant.createdAt)) return failure("REVOCATION_PRECEDES_CREATION", index);
    if (grant.revokedAt && Date.parse(grant.revokedAt) > Date.parse(loadedAt)) return failure("REVOCATION_AFTER_SNAPSHOT", index);

    if (grantIds.has(grant.grantId)) return failure("DUPLICATE_GRANT_ID", index);
    grantIds.add(grant.grantId);

    const naturalKey = [grant.companyId, grant.subjectType, grant.subjectId, grant.permissionId].join("\u0000");
    if (naturalKeys.has(naturalKey)) return failure("DUPLICATE_GRANT_SUBJECT_PERMISSION", index);
    naturalKeys.add(naturalKey);

    normalized.push(Object.freeze({ ...grant }));
  }

  normalized.sort((a, b) => a.grantId.localeCompare(b.grantId));
  return Object.freeze({
    ok: true,
    snapshot: Object.freeze({
      companyId,
      policyVersion,
      loadedAt,
      grants: Object.freeze(normalized),
      grantCount: normalized.length,
    }),
  });
}
