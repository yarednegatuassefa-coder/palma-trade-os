import test from "node:test";
import assert from "node:assert/strict";
import { evaluatePalmaWorkflowCommand, isPalmaWorkflowTerminal } from "../src/lib/workflow/command-engine.mjs";

const base = () => ({
  id: "workflow-1", companyId: "company-1", ownerId: "maker-1",
  status: "draft", version: 0, commandReceipts: [], deadlineAt: "2026-12-13T12:00:00.000Z",
  escalationDueAt: "2026-12-13T11:00:00.000Z",
  tasks: [{ id: "task-1", status: "open", assigneeId: null, approvalRequired: true }]
});
const command = (type, extra = {}) => ({ type, expectedVersion: 0, idempotencyKey: "workflow-command-0001", ...extra });
const now = "2026-12-13T10:00:00.000Z";

test("start requires draft state and increments the optimistic version", () => {
  const result = evaluatePalmaWorkflowCommand({ instance: base(), command: command("start"), actorId: "maker-1", now });
  assert.equal(result.allowed, true);
  assert.equal(result.nextState.status, "running");
  assert.equal(result.nextState.version, 1);
  assert.equal(result.event.toVersion, 1);
});

test("stale writes are rejected and cannot mutate the caller's state", () => {
  const state = { ...base(), status: "running", version: 3 };
  const result = evaluatePalmaWorkflowCommand({ instance: state, command: command("claim_task"), actorId: "worker-1", now });
  assert.equal(result.code, "VERSION_CONFLICT");
  assert.equal(state.tasks[0].status, "open");
});

test("task claim and completion are restricted to the assigned actor", () => {
  const state = { ...base(), status: "running" };
  const claimed = evaluatePalmaWorkflowCommand({ instance: state, command: command("claim_task", { taskId: "task-1" }), actorId: "worker-1", now });
  assert.equal(claimed.allowed, true);
  const wrongActor = evaluatePalmaWorkflowCommand({ instance: claimed.nextState, command: command("complete_task", { taskId: "task-1", expectedVersion: 1, idempotencyKey: "workflow-command-0002" }), actorId: "worker-2", now });
  assert.equal(wrongActor.code, "TASK_ASSIGNEE_MISMATCH");
  const completed = evaluatePalmaWorkflowCommand({ instance: claimed.nextState, command: command("complete_task", { taskId: "task-1", expectedVersion: 1, idempotencyKey: "workflow-command-0003" }), actorId: "worker-1", now });
  assert.equal(completed.nextState.tasks[0].status, "completed");
});

test("maker cannot approve or reject their own request", () => {
  const state = { ...base(), status: "awaiting_approval", version: 2, approval: { requestedBy: "maker-1", status: "pending" } };
  const result = evaluatePalmaWorkflowCommand({ instance: state, command: command("approve", { expectedVersion: 2 }), actorId: "maker-1", now });
  assert.equal(result.code, "MAKER_CHECKER_CONFLICT");
});

test("independent approval completes only a pending approval", () => {
  const state = { ...base(), status: "awaiting_approval", version: 2, approval: { requestedBy: "maker-1", status: "pending" } };
  const result = evaluatePalmaWorkflowCommand({ instance: state, command: command("approve", { expectedVersion: 2 }), actorId: "checker-1", now });
  assert.equal(result.nextState.status, "completed");
  assert.equal(result.nextState.approval.decidedBy, "checker-1");
  assert.equal(isPalmaWorkflowTerminal(result.nextState.status), true);
});

test("idempotent replay returns the original state without a second event", () => {
  const state = { ...base(), status: "running", commandReceipts: [{ key: "workflow-command-0001", fingerprint: JSON.stringify({ type: "claim_task", expectedVersion: 0, taskId: "task-1", escalateTo: null, actorId: "worker-1" }) }] };
  const result = evaluatePalmaWorkflowCommand({ instance: state, command: command("claim_task", { taskId: "task-1" }), actorId: "worker-1", now });
  assert.equal(result.replayed, true);
  assert.equal(result.event, null);
  assert.equal(result.nextState.tasks[0].status, "open");
});

test("timeout and escalation cannot run before their deadlines", () => {
  const state = { ...base(), status: "running" };
  const timeout = evaluatePalmaWorkflowCommand({ instance: state, command: command("timeout"), actorId: "system-1", now });
  assert.equal(timeout.code, "TIMEOUT_NOT_DUE");
  const escalation = evaluatePalmaWorkflowCommand({ instance: state, command: command("escalate", { taskId: "task-1", escalateTo: "manager-1" }), actorId: "system-1", now });
  assert.equal(escalation.code, "ESCALATION_NOT_DUE");
});

test("escalation requires a due timer and explicit target", () => {
  const state = { ...base(), status: "running" };
  const result = evaluatePalmaWorkflowCommand({ instance: state, command: command("escalate", { expectedVersion: 0, idempotencyKey: "workflow-command-0009", taskId: "task-1", escalateTo: "manager-1" }), actorId: "system-1", now: "2026-12-13T11:30:00.000Z" });
  assert.equal(result.allowed, true);
  assert.equal(result.nextState.tasks[0].assigneeId, "manager-1");
});

test("terminal workflows reject further state changes", () => {
  const state = { ...base(), status: "completed" };
  assert.equal(evaluatePalmaWorkflowCommand({ instance: state, command: command("cancel"), actorId: "maker-1", now }).code, "WORKFLOW_TERMINAL");
});

test("malformed commands fail closed", () => {
  assert.equal(evaluatePalmaWorkflowCommand({ instance: base(), command: command("delete"), actorId: "maker-1", now }).code, "UNKNOWN_COMMAND");
  assert.equal(evaluatePalmaWorkflowCommand({ instance: base(), command: command("start", { idempotencyKey: "x" }), actorId: "maker-1", now }).code, "INVALID_IDEMPOTENCY_KEY");
});
