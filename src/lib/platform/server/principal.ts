import type { User } from "@supabase/supabase-js";
import { createClient } from "../../supabase/server";
import { parseActiveMemberships, type PalmaCompanyMembership } from "./membership-policy.mjs";

export interface PalmaPrincipal {
  user: User;
  memberships: PalmaCompanyMembership[];
}

export type PalmaPrincipalResolution =
  | { status: "unauthenticated" }
  | { status: "authentication-unavailable" }
  | { status: "membership-unavailable" }
  | { status: "no-active-membership"; user: User }
  | { status: "authorized"; principal: PalmaPrincipal };

/**
 * Resolve the signed-in human and their active company memberships using the
 * caller's cookie-bound Supabase session and the database's own RLS policy.
 * This is context resolution, not a substitute for domain authorization.
 */
export async function resolvePalmaPrincipal(): Promise<PalmaPrincipalResolution> {
  const supabase = await createClient();
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (!user) {
    if (authError && authError.name !== "AuthSessionMissingError") return { status: "authentication-unavailable" };
    return { status: "unauthenticated" };
  }
  if (authError) return { status: "authentication-unavailable" };

  const { data, error } = await supabase
    .from("company_memberships")
    .select("company_id, role, active")
    .eq("user_id", user.id)
    .eq("active", true)
    .order("company_id", { ascending: true });

  if (error) return { status: "membership-unavailable" };
  const memberships = parseActiveMemberships(data);
  if (!memberships) return { status: "membership-unavailable" };
  if (memberships.length === 0) return { status: "no-active-membership", user };

  return { status: "authorized", principal: { user, memberships } };
}
