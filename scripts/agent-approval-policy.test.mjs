import test from "node:test";
import assert from "node:assert/strict";
import catalog from "../src/lib/platform/server/permission-catalog.json" with { type: "json" };
import approvalAuthorityMap from "../src/lib/agent-security/approval-authority-map.json" with { type: "json" };

const permissions = new Map(catalog.map((item) => [item.id, item]));

test("every approval authority mapping is explicit and references a maker-checker approver permission", () => {
  for (const [actionPermissionId, approverPermissionId] of Object.entries(approvalAuthorityMap)) {
    const action = permissions.get(actionPermissionId);
    const approver = permissions.get(approverPermissionId);
    assert.ok(action, `unknown action permission ${actionPermissionId}`);
    assert.ok(approver, `unknown approval permission ${approverPermissionId}`);
    assert.equal(action.approval, "maker_checker");
    assert.equal(action.approvalActor, "approver");
    assert.equal(approver.approvalActor, "approver");
  }
});

test("independent-executor permissions are deliberately not mapped to ordinary maker-checker approval", () => {
  for (const item of catalog.filter((permission) => permission.approval === "maker_checker_independent_executor")) {
    assert.equal(Object.hasOwn(approvalAuthorityMap, item.id), false);
  }
});

test("every maker-checker permission requiring an approver has an explicit authority mapping", () => {
  for (const item of catalog.filter((permission) => permission.approval === "maker_checker" && permission.approvalActor === "approver")) {
    assert.equal(typeof approvalAuthorityMap[item.id], "string", `missing checker authority for ${item.id}`);
  }
});
