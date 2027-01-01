import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { validateTask } from "./validate-benchmark-task.mjs";

test("PALMA-FIN-001 task manifest is valid and limited to the synthetic journal-invariant test", async () => {
  const task = JSON.parse(await readFile("docs/software-factory/palma-fin-001-task.json", "utf8"));
  assert.deepEqual(validateTask(task), []);
  assert.equal(task.task_id, "PALMA-FIN-001");
  assert.equal(task.environment.base_commit, "624ef63ff37e2ed087c6e8290687da3f7b3b6ec0");
  assert.deepEqual(task.scope.allowed_paths, ["tests/postgres/finance-invariants.sql"]);
  assert.equal(task.execution.network_policy, "disabled");
  assert.deepEqual(task.execution.visible_checks, []);
  assert.equal(task.data.classification, "synthetic");
});
