import { redirect } from "next/navigation";
import { signOut } from "./actions";
import { createClient } from "../lib/supabase/server";
import { resolvePalmaPrincipal } from "../lib/platform/server/principal";
import { getAuthorizedCompanyIds } from "../lib/platform/server/membership-policy.mjs";
export const dynamic = "force-dynamic";

export default async function Home() {
  const resolution = await resolvePalmaPrincipal();
  if (resolution.status === "unauthenticated") redirect("/login");
  if (resolution.status !== "authorized") return <main className="workspace-shell"><section className="workspace-card"><p className="eyebrow">PALMA / ACCESS CONTROL</p><h1>{resolution.status === "no-active-membership" ? "Your account has no active company membership." : "Company access could not be verified."}</h1><p>{resolution.status === "no-active-membership" ? "Ask an authorised company founder to provision your role. PALMA will not expose company data until membership exists." : "PALMA could not safely resolve your identity or company access. Please try again or contact an authorised administrator."}</p><form action={signOut}><button className="quiet-button">Sign out</button></form></section></main>;

  const { user, memberships } = resolution.principal;
  const supabase = await createClient();
  const companyIds = getAuthorizedCompanyIds(memberships);
  const { data: companies, error } = await supabase.from("companies")
    .select("id, legal_name, trading_name, status, base_currency, timezone").in("id", companyIds);
  if (error) return <main className="workspace-shell"><section className="workspace-card"><h1>Company workspace unavailable</h1><p>{error.message}</p><form action={signOut}><button className="quiet-button">Sign out</button></form></section></main>;

  const counts = await Promise.all(companyIds.map(async companyId => {
    const result = await supabase.from("commercial_evidence_records").select("id", { count: "exact", head: true }).eq("company_id", companyId);
    return { companyId, count: result.error ? null : result.count };
  }));

  return <main className="workspace-shell">
    <header className="workspace-top"><div className="brand-lockup logo-sheen"><img src="/brand/palma-wordmark.svg" alt="Palma" /></div><form action={signOut}><button className="quiet-button">Sign out</button></form></header>
    <section className="workspace-intro"><div className="workspace-overline"><span className="workspace-overline-mark">P</span><span>PALMA ERP <i>·</i> CONTROLLED BUSINESS WORKSPACE</span><span className="workspace-live-indicator">SESSION VERIFIED</span></div><p className="eyebrow">AUTHENTICATED COMPANY WORKSPACE</p><h1>Operational control starts with verified records.</h1><p>Signed in as {user.email ?? "authorised user"}. Access is checked against active company membership and enforced again by PostgreSQL row-level security.</p></section>
    <section className="company-grid">{(companies ?? []).map(company => {
      const membership = memberships.find(m => m.company_id === company.id);
      const count = counts.find(c => c.companyId === company.id)?.count;
      return <article className="company-card" key={company.id}><div className="company-card-head"><span className="status-dot"/>{company.status.replaceAll("_", " ")}</div><h2>{company.trading_name || company.legal_name}</h2><p>{company.legal_name}</p><dl><div><dt>Your role</dt><dd>{membership?.role.replaceAll("_", " ")}</dd></div><div><dt>Base currency</dt><dd>{company.base_currency}</dd></div><div><dt>Timezone</dt><dd>{company.timezone}</dd></div><div><dt>Commercial evidence records</dt><dd>{count === null || count === undefined ? "Unavailable" : count}</dd></div></dl><div className="company-card-foot">Tenant-scoped database connection</div></article>;
    })}</section>
    <section className="workspace-module-links"><a href="/os"><small>PLATFORM</small><b>PALMA OS control centre →</b><span>Platform divisions, architecture and delivery status</span></a><a href="/procurement"><small>MODULE 01</small><b>Procurement control →</b><span>Requests, suppliers and quote evidence</span></a><a href="/accounting"><small>MODULE 02</small><b>Accounting control →</b><span>Chart of accounts, periods and journals</span></a><a href="/pilot"><small>MODULE 03</small><b>Commercial fieldwork →</b><span>Demand, supplier, transport and SKU evidence</span></a><a href="/inventory"><small>MODULE 04</small><b>Inventory control →</b><span>Stock position, locations and movement ledger</span></a>{process.env.NEXT_PUBLIC_PALMA_PROCUREMENT_V2_ENABLED === "true" && <><a href="/procurement-v2"><small>MODULE 05</small><b>Advanced procurement →</b><span>Supplier master, purchase orders and authority</span></a><a href="/receiving"><small>MODULE 06</small><b>Goods receiving →</b><span>Warehouse receipts and accepted-stock posting</span></a><a href="/payables"><small>MODULE 07</small><b>Accounts payable →</b><span>Supplier invoices, matching and proposals</span></a></>}</section>
    <section className="workspace-note"><b>Foundation release</b><p>Authentication, membership verification and tenant-scoped reads are implemented here. The commercial fieldwork module is available at <a href="/pilot">/pilot</a>. It uses the authenticated company session; the browser backup remains a recovery copy until the reviewed import migration is applied.</p></section>
  </main>;
}