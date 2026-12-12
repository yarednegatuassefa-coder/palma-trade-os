import type { PalmaGrantSnapshot, PalmaGrantSnapshotResult } from "./grant-snapshot.mjs";

export function validatePalmaGrantSnapshotPayload(
  companyId: string,
  payload: unknown
): PalmaGrantSnapshotResult;
