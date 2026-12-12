import registry from "./modules.json";

export type PalmaModuleLayer = "platform" | "business" | "intelligence";
export type PalmaModuleStatus = "active" | "foundation" | "planned";

export interface PalmaModule {
  id: string;
  name: string;
  layer: PalmaModuleLayer;
  status: PalmaModuleStatus;
  purpose: string;
  capabilities: string[];
  currentEvidence: string;
  route: string | null;
}

export const palmaModules = registry as PalmaModule[];

export const palmaModuleLayers: Array<{ id: PalmaModuleLayer; title: string; description: string }> = [
  { id: "platform", title: "Shared platform", description: "Capabilities that every PALMA application can reuse." },
  { id: "business", title: "Business applications", description: "Operational products built on the shared platform." },
  { id: "intelligence", title: "Intelligence and measurement", description: "Decision support built on governed, trustworthy data." }
];

export function getPalmaModuleStatusLabel(status: PalmaModuleStatus): string {
  if (status === "active") return "Active product";
  if (status === "foundation") return "Foundation exists";
  return "Planned";
}
