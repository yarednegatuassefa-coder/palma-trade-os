import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const modules = JSON.parse(readFileSync(new URL("../src/lib/platform/modules.json", import.meta.url), "utf8"));
const expected = ["core", "erp", "finance", "intelligence", "ai", "workflow", "documents", "commerce", "people", "connect", "governance", "analytics"];

test("PALMA OS registry contains every agreed division exactly once", () => {
  assert.deepEqual(modules.map((module) => module.id).sort(), [...expected].sort());
  assert.equal(new Set(modules.map((module) => module.id)).size, expected.length);
});

test("every module has a valid layer, status, purpose and evidence statement", () => {
  for (const module of modules) {
    assert.ok(["platform", "business", "intelligence"].includes(module.layer), module.id);
    assert.ok(["active", "foundation", "planned"].includes(module.status), module.id);
    assert.ok(module.purpose.length > 20, module.id);
    assert.ok(module.currentEvidence.length > 20, module.id);
    assert.ok(Array.isArray(module.capabilities) && module.capabilities.length > 0, module.id);
  }
});

test("only PALMA ERP is marked as an active product in this initial OS release", () => {
  assert.deepEqual(modules.filter((module) => module.status === "active").map((module) => module.id), ["erp"]);
});
