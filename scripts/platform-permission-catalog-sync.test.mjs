import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const catalogue = JSON.parse(readFileSync(new URL("../src/lib/platform/server/permission-catalog.json", import.meta.url), "utf8"));
const proposal = readFileSync(new URL("../supabase/proposals/palma_core_permission_registry_v1.sql", import.meta.url), "utf8");
const seeded = [...proposal.matchAll(/^\('([^']+)','([^']+)','([^']+)'\)(?:,|;)?$/gm)]
  .map((match) => ({ id: match[1], risk: match[2], approval: match[3] }))
  .sort((a, b) => a.id.localeCompare(b.id));
const expected = catalogue
  .map((permission) => ({ id: permission.id, risk: permission.risk, approval: permission.approval }))
  .sort((a, b) => a.id.localeCompare(b.id));

test("SQL permission registry seed matches the canonical PALMA permission catalogue", () => {
  assert.equal(seeded.length, expected.length, "permission count must match");
  assert.deepEqual(seeded, expected);
});
