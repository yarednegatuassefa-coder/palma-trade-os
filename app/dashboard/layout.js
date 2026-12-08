import Link from "next/link";
import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

const navigation = [
  { href: "/dashboard", label: "Overview", icon: "◫" },
  { href: "/dashboard/retailers", label: "Retailer research", icon: "◎" },
  { href: "/dashboard/sourcing", label: "Suppliers & products", icon: "◇" },
  { href: "/dashboard/procurement", label: "Procurement", icon: "⇄" },
  { href: "/dashboard/inventory", label: "Inventory", icon: "▦" },
  { href: "/dashboard/sales", label: "Sales & cash", icon: "↗" },
  { href: "/dashboard/finance", label: "Finance", icon: "∑" },
];

export default async function DashboardLayout({ children }) {
  const { membership, company } = await getWorkspace();
  return (
    <div className="app-frame">
      <aside className="sidebar">
        <Link href="/dashboard" className="sidebar-brand">
          <span className="brand-mark small">P</span>
          <span><strong>PALMA</strong><small>OPERATING SYSTEM</small></span>
        </Link>
        <div className="workspace-label">WORKSPACE</div>
        <div className="company-chip">
          <span className="status-dot" />
          <span><strong>{company.trading_name}</strong><small>{company.status.replace("_", " ")}</small></span>
        </div>
        <nav className="side-nav">
          {navigation.map((item) => (
            <Link href={item.href} key={item.href} className="nav-link">
              <span className="nav-icon">{item.icon}</span>{item.label}
            </Link>
          ))}
        </nav>
        <div className="sidebar-bottom">
          <div className="role-chip">{membership.role.replace("_", " ")}</div>
          <form action="/auth/signout" method="post"><button className="signout-button">Sign out ↗</button></form>
        </div>
      </aside>
      <main className="main-panel">
        <header className="topbar">
          <div><span className="topbar-kicker">PALMA / ADDIS ABABA</span><span className="topbar-title">{company.legal_name}</span></div>
          <span className="environment-pill">PRE-OPERATIONAL</span>
        </header>
        <div className="page-content">{children}</div>
      </main>
    </div>
  );
}
