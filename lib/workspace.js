import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export async function getWorkspace({ allowNoMembership = false } = {}) {
  const supabase = await createClient();
  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims();

  if (claimsError || !claimsData?.claims?.sub) redirect("/login");

  const userId = claimsData.claims.sub;
  const { data: memberships, error: membershipError } = await supabase
    .from("company_memberships")
    .select("company_id, role")
    .eq("user_id", userId)
    .eq("active", true)
    .limit(2);

  if (membershipError) throw new Error("Could not verify Palma workspace membership.");
  if (!memberships?.length) {
    if (allowNoMembership) return { supabase, userId, membership: null, company: null };
    redirect("/pending");
  }
  if (memberships.length > 1) {
    throw new Error("Multiple company memberships require a workspace selector before continuing.");
  }

  const membership = memberships[0];
  const { data: company, error: companyError } = await supabase
    .from("companies")
    .select("id, legal_name, trading_name, country_code, base_currency, timezone, status")
    .eq("id", membership.company_id)
    .single();

  if (companyError || !company) throw new Error("The assigned company workspace could not be loaded.");

  return { supabase, userId, membership, company };
}
