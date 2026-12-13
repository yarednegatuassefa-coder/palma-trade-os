import { redirect } from "next/navigation";
import { resolvePalmaPrincipal } from "../../lib/platform/server/principal";
import { createClient } from "../../lib/supabase/server";
import { CrmWorkspace } from "./crm-workspace";

export const dynamic = "force-dynamic";

export default async function CrmPage() {
  const resolution = await resolvePalmaPrincipal();
  if (resolution.status === "unauthenticated") redirect("/login");
  if (resolution.status !== "authorized") {
    return <main className="crm-shell"><section className="crm-boundary">
      <h1>CRM access unavailable</h1>
      <p>Your identity or active company membership could not be verified. No customer data was loaded.</p>
    </section></main>;
  }

  const companyId = resolution.principal.memberships[0].company_id;
  const db = await createClient();
  const [accountsResult, contactsResult, leadsResult, casesResult, relationshipsResult] = await Promise.all([
    db.from("crm_accounts").select("id,display_name,account_type,lifecycle_status,created_at").eq("company_id", companyId).order("created_at", { ascending: false }).limit(100),
    db.from("crm_contacts").select("id,full_name,email,phone,job_title").eq("company_id", companyId).order("created_at", { ascending: false }).limit(100),
    db.from("crm_leads").select("id,full_name,organisation_name,email,phone,source,status,version").eq("company_id", companyId).order("created_at", { ascending: false }).limit(100),
    db.from("crm_cases").select("id,case_number,subject,priority,status,version,created_at").eq("company_id", companyId).order("created_at", { ascending: false }).limit(100),
    db.from("crm_account_contacts").select("id,account_id,contact_id,relationship_role,is_primary").eq("company_id", companyId).limit(200),
  ]);
  const schemaReady = !accountsResult.error && !contactsResult.error;
  const pipelineReady = !leadsResult.error;
  const serviceReady = !casesResult.error;
  return <CrmWorkspace
    companyId={companyId}
    accounts={accountsResult.data ?? []}
    contacts={contactsResult.data ?? []}
    leads={leadsResult.data ?? []}
    cases={casesResult.data ?? []}
    relationships={relationshipsResult.data ?? []}
    schemaReady={schemaReady}
    pipelineReady={pipelineReady}
    serviceReady={serviceReady}
  />;
}
