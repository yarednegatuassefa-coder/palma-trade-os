import { createHash } from "node:crypto";
import { readFile, writeFile, mkdir } from "node:fs/promises";
import { dirname } from "node:path";

const ROOT = process.cwd();
const SOURCE_FILE = "data/regulatory/sources.json";
const STATE_FILE = "data/regulatory/monitor-state.json";
const INBOX_FILE = "data/regulatory/discoveries.json";
const KEYWORDS = /proclamation|regulation|directive|law|gazette|tax|customs|trade|labor|labour|investment|pension|vat|income|licen|agribusiness|ደንብ|አዋጅ|መመሪያ/i;
const MAX_LINKS_PER_SOURCE = 250;
const MAX_INBOX_ITEMS = 300;
const USER_AGENT = "Palma-RegulatoryMonitor/1.0 (+https://github.com/yarednegatuassefa-coder/palma-trade-os)";

const readJson = async (path, fallback) => {
  try { return JSON.parse(await readFile(path, "utf8")); }
  catch (error) { if (error.code === "ENOENT") return fallback; throw error; }
};
const sha256 = value => createHash("sha256").update(value).digest("hex");
const decode = value => value
  .replaceAll("&amp;", "&").replaceAll("&quot;", '"')
  .replaceAll("&#39;", "'").replaceAll("&lt;", "<")
  .replaceAll("&gt;", ">").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
  .replace(/&#x([\da-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)));

export function extractPublicationLinks(html, pageUrl, source) {
  const base = new URL(pageUrl);
  const links = [];
  const anchorPattern = /<a\b([^>]*?)href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))([^>]*)>([\s\S]*?)<\/a>/gi;
  for (const match of html.matchAll(anchorPattern)) {
    const href = decode(match[2] ?? match[3] ?? match[4] ?? "").trim();
    const title = decode((match[6] ?? "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim());
    if (!href || href.startsWith("#") || /^(javascript:|mailto:|tel:)/i.test(href)) continue;
    let url;
    try { url = new URL(href, base); } catch { continue; }
    if (url.protocol !== "https:" || !source.allowedHosts.includes(url.hostname)) continue;
    if (!KEYWORDS.test(title + " " + url.pathname + " " + url.search)) continue;
    url.hash = "";
    links.push({
      url: url.toString(),
      title: title || url.pathname.split("/").filter(Boolean).at(-1) || url.hostname,
      sourceId: source.id,
      sourceName: source.name,
      jurisdiction: source.jurisdiction,
      topics: source.topics,
      discoveredFrom: pageUrl,
    });
    if (links.length >= MAX_LINKS_PER_SOURCE) break;
  }
  return [...new Map(links.map(item => [item.url, item])).values()];
}

async function fetchSource(source, prior = {}) {
  const headers = { "user-agent": USER_AGENT, accept: "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.5" };
  if (prior.etag) headers["if-none-match"] = prior.etag;
  if (prior.lastModified) headers["if-modified-since"] = prior.lastModified;
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 25000);
  try {
    const response = await fetch(source.url, { headers, signal: controller.signal, redirect: "follow" });
    const checkedAt = new Date().toISOString();
    if (response.status === 304) {
      return { status: "healthy", checkedAt, httpStatus: 304, etag: prior.etag ?? null, lastModified: prior.lastModified ?? null, links: null };
    }
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const contentType = response.headers.get("content-type") ?? "";
    if (!/html|xml|text\//i.test(contentType)) throw new Error(`Unexpected content type: ${contentType}`);
    const body = await response.text();
    return {
      status: "healthy", checkedAt, httpStatus: response.status,
      etag: response.headers.get("etag"), lastModified: response.headers.get("last-modified"),
      contentHash: sha256(body), links: extractPublicationLinks(body, response.url || source.url, source),
    };
  } finally {
    clearTimeout(timeout);
  }
}

async function main() {
  const sources = await readJson(SOURCE_FILE, []);
  const priorState = await readJson(STATE_FILE, { sources: {}, seenUrls: {}, lastRunAt: null });
  const previousInbox = await readJson(INBOX_FILE, { generatedAt: null, items: [], sourceHealth: [] });
  const firstRun = !priorState.lastRunAt;
  const nextState = { ...priorState, sources: { ...priorState.sources }, seenUrls: { ...priorState.seenUrls } };
  const health = [];
  const discoveries = [];
  const newlySeen = [];
  const now = new Date().toISOString();

  for (const source of sources.filter(item => item.enabled !== false)) {
    const previous = priorState.sources[source.id] ?? {};
    try {
      const result = await fetchSource(source, previous);
      const entry = {
        sourceId: source.id, name: source.name, url: source.url,
        jurisdiction: source.jurisdiction, checkedAt: result.checkedAt,
        status: result.status, httpStatus: result.httpStatus ?? null,
        etag: result.etag ?? previous.etag ?? null,
        lastModified: result.lastModified ?? previous.lastModified ?? null,
        contentHash: result.contentHash ?? previous.contentHash ?? null,
        lastError: null,
      };
      if (result.links) {
        for (const link of result.links) {
          const existing = nextState.seenUrls[link.url];
          if (!existing) {
            const candidate = { ...link, firstSeenAt: now, lastSeenAt: now, status: "discovered_unreviewed" };
            nextState.seenUrls[link.url] = candidate;
            newlySeen.push(candidate);
          } else {
            nextState.seenUrls[link.url] = { ...existing, lastSeenAt: now };
          }
        }
      }
      nextState.sources[source.id] = entry;
      health.push(entry);
    } catch (error) {
      const entry = {
        sourceId: source.id, name: source.name, url: source.url,
        jurisdiction: source.jurisdiction, checkedAt: now, status: "error",
        httpStatus: null, etag: previous.etag ?? null,
        lastModified: previous.lastModified ?? null,
        contentHash: previous.contentHash ?? null,
        lastError: String(error?.message ?? error).slice(0, 300),
      };
      nextState.sources[source.id] = entry;
      health.push(entry);
    }
    await new Promise(resolve => setTimeout(resolve, 900));
  }

  const ordered = newlySeen.sort((a, b) => a.url.localeCompare(b.url));
  const eventItems = firstRun ? [] : ordered;
  const items = [...eventItems, ...(previousInbox.items ?? [])].slice(0, MAX_INBOX_ITEMS);
  const inbox = {
    generatedAt: now,
    monitorMode: firstRun ? "baseline" : "scheduled_discovery",
    note: "Discovery candidates only. Publication, enactment, commencement, applicability and legal effect require source and clause review.",
    newCandidatesThisRun: eventItems.length,
    sourceHealth: health,
    items,
  };

  nextState.lastRunAt = now;
  nextState.lastRunMode = firstRun ? "baseline" : "scheduled_discovery";
  nextState.sourceCount = sources.length;
  nextState.healthySourceCount = health.filter(item => item.status === "healthy").length;
  nextState.errorSourceCount = health.filter(item => item.status !== "healthy").length;

  await mkdir(dirname(STATE_FILE), { recursive: true });
  await writeFile(STATE_FILE, JSON.stringify(nextState, null, 2) + "\n");
  await writeFile(INBOX_FILE, JSON.stringify(inbox, null, 2) + "\n");

  const summary = [
    `Regulatory source monitor: ${health.filter(item => item.status === "healthy").length}/${health.length} sources healthy`,
    `New publication candidates: ${eventItems.length}`,
    ...health.filter(item => item.status !== "healthy").map(item => `SOURCE ERROR: ${item.name}: ${item.lastError}`),
    ...eventItems.slice(0, 20).map(item => `NEW: ${item.title} — ${item.url}`),
  ].join("\n");
  console.log(summary);
  if (process.env.GITHUB_STEP_SUMMARY) {
    await writeFile(process.env.GITHUB_STEP_SUMMARY, summary + "\n");
  }
}

if (import.meta.url === new URL(process.argv[1], "file:").href) {
  main().catch(error => { console.error(error); process.exitCode = 1; });
}
