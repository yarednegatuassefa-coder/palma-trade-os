import Link from "next/link";

const stages = [
  ["01", "Engagement acceptance", "Client identity, entity type, jurisdiction, service scope and assigned team"],
  ["02", "Evidence intake", "Invoices, receipts, bank statements, payroll evidence and supplier documents"],
  ["03", "AI-assisted processing", "OCR and transaction classification proposals with confidence and exception queues"],
  ["04", "Deterministic accounting", "Ledgers, supplier reconciliation, inventory costing and proposed journals"],
  ["05", "Independent review", "Reconciliation, journal, tax workpaper and report review"],
  ["06", "Client confirmation", "Resolve missing evidence and obtain explanations for exceptions"],
  ["07", "Approval and filing", "Maker-checker approval and authorized external filing workflow"],
  ["08", "Monthly delivery", "Financial reports, tax schedules, reconciliations and evidence index"],
];

const services = [
  ["Bookkeeping", "Transaction categorisation, double-entry ledgers and month-end close"],
  ["Supplier and bank reconciliation", "Invoice, payment, supplier statement and bank matching"],
  ["Inventory accounting", "Goods received, valuation and cost-of-goods calculations"],
  ["Tax preparation", "Evidence-backed workpapers using approved, effective-dated rules"],
  ["Management reporting", "Trial balance, profit and loss, balance sheet and cash-flow reporting"],
];

export default function ServiceOperationsPage() {
  return (
    <main style={{ maxWidth: 1120, margin: "0 auto", padding: "36px 22px 72px", color: "#17221d" }}>
      <header style={{ display: "flex", justifyContent: "space-between", gap: 20, flexWrap: "wrap", alignItems: "center", borderBottom: "1px solid #dce4df", paddingBottom: 22 }}>
        <div>
          <div style={{ fontSize: 12, letterSpacing: 2, color: "#65756c", fontWeight: 700 }}>PALMA TRADE OS / ACCOUNTING SERVICES</div>
          <h1 style={{ fontSize: 34, lineHeight: 1.1, margin: "12px 0 8px" }}>Accounting operations</h1>
          <p style={{ margin: 0, color: "#65756c" }}>One operating platform for Palma&apos;s managed service and future accounting-firm software.</p>
        </div>
        <Link href="/" style={{ color: "#176b4b", fontWeight: 700 }}>← Back to Control Tower</Link>
      </header>

      <section style={{ border: "1px solid #dce4df", borderRadius: 12, padding: 20, margin: "24px 0" }}>
        <div style={{ display: "flex", justifyContent: "space-between", gap: 12, flexWrap: "wrap" }}>
          <strong>Platform foundation</strong>
          <span style={{ color: "#8a5b21", background: "#fff5df", borderRadius: 99, padding: "4px 10px", fontSize: 11 }}>Pilot operations not yet enabled</span>
        </div>
        <p style={{ color: "#52645a", lineHeight: 1.65, marginBottom: 0 }}>
          The multi-client workflow and approval domain logic are implemented in the engineering branch. Persistent tenant storage, identity and access management, document intake, billing and the operator workspace must be completed before onboarding real businesses. No client records are being stored or processed by this page.
        </p>
      </section>

      <section>
        <h2 style={{ fontSize: 21 }}>Managed accounting service workflow</h2>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(235px,1fr))", gap: 10 }}>
          {stages.map(([number, title, description]) => (
            <article key={number} style={{ border: "1px solid #dce4df", borderRadius: 12, padding: 16 }}>
              <div style={{ fontSize: 11, color: "#176b4b", fontWeight: 800, letterSpacing: 1 }}>{number}</div>
              <h3 style={{ fontSize: 16, margin: "8px 0" }}>{title}</h3>
              <p style={{ color: "#65756c", fontSize: 13, lineHeight: 1.55, margin: 0 }}>{description}</p>
            </article>
          ))}
        </div>
      </section>

      <section style={{ marginTop: 30 }}>
        <h2 style={{ fontSize: 21 }}>Initial service catalogue</h2>
        <div style={{ border: "1px solid #dce4df", borderRadius: 12, overflow: "hidden" }}>
          {services.map(([name, description], index) => (
            <div key={name} style={{ padding: 16, borderBottom: index === services.length - 1 ? 0 : "1px solid #e8eeea" }}>
              <strong>{name}</strong>
              <p style={{ color: "#65756c", fontSize: 13, margin: "5px 0 0" }}>{description}</p>
            </div>
          ))}
        </div>
      </section>

      <section style={{ marginTop: 30, border: "1px solid #dce4df", borderRadius: 12, padding: 20 }}>
        <h2 style={{ fontSize: 19, margin: "0 0 8px" }}>Control rules</h2>
        <ul style={{ color: "#52645a", lineHeight: 1.8, paddingLeft: 20, margin: 0 }}>
          <li>Every record must be scoped to a client; server-side and database-level tenant isolation are mandatory.</li>
          <li>AI can extract, classify and propose. Deterministic accounting logic calculates.</li>
          <li>Journal preparation and approval require independent identities.</li>
          <li>Tax filing preparation, independent review and submission authorization require separate identities.</li>
          <li>No return is marked submitted without an external filing receipt.</li>
          <li>Only approved, effective-dated legal rules can drive tax calculations.</li>
        </ul>
      </section>

      <p style={{ marginTop: 24, color: "#65756c", fontSize: 13 }}>
        The first pilot should target a small cohort of low-complexity Ethiopian SMEs. Measure operator time, reviewer time, exceptions, onboarding effort, collection and gross margin before scaling.
      </p>
      <p><Link href="/regulatory" style={{ color: "#176b4b", fontWeight: 700 }}>Open Regulatory Intelligence →</Link></p>
    </main>
  );
}
