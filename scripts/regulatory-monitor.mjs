import { createHash } from "node:crypto";
import { readFile, writeFile, mkdir } from "node:fs/promises";
import { dirname } from "node:path";

const SOURCE_FILE = "data/regulatory/sources.json";
const STATE_FILE = "data/regulatory/monitor-state.json";
const INBOX_FILE = "data/regulatory/discoveries.json";
const KEYWORDS = /proclamation|regulation|directive|law|gazette|tax|customs|trade|labor|labour|investment|pension|vat|income|licen|agribusiness|oromia|addis|ደንብ|አዋጅ|መመሪያ/i;
const MAX_LINKS_PER_SOURCE = 250;
const MAX_DOCUMENT_CHECKS_PER_RUN = 30;
const MAX_DOCUMENT_BYTES = 12 * 1024 * 1024;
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

async function fetchPublication(item, source, previous) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 30000);
  const headers = { "user-agent": USER_AGENT, accept: "application/pdf,text/html,application/octet-stream,*/*;q=0.5" };
  if (previous?.documentEtag) headers["if-none-match"] = previous.documentEtag;
  if (previous?.documentLastModified) headers["if-modified-since"] = previous.documentLastModified;
  try {
    const response = await fetch(item.url, { headers, signal: controller.signal, redirect: "follow" });
    const checkedAt = new Date().toISOString();
    if (response.status === 304) return { checkedAt, unchanged: true };
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const finalUrl = new URL(response.url || item.url);
    if (!source.allowedHosts.includes(finalUrl.hostname)) throw new Error("Redirected outside the source's allowed official hosts");
    const declaredSize = Number(response.headers.get("content-length") || 0);
    if (declaredSize > MAX_DOCUMENT_BYTES) throw new Error("Document exceeds 12 MB monitor limit");
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.byteLength > MAX_DOCUMENT_BYTES) throw new Error("Document exceeds 12 MB monitor limit");
    return {
      checkedAt, unchanged: false, contentHash: sha256(bytes),
      contentType: response.headers.get("content-type") ?? "unknown",
      documentEtag: response.headers.get("etag"),
      documentLastModified: response.headers.get("last-modified"),
      documentBytes: bytes.byteLength,
      finalUrl: finalUrl.toString(),
    };
  } finally {
    clearTimeout(timeout);
  }
}

async function main() {
  const sources = await readJson(SOURCE_FILE, []);
  const priorState = await readJson(STATE_FILE, { sources: {}, seenUrls: {}, lastRunAt: null, documentPollCursor: 0 });
  const previousInbox = await readJson(INBOX_FILE, { generatedAt: null, items: [], sourceHealth: [] });
  const firstRun = !priorState.lastRunAt;
  const nextState = { ...priorState, sources: { ...priorState.sources }, seenUrls: { ...priorState.seenUrls } };
  const sourceById = new Map(sources.map(source => [source.id, source]));
  const health = [];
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
            nextState.seenUrls[link.url] = {
              ...link, firstSeenAt: now, lastSeenAt: now,
              status: "discovered_unreviewed", documentCheckedAt: null,
              documentContentHash: null,
            };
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
    await new Promise(resolve => setTimeout(resolve, 700));
  }

  const allItems = Object.values(nextState.seenUrls);
  const cursor = allItems.length ? (priorState.documentPollCursor ?? 0) % allItems.length : 0;
  const batch = [...allItems.slice(cursor), ...allItems.slice(0, cursor)].slice(0, MAX_DOCUMENT_CHECKS_PER_RUN);
  const firstRunEvents = [];
  for (const item of batch) {
    const source = sourceById.get(item.sourceId);
    if (!source) continue;
    const prior = priorState.seenUrls[item.url] ?? item;
    try {
      const result = await fetchPublication(item, source, prior);
      if (!result.unchanged) {
        const changed = Boolean(prior.documentContentHash && prior.documentContentHash !== result.contentHash);
        const updated = {
          ...item,
          documentCheckedAt: result.checkedAt,
          documentContentHash: result.contentHash,
          documentContentType: result.contentType,
          documentBytes: result.documentBytes,
          documentEtag: result.documentEtag,
          documentLastModified: result.documentLastModified,
          finalUrl: result.finalUrl,
          status: changed ? "document_changed_unreviewed" : item.status,
        };
        nextState.seenUrls[item.url] = updated;
        if (changed) firstRunEvents.push({
          ...updated, changeType: "official_document_content_changed",
          previousContentHash: prior.documentContentHash,
        });
        else if (!prior.documentCheckedAt && !firstRun && item.firstSeenAt) firstRunEvents.push({
          ...updated, changeType: "new_official_publication_candidate",
        });
      } else {
        nextState.seenUrls[item.url] = { ...item, documentCheckedAt: result.checkedAt };
      }
    } catch (error) {
      nextState.seenUrls[item.url] = {
        ...item, documentCheckedAt: new Date().toISOString(),
        documentCheckError: String(error?.message ?? error).slice(0, 200),
      };
    }
    await new Promise(resolve => setTimeout(resolve, 350));
  }
  nextState.documentPollCursor = allItems.length ? (cursor + batch.length) % allItems.length : 0;

  const newLinkEvents = [];
  if (!firstRun) {
    for (const item of allItems) {
      const old = priorState.seenUrls[item.url];
      if (!old) newLinkEvents.push({ ...item, changeType: "new_official_publication_candidate" });
    }
  }
  const baselineEvents = firstRun ? allItems.map(item => ({ ...item, changeType: "baseline_existing_publication" })) : [];
  const newEvents = [...baselineEvents, ...newLinkEvents, ...firstRunEvents];
  const existingUrls = new Set((previousInbox.items ?? []).map(item => item.url + "|" + (item.changeType ?? "")));
  const distinctEvents = [...new Map(newEvents.filter(item => !existingUrls.has(item.url + "|" + item.changeType)).map(item => [item.url + "|" + item.changeType, item])).values()];
  const items = [...distinctEvents, ...(previousInbox.items ?? [])].slice(0, MAX_INBOX_ITEMS);
  const inbox = {
    generatedAt: now,
    monitorMode: firstRun ? "baseline" : "scheduled_discovery",
    note: "Discovery candidates only. Publication, enactment, commencement, applicability and legal effect require source and clause review.",
    newCandidatesThisRun: firstRun ? 0 : distinctEvents.length,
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
    `New publication/change candidates: ${inbox.newCandidatesThisRun}`,
    `Documents checked this run: ${batch.length}`,
    ...health.filter(item => item.status !== "healthy").map(item => `SOURCE ERROR: ${item.name}: ${item.lastError}`),
    ...distinctEvents.slice(0, 25).map(item => `NEW: ${item.title} — ${item.url}`),
  ].join("\n");
  console.log(summary);
  if (process.env.GITHUB_STEP_SUMMARY) await writeFile(process.env.GITHUB_STEP_SUMMARY, summary + "\n");
}

if (process.argv[1] && import.meta.url === new URL(process.argv[1], "file:").href) {
  main().catch(error => { console.error(error); process.exitCode = 1; });
}
