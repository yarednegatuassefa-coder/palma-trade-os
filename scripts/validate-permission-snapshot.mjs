#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { createPalmaGrantSnapshot } from "../src/lib/platform/server/grant-snapshot.mjs";

const file = process.argv[2];
if (!file) throw new Error("Pass the JSON file emitted by palma_get_permission_snapshot.");
const raw = JSON.parse(readFileSync(file, "utf8"));
const result = createPalmaGrantSnapshot({
  companyId: raw.companyId,
  policyVersion: raw.policyVersion,
  loadedAt: raw.loadedAt,
  grants: raw.grants,
});
if (!result.ok) {
  process.stderr.write(`Snapshot contract rejected database payload: ${result.code} at grant index ${result.index ?? "n/a"}\n`);
  process.exitCode = 1;
} else {
  process.stdout.write(`Validated company-scoped database snapshot: policy v${result.snapshot.policyVersion}, ${result.snapshot.grantCount} grant(s).\n`);
}
