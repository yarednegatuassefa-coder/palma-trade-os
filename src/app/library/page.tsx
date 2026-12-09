import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "../../lib/supabase/server";

export const dynamic = "force-dynamic";

type SearchParams = Promise<{ q?: string; type?: string; division?: string }>;
type Template = {
  id: string;
  company_id: string;
  slug: string;
  title: string;
  description: string;
  artifact_type: string;
  division: string;
  current_version: number;
  updated_at: string;
};
type TemplateVersion = {
  id: string;
  template_id: string;
  version: number;
  purpose: string;
  content_text: string;
  prerequisites: string[];
  inputs: string[];
  outputs: string[];
  created_at: string;
};

const TYPE_LABELS: Record<string, string> = {
  checklist: "Checklist",
  interview_guide: "Interview guide",
  analysis_template: "Analysis template",
  workflow_brief: "Workflow brief",
};
const formatDate = (value: string) =>
  new Intl.DateTimeFormat("en-ET", { dateStyle: "medium", timeZone: "Africa/Addis_Ababa" }).format(new Date(value));

export default async function ArtifactLibraryPage({ searchParams }: { searchParams: SearchParams }) {
  const params = await searchParams;
  const query = (params.q || "").trim().slice(0, 100);
  const selectedType = params.type || "";
  const selectedDivision = params.division || "";
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const { data: memberships, error: membershipError } = await supabase
    .from("company_memberships").select("company_id").eq("user_id", user.id).eq("active", true);
  if (membershipError || !memberships?.length) {
    return <main className="module-shell"><header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /> / LIBRARY</Link></header><section className="module-section"><h1>Company access unavailable</h1><p className="module-muted">An active company membership is required to access the artifact library.</p><Link className="module-inline" href="/">Return to workspace</Link></section></main>;
  }

  const companyIds = [...new Set(memberships.map(item => item.company_id))];
  const { data: templates, error: templateError } = await supabase
    .from("artifact_templates")
    .select("id,company_id,slug,title,description,artifact_type,division,current_version,updated_at")
    .in("company_id", companyIds)
    .eq("visibility", "company")
    .eq("status", "published")
    .order("updated_at", { ascending: false });

  const templateRows = (templates || []) as Template[];
  const templateIds = templateRows.map(item => item.id);
  let versions: TemplateVersion[] = [];
  let versionError: string | null = null;
  if (templateIds.length) {
    const result = await supabase.from("artifact_template_versions")
      .select("id,template_id,version,purpose,content_text,prerequisites,inputs,outputs,created_at")
      .in("template_id", templateIds)
      .eq("review_status", "approved");
    if (result.error) versionError = result.error.message;
    else versions = (result.data || []) as TemplateVersion[];
  }

  const migrationMissing = Boolean(templateError && /artifact_templates|schema cache|does not exist|could not find/i.test(templateError.message));
  const loadError = templateError?.message || versionError;
  const approved = templateRows.filter(template => {
    const version = versions.find(item => item.template_id === template.id && item.version === template.current_version);
    if (!version) return false;
    const haystack = [template.title, template.description, template.division, template.artifact_type, version.purpose].join(" ").toLowerCase();
    return (!query || haystack.includes(query.toLowerCase()))
      && (!selectedType || template.artifact_type === selectedType)
      && (!selectedDivision || template.division === selectedDivision);
  });
  const divisions = [...new Set(templateRows.map(item => item.division))].sort();
  const typeCount = templateRows.length;
  const versionByTemplate = new Map(versions.map(item => [item.template_id + ":" + item.version, item]));

  return (
    <main className="module-shell library-shell">
      <header className="module-header">
        <Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span>/ ARTIFACT LIBRARY</span></Link>
        <nav className="module-header-actions" aria-label="Workspace navigation">
          <Link href="/">Trade Control Tower</Link>
          <Link href="/procurement">Procurement</Link>
          <Link href="/accounting">Accounting</Link>
        </nav>
      </header>

      <section className="module-hero library-hero">
        <p className="eyebrow">PALMA / REUSABLE BUSINESS KNOWLEDGE</p>
        <h1>Find a proven starting point.</h1>
        <p>Browse reviewed company templates, inspect their intended use and source version, and reuse them as controlled working material. This catalogue is private to your active company memberships.</p>
      </section>

      <section className="module-kpis library-kpis" aria-label="Library summary">
        <div><small>Published templates</small><b>{typeCount}</b></div>
        <div><small>Matching results</small><b>{loadError ? "—" : approved.length}</b></div>
        <div><small>Company access</small><b>Private</b></div>
        <div><small>Public sharing</small><b>Off</b></div>
      </section>

      <section className="module-section library-filters">
        <div className="module-section-head"><div><p className="eyebrow">DISCOVER</p><h2>Artifact catalogue</h2><p>Search titles, descriptions, divisions and intended uses. Only published templates with an approved current version appear.</p></div></div>
        <form method="get" action="/library" className="library-filter-form">
          <label className="library-search">Search the library<input name="q" type="search" maxLength={100} defaultValue={query} placeholder="e.g. supplier, landed cost, retailer demand" /></label>
          <label>Artifact type<select name="type" defaultValue={selectedType}><option value="">All types</option>{Object.entries(TYPE_LABELS).map(([value,label]) => <option key={value} value={value}>{label}</option>)}</select></label>
          <label>Division<select name="division" defaultValue={selectedDivision}><option value="">All divisions</option>{divisions.map(value => <option key={value} value={value}>{value}</option>)}</select></label>
          <div className="library-filter-actions"><button type="submit">Apply filters</button><Link href="/library">Clear</Link></div>
        </form>
      </section>

      {loadError ? (
        <section className="module-section library-empty" role="alert">
          <h2>{migrationMissing ? "Library database migration pending" : "Catalogue could not be loaded"}</h2>
          <p>{migrationMissing ? "The library interface is ready, but its database migration has not yet been applied to this environment. No fallback or public data source is used." : "Palma could not retrieve the approved company templates. The page has not substituted sample or fabricated records."}</p>
          <p className="module-muted">Technical detail: {loadError}</p>
        </section>
      ) : approved.length === 0 ? (
        <section className="module-section library-empty">
          <div className="library-empty-mark">P</div>
          <h2>{typeCount === 0 ? "Your company library is ready for its first approved templates." : "No templates match these filters."}</h2>
          <p>{typeCount === 0 ? "The initial catalogue schema includes neutral evidence-capture templates. If none are visible, confirm the migration was applied to this environment and that your account has active company membership." : "Clear the filters or try another search. Draft and unreviewed material is intentionally excluded."}</p>
          {typeCount > 0 && <Link href="/library">Clear filters</Link>}
        </section>
      ) : (
        <section className="library-grid" aria-label="Published templates">
          {approved.map(template => {
            const version = versionByTemplate.get(template.id + ":" + template.current_version);
            if (!version) return null;
            return (
              <article className="library-card" key={template.id}>
                <div className="library-card-top"><span className="library-type">{TYPE_LABELS[template.artifact_type] || template.artifact_type}</span><span className="library-version">v{template.current_version}</span></div>
                <p className="library-division">{template.division}</p>
                <h2>{template.title}</h2>
                <p className="library-description">{template.description}</p>
                <div className="library-card-meta"><span>Updated {formatDate(template.updated_at)}</span><span>Approved version</span></div>
                <details className="library-preview">
                  <summary>Preview template</summary>
                  <div className="library-preview-body">
                    <h3>Purpose</h3><p>{version.purpose}</p>
                    <h3>Prerequisites</h3><ul>{version.prerequisites.map((item,index)=><li key={index}>{item}</li>)}</ul>
                    <h3>Inputs</h3><ul>{version.inputs.map((item,index)=><li key={index}>{item}</li>)}</ul>
                    <h3>Expected outputs</h3><ul>{version.outputs.map((item,index)=><li key={index}>{item}</li>)}</ul>
                    <h3>Template content</h3><pre>{version.content_text}</pre>
                  </div>
                </details>
                <p className="library-card-foot">Read-only catalogue · Company-scoped</p>
              </article>
            );
          })}
        </section>
      )}

      <footer className="module-footer library-footer"><span>PALMA TRADE OS / ARTIFACT LIBRARY</span><span>Private by default · No public publishing · No executable imports</span></footer>
    </main>
  );
}
