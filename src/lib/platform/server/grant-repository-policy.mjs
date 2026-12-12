import { createPalmaGrantSnapshot } from "./grant-snapshot.mjs";

export function validatePalmaGrantSnapshotPayload(companyId, payload) {
  if (typeof companyId !== "string" || !companyId.trim()) {
    return Object.freeze({ ok: false, code: "INVALID_REQUEST_COMPANY", index: null });
  }
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
    return Object.freeze({ ok: false, code: "POLICY_UNAVAILABLE", index: null });
  }
  if (payload.companyId !== companyId) {
    return Object.freeze({ ok: false, code: "POLICY_SCOPE_MISMATCH", index: null });
  }
  return createPalmaGrantSnapshot(payload);
}
