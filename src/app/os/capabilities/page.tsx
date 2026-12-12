import Link from "next/link";
import { redirect } from "next/navigation";
import { signOut } from "../../actions";
import { resolvePalmaPrincipal } from "../../../lib/platform/server/principal";
import { palmaModules } from "../../../lib/platform/modules";
import catalogue from "../../../lib/platform/capabilities.json";

export const dynamic = "force-dynamic";

const moduleNames = new Map(palmaModules.map((entry) => [entry.id, entry.name]));

function CapabilityGroup({ title, description, entries }: { title: string; description: string; entries: Array<{ id: string; name: string; owner: string; features?: string[]; audience?: string }> }) {
  return <section className="module-section">
    <div className="module-section-head"><div><p className="eyebrow">CAPABILITY CATALOGUE</p><h2>{title}</h2><p>{description}</p></div></div>
    <div className="os-capability-grid">
      {entries.map((entry) => <article className="os-capability-card" key={entry.id}>
        <div className="os-module-card-head"><span className="os-status os-status--planned">Scope defined</span><span className="os-module-code">{entry.id.toUpperCase()}</span></div>
        <h3>{entry.name}</h3>
        {entry.audience ? <p className="os-capability-audience">Audience: {entry.audience}</p> : null}
        <p className="os-capability-owner">Accountable division: <b>{moduleNames.get(entry.owner) ?? entry.owner}</b></p>
        {entry.features?.length ? <ul>{entry.features.map((feature) => <li key={feature}>{feature}</li>)}</ul> : null}
      </article>)}
    </div>
  </section>;
}

export default async function PalmaCapabilitiesPage() {
  const resolution = await resolvePalmaPrincipal();
  if (resolution.status === "unauthenticated") redirect("/login");

  if (resolution.status !== "authorized") {
    return <main className="workspace-shell"><section className="workspace-card">
      <p className="eyebrow">PALMA OS / ACCESS CONTROL</p>
      <h1>{resolution.status === "no-active-membership" ? "Company membership required." : "Company access could not be verified."}</h1>
      <p>{resolution.status === "no-active-membership" ? "An active company membership is required to view the PALMA capability catalogue." : "PALMA could not safely resolve your identity or company access. Please try again or contact an authorised administrator."}</p>
      <form action={signOut}><button className="quiet-button">Sign out</button></form>
    </section></main>;
  }

  return <main className="module-shell">
    <div className="module-header">
      <Link className="module-brand" href="/os"><img src="/brand/palma-wordmark.svg" alt="Palma" /> <span>CAPABILITY MAP</span></Link>
      <div className="module-header-actions"><Link className="module-secondary" href="/os">Back to PALMA OS</Link><form action={signOut}><button className="module-secondary">Sign out</button></form></div>
    </div>
    <section className="module-hero">
      <p className="eyebrow">PALMA / MASTER CAPABILITY MAP</p>
      <h1>One platform.<br />A complete enterprise capability system.</h1>
      <p>This catalogue defines the intended scope and accountable owner of PALMA capabilities. It is an architecture register, not a claim that every listed feature is implemented or production-ready.</p>
    </section>
    <section className="module-kpis" aria-label="Capability catalogue summary">
      <div><small>Shared services</small><b>{catalogue.sharedServices.length}</b><span>Reusable platform capabilities</span></div>
      <div><small>Business domains</small><b>{catalogue.businessCapabilities.length}</b><span>Owned operational capabilities</span></div>
      <div><small>Experiences</small><b>{catalogue.experiences.length}</b><span>External and internal portals</span></div>
      <div><small>Industry packs</small><b>{catalogue.industryPacks.length}</b><span>Composable industry solutions</span></div>
    </section>
    <CapabilityGroup title="Shared platform services" description="Common services used by multiple PALMA applications; each has one accountable owner." entries={catalogue.sharedServices} />
    <CapabilityGroup title="Business capabilities" description="Domain capabilities remain inside their owning business application." entries={catalogue.businessCapabilities} />
    <CapabilityGroup title="Experience and ecosystem" description="Portals and developer experiences are scoped interfaces, not new legal entities or unrestricted workspaces." entries={catalogue.experiences} />
    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">COMPOSABLE SOLUTIONS</p><h2>Industry solution packs</h2><p>Industry packs assemble existing capabilities and apply domain-specific configuration. They do not fork core systems of record.</p></div></div>
      <div className="os-capability-grid">
        {catalogue.industryPacks.map((pack) => <article className="os-capability-card" key={pack.id}>
          <h3>{pack.name}</h3><p className="os-capability-owner">Composes existing domains:</p>
          <ul>{pack.composes.map((id) => <li key={id}>{moduleNames.get(id) ?? id}</li>)}</ul>
          <p className="os-capability-owner">Industry features</p><ul>{pack.features.map((feature) => <li key={feature}>{feature}</li>)}</ul>
        </article>)}
      </div>
    </section>
    <CapabilityGroup title="Cross-cutting requirements" description="Requirements that span divisions and must be implemented through shared contracts." entries={catalogue.futureCrossCutting.map((entry) => ({ ...entry, features: [] }))} />
    <section className="module-section"><div className="os-principles">
      <p><b>Scope is not delivery.</b> Every card is labelled scope-defined until implementation evidence is recorded.</p>
      <p><b>One accountable owner.</b> Cross-module consumers integrate through contracts; they do not take ownership of another module&apos;s data.</p>
      <p><b>Industry packs compose.</b> Industry-specific experiences are assembled from common services and business capabilities.</p>
      <p><b>Legal and tenant boundaries remain explicit.</b> A portal or integration never grants access across unrelated companies or legal entities.</p>
    </div></section>
    <footer className="fieldwork-footer"><span>PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.</span><span>MASTER CAPABILITY CATALOGUE · SCOPE ONLY</span></footer>
  </main>;
}
