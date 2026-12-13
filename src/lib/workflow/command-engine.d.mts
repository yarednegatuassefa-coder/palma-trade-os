export interface PalmaWorkflowTask {
  id: string; status: "open" | "claimed" | "completed"; assigneeId: string | null;
  approvalRequired?: boolean; claimedAt?: string; completedAt?: string; completedBy?: string;
  escalatedFrom?: string | null; escalatedAt?: string;
}
export interface PalmaWorkflowInstance {
  id: string; companyId: string; ownerId: string; status: "draft" | "running" | "awaiting_approval" | "completed" | "rejected" | "cancelled" | "failed";
  version: number; commandReceipts: Array<{ key: string; fingerprint: string; acceptedAt: string }>; tasks: PalmaWorkflowTask[];
  deadlineAt?: string; escalationDueAt?: string;
  approval?: { requestedBy: string; requestedAt?: string; status: "pending" | "approved" | "rejected"; decidedBy?: string; decidedAt?: string };
  [key: string]: unknown;
}
export interface PalmaWorkflowCommand { type: string; expectedVersion: number; idempotencyKey: string; taskId?: string; escalateTo?: string; }
export function evaluatePalmaWorkflowCommand(input: { instance: PalmaWorkflowInstance; command: PalmaWorkflowCommand; actorId: string; now: string }): { allowed: boolean; code: string; replayed: boolean; nextState?: PalmaWorkflowInstance; event?: Record<string, unknown> | null };
export function isPalmaWorkflowTerminal(status: string): boolean;
