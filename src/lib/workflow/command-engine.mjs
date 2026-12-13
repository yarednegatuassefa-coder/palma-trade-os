const TERMINAL = new Set(["completed", "rejected", "cancelled", "failed"]);
const ALLOWED = new Set(["start", "claim_task", "complete_task", "submit_for_approval", "approve", "reject", "cancel", "timeout", "escalate"]);
const copy = (value) => JSON.parse(JSON.stringify(value));

const denied = (code) => Object.freeze({ allowed: false, code, replayed: false });

/**
 * Deterministic workflow command evaluator. It does not persist state.
 * A transactional repository must persist nextState + event + idempotency receipt atomically.
 */
export function evaluatePalmaWorkflowCommand({ instance, command, actorId, now }) {
  if (!instance || typeof instance !== "object" || !Array.isArray(instance.tasks)) return denied("INVALID_INSTANCE");
  if (!command || typeof command !== "object" || !ALLOWED.has(command.type)) return denied("UNKNOWN_COMMAND");
  if (typeof actorId !== "string" || !actorId.trim()) return denied("INVALID_ACTOR");
  if (!Number.isInteger(instance.version) || instance.version < 0) return denied("INVALID_INSTANCE_VERSION");
  if (!Number.isInteger(command.expectedVersion) || command.expectedVersion !== instance.version) return denied("VERSION_CONFLICT");
  if (typeof command.idempotencyKey !== "string" || command.idempotencyKey.trim().length < 12) return denied("INVALID_IDEMPOTENCY_KEY");
  if (!Array.isArray(instance.commandReceipts)) return denied("INVALID_IDEMPOTENCY_STATE");
  const fingerprint = JSON.stringify({
    type: command.type, expectedVersion: command.expectedVersion, taskId: command.taskId ?? null,
    escalateTo: command.escalateTo ?? null, actorId
  });
  const priorReceipt = instance.commandReceipts.find((receipt) => receipt?.key === command.idempotencyKey);
  if (priorReceipt) {
    if (priorReceipt.fingerprint !== fingerprint) return denied("IDEMPOTENCY_KEY_REUSED");
    return Object.freeze({ allowed: true, code: "IDEMPOTENT_REPLAY", replayed: true, nextState: copy(instance), event: null });
  }
  if (TERMINAL.has(instance.status)) return denied("WORKFLOW_TERMINAL");
  const timestamp = Date.parse(now);
  if (!Number.isFinite(timestamp)) return denied("INVALID_COMMAND_TIME");

  const next = copy(instance);
  const event = {
    eventType: `workflow.${command.type}.v1`,
    workflowId: instance.id,
    companyId: instance.companyId,
    actorId,
    occurredAt: new Date(timestamp).toISOString(),
    idempotencyKey: command.idempotencyKey,
    fromVersion: instance.version,
    toVersion: instance.version + 1
  };
  const task = command.taskId ? next.tasks.find((item) => item.id === command.taskId) : null;

  switch (command.type) {
    case "start":
      if (instance.status !== "draft") return denied("INVALID_STATE_TRANSITION");
      next.status = "running";
      break;
    case "claim_task":
      if (instance.status !== "running" || !task || task.status !== "open") return denied("TASK_NOT_CLAIMABLE");
      if (task.assigneeId && task.assigneeId !== actorId) return denied("TASK_ALREADY_ASSIGNED");
      task.status = "claimed";
      task.assigneeId = actorId;
      task.claimedAt = event.occurredAt;
      break;
    case "complete_task":
      if (instance.status !== "running" || !task || task.status !== "claimed") return denied("TASK_NOT_COMPLETABLE");
      if (task.assigneeId !== actorId) return denied("TASK_ASSIGNEE_MISMATCH");
      task.status = "completed";
      task.completedAt = event.occurredAt;\n      task.completedBy = actorId;
      break;
    case "submit_for_approval":
      if (instance.status !== "running" || !task || task.status !== "completed" || task.approvalRequired !== true || task.completedBy !== actorId) return denied("APPROVAL_NOT_REQUIRED_OR_READY");
      next.status = "awaiting_approval";
      next.approval = { requestedBy: actorId, requestedAt: event.occurredAt, status: "pending" };
      break;
    case "approve":
    case "reject":
      if (instance.status !== "awaiting_approval" || !instance.approval || instance.approval.status !== "pending") return denied("NO_PENDING_APPROVAL");
      if (instance.approval.requestedBy === actorId) return denied("MAKER_CHECKER_CONFLICT");
      next.approval = { ...next.approval, status: command.type === "approve" ? "approved" : "rejected", decidedBy: actorId, decidedAt: event.occurredAt };
      next.status = command.type === "approve" ? "completed" : "rejected";
      break;
    case "cancel":
      if (!["draft", "running", "awaiting_approval"].includes(instance.status)) return denied("INVALID_STATE_TRANSITION");
      if (instance.ownerId !== actorId) return denied("CANCEL_NOT_AUTHORIZED");
      next.status = "cancelled";
      next.cancelledBy = actorId;
      next.cancelledAt = event.occurredAt;
      break;
    case "timeout": {
      const deadline = Date.parse(instance.deadlineAt);
      if (!Number.isFinite(deadline) || timestamp < deadline) return denied("TIMEOUT_NOT_DUE");
      if (instance.status !== "running" && instance.status !== "awaiting_approval") return denied("TIMEOUT_NOT_APPLICABLE");
      next.status = "failed";
      next.failureCode = "DEADLINE_EXCEEDED";
      break;
    }
    case "escalate": {
      const due = Date.parse(instance.escalationDueAt);
      if (!Number.isFinite(due) || timestamp < due) return denied("ESCALATION_NOT_DUE");
      if (typeof command.escalateTo !== "string" || !command.escalateTo.trim()) return denied("ESCALATION_TARGET_REQUIRED");
      if (!task || task.status !== "open" && task.status !== "claimed") return denied("TASK_NOT_ESCALATABLE");
      task.escalatedFrom = task.assigneeId ?? null;
      task.assigneeId = command.escalateTo;
      task.escalatedAt = event.occurredAt;
      break;
    }
  }

  next.version = instance.version + 1;
  next.updatedAt = event.occurredAt;
  next.commandReceipts.push({ key: command.idempotencyKey, fingerprint, acceptedAt: event.occurredAt });
  return Object.freeze({ allowed: true, code: "COMMAND_ACCEPTED", replayed: false, nextState: next, event });
}

export function isPalmaWorkflowTerminal(status) {
  return TERMINAL.has(status);
}
