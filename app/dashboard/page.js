import Link from "next/link";
import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

async function count(supabase, table, companyId, extra = null) {
  let query = supabase.from(table).select("id", { count: "exact", head: true }).eq("company_id", companyId);
  if (extra) query = query.eq(extra[0], extra[1]);
  const { count: total, error } = await query;
  if (error) throw error;
  return total ?? 0;
}

export default async function OverviewPage() {
  const { supabase, company } = await getWorkspace();
  const [retailers, suppliers, products, interviews, quotes, requests, orders, movements] = await Promise.all([
    count(supabase, "counterparties", company.id, ["kind", "retailer"]),
    count(supabase, "counterparties", company.id, ["kind", "supplier"]),
    count(supabase, "products", company.id),
    count(supabase, "retailer_interviews", company.id),
    count(supabase, "supplier_quotes", company.id),
    count(supabase, "purchase_requests", company.id),
    count(supabase, "purchase_orders", company.id),
    count(supabase, "inventory_movements", company.id),
  ]);

  const stats = [
    ["Retailer records", retailers, "Anonymous research identities"],
    ["Interviews", interviews, "Actual buying-cycle evidence"],
    ["Suppliers", suppliers, "Prospects and verified suppliers"],
    ["Products", products, "Product specifications and SKUs"],
    ["Supplier quotes", quotes, "Written sourcing evidence"],
    ["Purchase requests", requests, "Budget approval workflow"],
    ["Purchase orders", orders, "Approved commitments"],
    ["Stock movements", movements, "Recorded inventory activity"],
  ];

  return (
    <>
      <div className="page-header">
        <div><div className="eyebrow">CONTROL ROOM / OVERVIEW</div><h1>Business at a glance.</h1><p>Palma is in its pre-operational stage. This workspace tracks evidence and approvals; it does not treat targets as completed work.</p></div>
        <div className="header-meta">CURRENCY · {company.base_currency} &nbsp; / &nbsp; {company.timezone}</div>
      </div>
      <div className="stats-grid">
        {stats.map(([label, value, note]) => <div className="stat-card" key={label}><div className="stat-label">{label}</div><div className="stat-value">{value}</div><div className="stat-note">{note}</div></div>)}
      </div>
      <div className="content-grid">
        <section className="panel">
          <div className="panel-heading"><h2>Operating sequence</h2><span>CAPITAL DISCIPLINE</span></div>
          <div className="control-list">
            {[
              ["01","Validate retailer demand","Capture recent quantities, replenishment cycles, prices and evidence grades."],
              ["02","Verify supplier economics","Collect comparable written quotations for identical specifications and delivery terms."],
              ["03","Approve the purchase request","Founder A confirms budget, cash exposure, tax and licensing readiness."],
              ["04","Commit only within authority","Founder B's delegated limits are enforced at database level; larger commitments require Founder A."],
              ["05","Reconcile and review","Record goods, sales, payments and journals only against supporting evidence."],
            ].map(([n,title,desc])=><div className="control-row" key={n}><div className="control-mark">{n}</div><div><strong>{title}</strong><p>{desc}</p></div></div>)}
          </div>
        </section>
        <section className="panel">
          <div className="panel-heading"><h2>Next actions</h2><span>FIELDWORK</span></div>
          <div className="control-list">
            <div className="control-row"><div className="control-mark">↗</div><div><strong>Record retailer interviews</strong><p>Use anonymous codes. Do not store personal contacts in the shared repository.</p><Link className="text-link" href="/dashboard/retailers">Open retailer research →</Link></div></div>
            <div className="control-row"><div className="control-mark">↗</div><div><strong>Add suppliers and products</strong><p>Build a comparable quote set before selecting inventory.</p><Link className="text-link" href="/dashboard/sourcing">Open sourcing →</Link></div></div>
            <div className="control-row"><div className="control-mark">↗</div><div><strong>Submit a purchase request</strong><p>Submitting a request does not authorise an order or payment.</p><Link className="text-link" href="/dashboard/procurement">Open procurement →</Link></div></div>
          </div>
        </section>
      </div>
      <section className="panel section-gap">
        <div className="panel-heading"><h2>Operating status</h2><span>NO INVENTORY COMMITMENT AUTHORISED</span></div>
        <div className="empty-state"><strong>Evidence before inventory.</strong> Twenty retailer interviews are a research target, not completed demand. Supplier quotations, recurring demand, fully loaded contribution and cash requirements must be verified before Founder A approves a pilot purchase.</div>
      </section>
    </>
  );
}
