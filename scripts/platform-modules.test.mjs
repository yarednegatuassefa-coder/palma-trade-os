import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const modules = JSON.parse(readFileSync(new URL("../src/lib/platform/modules.json", import.meta.url), "utf8"));
const expected = ["core", "erp", "finance", "intelligence", "ai", "workflow", "documents", "commerce", "crm", "people", "connect", "governance", "analytics"];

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

const catalogue = JSON.parse(readFileSync(new URL("../src/lib/platform/capabilities.json", import.meta.url), "utf8"));

test("PALMA capability catalogue has valid owners and non-empty feature definitions", () => {
  const ids = new Set(modules.map((entry) => entry.id));
  for (const collection of ["sharedServices", "businessCapabilities", "experiences", "futureCrossCutting"]) {
    assert.ok(Array.isArray(catalogue[collection]), collection);
    for (const capability of catalogue[collection]) {
      assert.ok(ids.has(capability.owner), capability.id);
      assert.ok(capability.name.length > 3, capability.id);
      if (capability.features) assert.ok(capability.features.length > 0, capability.id);
    }
  }
  const businessCapabilityIds = new Set(catalogue.businessCapabilities.map((capability) => capability.id));
  for (const pack of catalogue.industryPacks) {
    assert.ok(pack.composes.length > 0, pack.id);
    for (const capabilityId of pack.composes) assert.ok(businessCapabilityIds.has(capabilityId), `${pack.id} composes unknown business capability ${capabilityId}`);
  }
});

test("PALMA OS capability catalogue does not create extra canonical divisions", () => {
  assert.equal(modules.length, 13);
  assert.equal(catalogue.industryPacks.length, 6);
  assert.equal(catalogue.experiences.length, 6);
});


test("PALMA optimization is a shared service, not a fourteenth division", () => {
  assert.equal(modules.length, 13);
  assert.ok(!modules.some((entry) => entry.id === "optimization"));
  const runtime = catalogue.sharedServices.find((entry) => entry.id === "optimization-runtime");
  assert.ok(runtime, "shared optimization runtime must be catalogued");
  assert.equal(runtime.owner, "core");
  assert.ok(runtime.features.some((feature) => feature.includes("OR-Tools CP-SAT")));
  const replenishment = catalogue.businessCapabilities.find((entry) => entry.id === "inventory-replenishment-optimization");
  assert.ok(replenishment, "ERP must own replenishment optimization semantics");
  assert.equal(replenishment.owner, "erp");
  assert.ok(replenishment.features.some((feature) => feature.includes("minimum order quantities")));
  const tradingPack = catalogue.industryPacks.find((pack) => pack.id === "trading-distribution");
  assert.ok(tradingPack.composes.includes("inventory-replenishment-optimization"));
});
