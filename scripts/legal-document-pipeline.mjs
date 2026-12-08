import { createHash } from "node:crypto";
import { readFile, writeFile, mkdir, mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { extractClauses, compareLegalVersions, buildImpactProposal } from "../src/lib/regulatory/intelligence.mjs";
import { classifyDocument, stableDocumentKey, stripHtmlToText } from "../src/lib/regulatory/extraction.mjs";

const execFileAsync = promisify(execFile);
const MAX_BYTES = 18 * 1024 * 1024;
const MAX_DOCS_PER_RUN = 4;
const readJson = async (path, fallback) => {
  try { return JSON.parse(await readFile(path, "utf8")); }
  catch (error) { if (error.code === "ENOENT") return fallback; throw error; }
};
const sha = value => createHash("sha256").update(value).digest("hex");

async function pdfToText(bytes) {
  const directory = await mkdtemp(join(tmpdir(), "palma-reg-"));
  const input = join(directory, "source.pdf");
  try {
    await writeFile(input, bytes);
    const { stdout } = await execFileAsync("pdftotext", ["-layout", "-enc", "UTF-8", input, "-"], {
      maxBuffer: 20 * 1024 * 1024, timeout: 45000,
    });
    return stdout;
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
}

async function fetchOfficialDocument(item, source) {
  const url = new URL(item.url);
  if (url.protocol !== "https:" || !source.allowedHosts.includes(url.hostname)) {
    throw new Error("Document URL is not on an allowlisted official HTTPS host");
  }
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 30000);
  try {
    const response = await fetch(item.url, {
      redirect: "follow", signal: controller.signal,
      headers: { "user-agent": "Palma-RegulatoryDocumentExtractor/1.0", accept: "application/pdf,text/html,application/xhtml+xml,text/plain,*/*;q=0.5" },
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const finalUrl = new URL(response.url || item.url);
    if (finalUrl.protocol !== "https:" || !source.allowedHosts.includes(finalUrl.hostname)) {
      throw new Error("Document redirected outside the allowlisted official host");
    }
    const declared = Number(response.headers.get("content-length") || 0);
    if (declared > MAX_BYTES) throw new Error("Document exceeds 18 MB extraction limit");
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.byteLength > MAX_BYTES) throw new Error("Document exceeds 18 MB extraction limit");
    const kind = classifyDocument(response.headers.get("content-type") ?? "", bytes);
    let text = "";
    let extractionStatus = "extracted";
    if (kind === "pdf") {
      text = await pdfToText(bytes);
      if (text.replace(/\s/g, "").length < 80) extractionStatus = "ocr_required";
    } else if (kind === "html") {
      text = stripHtmlToText(new TextDecoder("utf-8").decode(bytes));
    } else extractionStatus = "unsupported_format";
    return {
      text, kind, extractionStatus, contentType: response.headers.get("content-type") ?? "unknown",
      contentHash: sha(bytes), byteLength: bytes.byteLength, finalUrl: finalUrl.toString(),
    };
  } finally {
    clearTimeout(timeout);
  }
}

async function main() {
  const monitorState = await readJson("data/regulatory/monitor-state.json", { seenUrls: {} });
  const sources = await readJson("data/regulatory/sources.json", []);
  const state = await readJson("data/regulatory/extraction-state.json", { documents: {} });
  const proposals = await readJson("data/regulatory/impact-proposals.json", { generatedAt: null, items: [] });
  const sourceById = new Map(sources.map(source => [source.id, source]));
  const candidates = Object.values(monitorState.seenUrls ?? {})
    .filter(item => item.documentContentHash && state.documents[item.url]?.contentHash !== item.documentContentHash)
    .slice(0, MAX_DOCS_PER_RUN);
  const generated = [];
  for (const item of candidates) {
    const source = sourceById.get(item.sourceId);
    if (!source) continue;
    const key = stableDocumentKey(item.url);
    try {
      const result = await fetchOfficialDocument(item, source);
      const previous = state.documents[item.url];
      if (previous?.contentHash === result.contentHash) continue;
      const documentId = `${item.sourceId}-${key}`;
      const clauses = result.text ? extractClauses(result.text, {
        documentId, language: /[\u1200-\u137F]/.test(result.text) ? "amharic_or_geez" : "undetermined",
      }) : [];
      const oldArtifact = previous?.artifactPath
        ? await readJson(previous.artifactPath, null) : null;
      const changes = oldArtifact?.clauses?.length
        ? compareLegalVersions(oldArtifact.clauses, clauses) : [];
      const artifactPath = `data/regulatory/documents/${key}-${result.contentHash.slice(0, 12)}.json`;
      const artifact = {
        documentId, title: item.title, sourceId: item.sourceId,
        sourceName: item.sourceName, sourceUrl: item.url,
        finalUrl: result.finalUrl, jurisdiction: item.jurisdiction,
        topics: item.topics ?? [], retrievedAt: new Date().toISOString(),
        contentType: result.contentType, format: result.kind,
        contentHash: result.contentHash, extractionStatus: result.extractionStatus,
        textLength: result.text.length, clauses,
        extractedText: result.text.slice(0, 150000),
      };
      await mkdir(dirname(artifactPath), { recursive: true });
      await writeFile(artifactPath, JSON.stringify(artifact, null, 2) + "\n");
      let proposal = null;
      if (changes.length > 0) {
        proposal = buildImpactProposal({
          documentId, sourceUrl: item.url, jurisdiction: item.jurisdiction,
          topics: item.topics, changes, extractedTextHash: result.contentHash,
        });
        proposal.previousArtifactPath = previous.artifactPath;
        proposal.currentArtifactPath = artifactPath;
        proposal.title = item.title;
        proposal.sourceName = item.sourceName;
      }
      state.documents[item.url] = {
        contentHash: result.contentHash, artifactPath, checkedAt: new Date().toISOString(),
        extractionStatus: result.extractionStatus, clauseCount: clauses.length,
      };
      generated.push({
        url: item.url, title: item.title, extractionStatus: result.extractionStatus,
        clauseCount: clauses.length, changedClauseCount: changes.length,
        proposalId: proposal?.proposalId ?? null,
      });
      if (proposal) proposals.items.unshift(proposal);
    } catch (error) {
      generated.push({ url: item.url, title: item.title, extractionStatus: "failed", error: String(error?.message ?? error).slice(0, 250) });
    }
  }
  proposals.generatedAt = new Date().toISOString();
  proposals.items = proposals.items.slice(0, 200);
  await writeFile("data/regulatory/extraction-state.json", JSON.stringify(state, null, 2) + "\n");
  await writeFile("data/regulatory/impact-proposals.json", JSON.stringify(proposals, null, 2) + "\n");
  const summary = [
    `Legal documents processed: ${generated.length}`,
    ...generated.map(item => `${item.extractionStatus}: ${item.title} — ${item.clauseCount ?? 0} clauses; ${item.changedClauseCount ?? 0} changed${item.error ? `; ${item.error}` : ""}`),
    "AI interpretation is not invoked by this worker. Proposals remain inactive pending qualified legal review.",
  ].join("\n");
  console.log(summary);
  if (process.env.GITHUB_STEP_SUMMARY) await writeFile(process.env.GITHUB_STEP_SUMMARY, summary + "\n", { flag: "a" });
}

if (process.argv[1] && import.meta.url === new URL(process.argv[1], "file:").href) {
  main().catch(error => { console.error(error); process.exitCode = 1; });
}
