import Link from "next/link";
import { redirect } from "next/navigation";
import { signOut } from "../actions";
import { resolvePalmaPrincipal } from "../../lib/platform/server/principal";
import { getPalmaModuleStatusLabel, palmaModuleLayers, palmaModules } from "../../lib/platform/modules";

export const dynamic = "force-dynamic";

export default async function PalmaOSPage() {
  const resolution = await resolvePalmaPrincipal();
  if (resolution.status === "unauthenticated") redirect("/login");

  if (resolution.status !== "authorized") {
    return <main className="workspace-shell"><section className="workspace-card">
      <p className="eyebrow">PALMA OS / ACCESS CONTROL</p>
      <h1>{resolution.status === "no-active-membership" ? "Company membership required." : "Company access could not be verified."}</h1>
      <p>{resolution.status === "no-active-membership" ? "Your account is authenticated, but no active company membership is assigned. An authorised founder must provision access." : "PALMA could not safely resolve your identity or company access. Please try again or contact an authorised administrator."}</p>
      <form action={signOut}><button className="quiet-button">Sign out</button></form>
    </section></main>;
  }

  const { user } = resolution.principal;
  const activeCount = palmaModules.filter((module) => module.status === "active").length;
  const foundationCount = palmaModules.filter((module) => module.status === "foundation").length;
  const plannedCount = palmaModules.filter((module) => module.status === "planned").length;

  return <main className="module-shell">
    <div className="module-header">
      <Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /> <span>OPERATING SYSTEM</span></Link>
      <div className="module-header-actions">
        <span className="module-muted">Signed in: {user.email ?? "authorised user"}</span>
        <Link className="module-secondary" href="/os/speech-lab">Local speech lab</Link>
        <form action={signOut}><button className="module-secondary">Sign out</button></form>
      </div>
    </div>

    <section className="module-hero">
      <p className="eyebrow">PALMA / ENTERPRISE OPERATING PLATFORM</p>
      <h1>One governed platform.<br />Many business capabilities.</h1>
      <p>PALMA OS is the shared operating environment for PALMA applications. PALMA ERP is its first major business application. This control centre distinguishes shipped capability from foundations and planned products; it does not present roadmap items as completed software.</p>
    </section>

    <section className="module-kpis" aria-label="Platform delivery summary">
      <div><small>Active product</small><b>{activeCount}</b><span>Operational product areas</span></div>
      <div><small>Foundations in place</small><b>{foundationCount}</b><span>Partial shared capabilities</span></div>
      <div><small>Planned divisions</small><b>{plannedCount}</b><span>Not yet implemented</span></div>
      <div><small>Registered divisions</small><b>{palmaModules.length}</b><span>Target product architecture</span></div>
    </section>

    {palmaModuleLayers.map((layer) => (
      <section className="module-section" key={layer.id}>
        <div className="module-section-head">
          <div><p className="eyebrow">PLATFORM ARCHITECTURE</p><h2>{layer.title}</h2><p>{layer.description}</p></div>
        </div>
        <div className="os-module-grid">
          {palmaModules.filter((module) => module.layer === layer.id).map((module) => (
            <article className="os-module-card" key={module.id}>
              <div className="os-module-card-head">
                <span className={`os-status os-status--${module.status}`}>{getPalmaModuleStatusLabel(module.status)}</span>
                <span className="os-module-code">{module.id.toUpperCase()}</span>
              </div>
              <h3>{module.name}</h3>
              <p>{module.purpose}</p>
              <ul>{module.capabilities.map((capability) => <li key={capability}>{capability}</li>)}</ul>
              <div className="os-module-evidence"><b>Current evidence</b><p>{module.currentEvidence}</p></div>
              {module.route ? <Link className="os-module-link" href={module.route}>Open available workspace <span aria-hidden="true">→</span></Link> : <span className="os-module-unavailable">No standalone workspace released</span>}
            </article>
          ))}
        </div>
      </section>
    ))}

    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">ARCHITECTURAL RULES</p><h2>How the platform will be built</h2></div></div>
      <div className="os-principles">
        <p><b>Shared core, bounded applications.</b> Identity, organisation, permissions, audit and integration contracts are reusable services; business applications own their domain workflows.</p>
        <p><b>One source of truth.</b> Financial, inventory and operational facts are persisted once and exposed through governed domain interfaces.</p>
        <p><b>Security before convenience.</b> Company scope is derived server-side; PostgreSQL policies remain an enforcement layer. AI cannot approve purchases, post journals or move money.</p>
        <p><b>Configurable, not hard-coded.</b> Legal entities, divisions, branches, warehouses, currencies and approval policies are distinct dimensions.</p>
        <p><b>Evidence before release claims.</b> A module is active only when its workflows, permissions, tests and production behaviour have been verified.</p>
      </div>
    </section>
    <footer className="fieldwork-footer"><span>PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.</span><span>PLATFORM REGISTER · DELIVERY STATUS IS EVIDENCE-BASED</span></footer>
  </main>;
}
