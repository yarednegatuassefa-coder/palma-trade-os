import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const modules = JSON.parse(readFileSync(new URL("../src/lib/platform/modules.json", import.meta.url), "utf8"));
const expected = ["core", "erp", "finance", "intelligence", "ai", "workflow", "documents", "commerce", "people", "connect", "governance", "analytics"];

test("PALMA OS registry contains every agreed division exactly once", () => {
  assert.deepEqual(modules.map((entry) => entry.id).sort(), [...expected].sort());
  assert.equal(new Set(modules.map((entry) => entry.id)).size, expected.length);
});

test("every module has a valid layer, status, purpose and evidence statement", () => {
  for (const entry of modules) {
    assert.ok(["platform", "business", "intelligence"].includes(entry.layer), entry.id);
    assert.ok(["active", "foundation", "planned"].includes(entry.status), entry.id);
    assert.ok(entry.purpose.length > 20, entry.id);
    assert.ok(entry.currentEvidence.length > 20, entry.id);
    assert.ok(Array.isArray(entry.capabilities) && entry.capabilities.length > 0, entry.id);
  }
});

test("only PALMA ERP is marked as an active product in this initial OS release", () => {
  assert.deepEqual(modules.filter((entry) => entry.status === "active").map((entry) => entry.id), ["erp"]);
});
