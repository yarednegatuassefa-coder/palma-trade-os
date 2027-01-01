export type PalmaDomainId = "core" | "connect" | "workflow" | "governance" | "documents" | "ai" | "erp" | "finance" | "commerce" | "crm" | "people" | "intelligence" | "analytics";
export interface PalmaDomainContract {
  id: PalmaDomainId;
  layer: "platform" | "business" | "intelligence";
  owner: PalmaDomainId;
  responsibility: string;
  authoritativeRecords: string[];
  commands: string[];
  permissions: string[];
  publishes: string[];
  consumes: string[];
  dependsOn: PalmaDomainId[];
  prohibitedDirectWrites: string[];
}
export interface PalmaDomainEvent {
  contractVersion: 1;
  eventId: string;
  eventType: string;
  sourceDomain: PalmaDomainId;
  targetDomain: PalmaDomainId;
  companyId: string;
  actor: { type: "human" | "service" | "agent"; id: string };
  correlationId: string;
  causationId?: string | null;
  idempotencyKey: string;
  occurredAt: string;
  sensitivity?: "public" | "internal" | "confidential" | "restricted";
  payload: Record<string, unknown>;
}
export function listPalmaDomainContracts(): PalmaDomainContract[];
export function getPalmaDomainContract(domainId: string): PalmaDomainContract | null;
export function validatePalmaDomainEvent(event: unknown): { valid: boolean; errors: string[] };
