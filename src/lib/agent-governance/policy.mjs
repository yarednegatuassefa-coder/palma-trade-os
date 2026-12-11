const EVENT_TYPES = new Set(["decision","tool_call","delegation","approval_request","policy_check","task_result","error"]);
const ACTION_PATTERN = /^[a-z][a-z0-9_.:-]{1,159}$/;

export function evaluateAgentAction({ agent, actionName, toolName = null }) {
  if (!agent || agent.status !== "active") {
    return Object.freeze({ allowed: false, reason: "agent_inactive", riskSignals: { policy_violation: true, unauthorised_action: true } });
  }
  if (typeof actionName !== "string" || !ACTION_PATTERN.test(actionName)) {
    return Object.freeze({ allowed: false, reason: "invalid_action_name", riskSignals: { policy_violation: true } });
  }
  if (toolName !== null && (typeof toolName !== "string" || toolName.length > 160)) {
    return Object.freeze({ allowed: false, reason: "invalid_tool_name", riskSignals: { policy_violation: true } });
  }
  const allowed = Array.isArray(agent.allowed_actions) && agent.allowed_actions.includes(actionName);
  const allowedTool = toolName === null || (Array.isArray(agent.allowed_tools) && agent.allowed_tools.includes(toolName));
  if (!allowed || !allowedTool) {
    return Object.freeze({
      allowed: false,
      reason: !allowed ? "action_not_allowlisted" : "tool_not_allowlisted",
      riskSignals: {
        policy_violation: true,
        unauthorised_action: true,
        ...(!allowedTool ? { unexpected_tool: true } : {}),
      },
    });
  }
  return Object.freeze({ allowed: true, reason: "allowlisted", riskSignals: {} });
}

export function validateAgentEvent({ eventType, actionName, outcome, details = {} }) {
  if (!EVENT_TYPES.has(eventType)) throw new TypeError("Unsupported agent event type");
  if (typeof actionName !== "string" || !ACTION_PATTERN.test(actionName)) throw new TypeError("Invalid action name");
  if (!["allowed","blocked","success","failure","escalated","unknown"].includes(outcome)) throw new TypeError("Unsupported agent event outcome");
  if (!details || typeof details !== "object" || Array.isArray(details)) throw new TypeError("Event details must be an object");
  return true;
}
