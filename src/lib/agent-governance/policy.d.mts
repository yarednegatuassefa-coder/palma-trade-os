export type AgentPolicyRecord = {
  status: string;
  allowed_actions?: unknown;
  allowed_tools?: unknown;
};
export type AgentActionDecision = {
  allowed: boolean;
  reason: string;
  riskSignals: Record<string, boolean>;
};
export function evaluateAgentAction(input: {
  agent: AgentPolicyRecord | null | undefined;
  actionName: string;
  toolName?: string | null;
}): AgentActionDecision;
export function validateAgentEvent(input: {
  eventType: string;
  actionName: string;
  outcome: string;
  details?: Record<string, unknown>;
}): true;
