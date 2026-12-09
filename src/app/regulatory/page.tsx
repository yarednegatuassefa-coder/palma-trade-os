import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "../../lib/supabase/server";
export const revalidate = 300;

type SourceHealth = {
  sourceId: string;
  name: string;
  url: string;
  jurisdiction: string;
  checkedAt: string;
  status: string;
  httpStatus: number | null;
  lastError: string | null;
};

type Discovery = {
  url: string;
  title: string;
  sourceName: string;
  sourceId: string;
  jurisdiction: string;
  topics: string[];
  firstSeenAt: string;
  lastSeenAt: string;
  status: string;
};

type Inbox = {
  generatedAt: string | null;
  monitorMode: string;
  note: string;
  newCandidatesThisRun: number;
  sourceHealth: SourceHealth[];
  items: Discovery[];
};

const inboxUrl = "https://raw.githubusercontent.com/yarednegatuassefa-coder/palma-trade-os/main/data/regulatory/discoveries.json";

async function loadInbox(): Promise<Inbox | null> {
  try {
    const response = await fetch(inboxUrl, { next: { revalidate: 300 } });
    if (!response.ok) return null;
    return await response.json() as Inbox;
  } catch {
    return null;
  }
}

function dateLabel(value: string | null | undefined) {
  if (!value) return "Not yet run";
  return new Intl.DateTimeFormat("en-ET", {
    dateStyle: "medium", timeStyle: "short", timeZone: "Africa/Addis_Ababa",
  }).format(new Date(value));
}

export default async function RegulatoryInboxPage() {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/login");
  const { data: memberships, error: membershipError } = await supabase
    .from("company_memberships").select("company_id")
    .eq("user_id", user.id).eq("active", true).limit(1);
  if (membershipError || !memberships?.length) redirect("/");

  const inbox = await loadInbox();
  const healthy = inbox?.sourceHealth.filter(source => source.status === "healthy").length ?? 0;
  const total = inbox?.sourceHealth.length ?? 0;

  return (
    <main style={{ maxWidth: 1120, margin: "0 auto", padding: "36px 22px 72px", color: "#17221d" }}>
      <header style={{ display: "flex", justifyContent: "space-between", gap: 20, flexWrap: "wrap", alignItems: "center", borderBottom: "1px solid #dce4df", paddingBottom: 22 }}>
        <div>
          <div style={{ display: "flex", alignItems: "center", gap: 14, marginBottom: 14 }}><img src="/brand/palma-wordmark.svg" alt="Palma" style={{ width: 170, height: "auto" }} /><span style={{ fontSize: 12, letterSpacing: 2, color: "#65756c", fontWeight: 700 }}>TRADE OS / INTELLIGENCE</span></div>
          <h1 style={{ fontSize: 34, lineHeight: 1.1, margin: "12px 0 8px" }}>Regulatory intelligence</h1>
          <p style={{ margin: 0, color: "#65756c" }}>Automatic discovery from official Ethiopian publication sources.</p>
        </div>
        <Link href="/" style={{ color: "#176b4b", fontWeight: 700 }}>← Back to Trade Control Tower</Link>
      </header>

      <section style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(190px,1fr))", gap: 12, margin: "24px 0" }}>
        {[
          ["Sources healthy", inbox ? `${healthy} / ${total}` : "Unavailable"],
          ["New candidates last run", String(inbox?.newCandidatesThisRun ?? 0)],
          ["Tracked publications", String(inbox?.items.length ?? 0)],
          ["Last monitor run", dateLabel(inbox?.generatedAt)],
        ].map(([label, value]) => (
          <div key={label} style={{ border: "1px solid #dce4df", borderRadius: 12, padding: 18, background: "#fbfdfb" }}>
            <div style={{ fontSize: 12, color: "#65756c", marginBottom: 9 }}>{label}</div>
            <strong style={{ fontSize: 23 }}>{value}</strong>
          </div>
        ))}
      </section>

      <section style={{ border: "1px solid #dce4df", borderRadius: 12, padding: 20, marginBottom: 22 }}>
        <h2 style={{ fontSize: 19, margin: "0 0 8px" }}>How to interpret this inbox</h2>
        <p style={{ color: "#52645a", lineHeight: 1.65, margin: 0 }}>
          A candidate means Palma found a potentially relevant official publication link. It does not prove that the document is enacted, in force, applicable to Palma, or correctly interpreted. Clause-level review is required before legal rules or calculations can change.
        </p>
        {inbox?.note && <p style={{ fontSize: 12, color: "#65756c", marginBottom: 0 }}>{inbox.note}</p>}
      </section>

      <section style={{ marginBottom: 28 }}>
        <h2 style={{ fontSize: 21 }}>Publication discovery inbox</h2>
        {!inbox ? (
          <p style={{ color: "#9a4a27" }}>The monitoring snapshot is currently unavailable. This is not evidence that no laws have changed.</p>
        ) : inbox.items.length === 0 ? (
          <p style={{ color: "#65756c" }}>No new candidates recorded yet. The first successful scheduled run establishes the baseline.</p>
        ) : (
          <div style={{ display: "grid", gap: 10 }}>
            {inbox.items.map(item => (
              <article key={item.url} style={{ border: "1px solid #dce4df", borderRadius: 12, padding: 17 }}>
                <div style={{ display: "flex", justifyContent: "space-between", gap: 12, flexWrap: "wrap" }}>
                  <strong>{item.title}</strong>
                  <span style={{ fontSize: 11, color: "#8a5b21", background: "#fff5df", borderRadius: 99, padding: "4px 9px" }}>Discovered · unreviewed</span>
                </div>
                <div style={{ color: "#65756c", fontSize: 12, margin: "8px 0" }}>{item.sourceName} · {item.jurisdiction} · First seen {dateLabel(item.firstSeenAt)}</div>
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginBottom: 10 }}>
                  {item.topics.map(topic => <span key={topic} style={{ fontSize: 11, border: "1px solid #dce4df", borderRadius: 99, padding: "3px 8px" }}>{topic}</span>)}
                </div>
                <a href={item.url} target="_blank" rel="noreferrer" style={{ color: "#176b4b", fontWeight: 700, fontSize: 13 }}>Open official publication source ↗</a>
              </article>
            ))}
          </div>
        )}
      </section>

      <section>
        <h2 style={{ fontSize: 21 }}>Source monitor health</h2>
        {!inbox?.sourceHealth.length ? <p style={{ color: "#65756c" }}>No successful monitor run recorded.</p> : (
          <div style={{ border: "1px solid #dce4df", borderRadius: 12, overflow: "hidden" }}>
            {inbox.sourceHealth.map((source, index) => (
              <div key={source.sourceId} style={{ padding: 14, borderBottom: index === inbox.sourceHealth.length - 1 ? 0 : "1px solid #e8eeea", display: "flex", justifyContent: "space-between", gap: 14, flexWrap: "wrap" }}>
                <div>
                  <a href={source.url} target="_blank" rel="noreferrer" style={{ color: "#176b4b", fontWeight: 700 }}>{source.name}</a>
                  <div style={{ fontSize: 12, color: "#65756c", marginTop: 4 }}>Last checked {dateLabel(source.checkedAt)}</div>
                  {source.lastError && <div style={{ color: "#a33e27", fontSize: 12, marginTop: 4 }}>{source.lastError}</div>}
                </div>
                <span style={{ color: source.status === "healthy" ? "#176b4b" : "#a33e27", fontWeight: 700, fontSize: 12 }}>{source.status.toUpperCase()}</span>
              </div>
            ))}
          </div>
        )}
      </section>
    </main>
  );
}
