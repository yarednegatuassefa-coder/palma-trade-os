import "server-only";

import { createClient as createSupabaseClient } from "@supabase/supabase-js";
import { resolvePalmaCompanyContext } from "./principal";
import { validatePalmaGrantSnapshotPayload } from "./grant-repository-policy.mjs";
import type { PalmaGrantSnapshot } from "./grant-snapshot.mjs";

export type PalmaGrantRepositoryResult =
  | { status: "unauthenticated" | "authentication-unavailable" | "membership-unavailable" | "no-active-membership" | "company-not-authorized" }
  | { status: "registry-unavailable" }
  | { status: "registry-invalid"; code: string }
  | {
      status: "authorized";
      principal: { user: { id: string }; memberships: unknown[] };
      membership: { company_id: string; role: string; active: true };
      grantSnapshot: PalmaGrantSnapshot;
    };

/**
 * Load a company-scoped permission snapshot from the trusted SQL RPC.
 * Human identity and company membership are re-resolved from the caller's
 * cookie-bound session before the server-only service-role client is created.
 * Never expose this function to client components or accept client snapshots.
 */
export async function loadPalmaGrantSnapshot(companyId: string): Promise<PalmaGrantRepositoryResult> {
  let context;
  try {
    context = await resolvePalmaCompanyContext(companyId);
  } catch {
    return { status: "membership-unavailable" };
  }
  if (context.status !== "authorized") return context;

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!supabaseUrl || !serviceRoleKey) return { status: "registry-unavailable" };

  try {
    const client = createSupabaseClient<any>(supabaseUrl, serviceRoleKey, {
      auth: {
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUrl: false,
      },
    });
    const { data, error } = await client.rpc("palma_get_permission_snapshot", {
      p_company_id: companyId,
    });
    if (error || !data) return { status: "registry-unavailable" };

    const validation = validatePalmaGrantSnapshotPayload(companyId, data);
    if (!validation.ok) return { status: "registry-invalid", code: validation.code };

    return {
      status: "authorized",
      principal: context.principal,
      membership: context.membership,
      grantSnapshot: validation.snapshot,
    };
  } catch {
    return { status: "registry-unavailable" };
  }
}
