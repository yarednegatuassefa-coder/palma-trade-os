import { redirect } from "next/navigation";
import { signOut } from "./actions";
import { createClient } from "../lib/supabase/server";
export const dynamic = "force-dynamic";

export default async function Home() {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const { data: memberships, error: membershipError } = await supabase
    .from("company_memberships").select("company_id, role, active")
    .eq("user_id", user.id).eq("active", true);

  if (membershipError) return <main className="workspace-shell"><section className="workspace-card"><p className="eyebrow">PALMA / ACCESS CHECK</p><h1>Company access could not be verified.</h1><p>{membershipError.message}</p><form action={signOut}><button className="quiet-button">Sign out</button></form></section></main>;
  if (!memberships?.length) return <main className="workspace-shell"><section className="workspace-card"><p className="eyebrow">PALMA / ACCESS NOT PROVISIONED</p><h1>Your account is authenticated, but has no active company membership.</h1><p>Ask an authorised company founder to provision your role. Palma will not expose company data until membership exists.</p><form action={signOut}><button className="quiet-button">Sign out</button></form></section></main>;

  const companyIds = [...new Set(memberships.map(m => m.company_id))];
  const { data: companies, error } = await supabase.from("companies")
    .select("id, legal_name, trading_name, status, base_currency, timezone").in("id", companyIds);
  if (error) return <main className="workspace-shell"><section className="workspace-card"><h1>Company workspace unavailable</h1><p>{error.message}</p><form action={signOut}><button className="quiet-button">Sign out</button></form></section></main>;

  const counts = await Promise.all(companyIds.map(async companyId => {
    const result = await supabase.from("commercial_evidence_records").select("id", { count: "exact", head: true }).eq("company_id", companyId);
    return { companyId, count: result.error ? null : result.count };
  }));

  return <main className="workspace-shell">
    <header className="workspace-top"><div className="brand-lockup logo-sheen"><img src="/brand/palma-wordmark.svg" alt="Palma" /></div><form action={signOut}><button className="quiet-button">Sign out</button></form></header>
    <section className="workspace-intro"><p className="eyebrow">AUTHENTICATED COMPANY WORKSPACE</p><h1>Operational control starts with verified records.</h1><p>Signed in as {user.email ?? "authorised user"}. Access is checked against active company membership and enforced again by PostgreSQL row-level security.</p></section>
    <section className="company-grid">{(companies ?? []).map(company => {
      const membership = memberships.find(m => m.company_id === company.id);
      const count = counts.find(c => c.companyId === company.id)?.count;
      return <article className="company-card" key={company.id}><div className="company-card-head"><span className="status-dot"/>{company.status.replaceAll("_", " ")}</div><h2>{company.trading_name || company.legal_name}</h2><p>{company.legal_name}</p><dl><div><dt>Your role</dt><dd>{membership?.role.replaceAll("_", " ")}</dd></div><div><dt>Base currency</dt><dd>{company.base_currency}</dd></div><div><dt>Timezone</dt><dd>{company.timezone}</dd></div><div><dt>Commercial evidence records</dt><dd>{count === null || count === undefined ? "Unavailable" : count}</dd></div></dl><div className="company-card-foot">Tenant-scoped database connection</div></article>;
    })}</section>
    <section className="workspace-module-links"><a href="/procurement"><small>MODULE 01</small><b>Procurement control →</b><span>Requests, suppliers and quote evidence</span></a><a href="/accounting"><small>MODULE 02</small><b>Accounting control →</b><span>Chart of accounts, periods and journals</span></a><a href="/pilot"><small>MODULE 03</small><b>Commercial fieldwork →</b><span>Demand, supplier, transport and SKU evidence</span></a><a href="/inventory"><small>MODULE 04</small><b>Inventory control →</b><span>Stock position, locations and movement ledger</span></a><a href="/payables"><small>MODULE 05</small><b>Accounts payable →</b><span>Supplier invoices, matching and payable proposals</span></a><a href="/receiving"><small>MODULE 06</small><b>Goods receiving →</b><span>Warehouse receipts and accepted-stock posting</span></a><a href="/agent-governance"><small>MODULE 07</small><b>Agent governance →</b><span>Agent registry, behavioural drift and audit telemetry</span></a></section>
    <section className="workspace-note"><b>Foundation release</b><p>Authentication, membership verification and tenant-scoped reads are implemented here. The commercial fieldwork module is available at <a href="/pilot">/pilot</a>. It uses the authenticated company session; the browser backup remains a recovery copy until the reviewed import migration is applied.</p></section>
  </main>;
}