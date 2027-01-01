import { createHash } from "node:crypto";

const MODULES = {
  tax: ["accounting", "tax", "filing-calendar", "sales"],
  vat: ["sales", "purchases", "tax", "filing-calendar"],
  customs: ["procurement", "inventory", "import-export", "tax"],
  trade: ["licensing", "sales", "procurement", "corporate"],
  company: ["corporate", "governance", "accounting"],
  employment: ["payroll", "employment", "accounting"],
  labor: ["payroll", "employment", "accounting"],
  pension: ["payroll", "employment", "filing-calendar"],
  investment: ["corporate", "investment", "tax"],
  beneficial: ["corporate", "governance", "filing-calendar"],
  agribusiness: ["inventory", "procurement", "licensing", "tax"],
  licensing: ["licensing", "filing-calendar"],
};

const hash = value => createHash("sha256").update(value).digest("hex");

export function normalizeLegalText(input) {
  if (typeof input !== "string") throw new TypeError("Legal text must be a string");
  return input
    .normalize("NFKC")
    .replace(/\r\n?/g, "\n")
    .replace(/[\u200B-\u200D\uFEFF]/g, "")
    .replace(/[ \t]+/g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export function extractClauses(input, { documentId, language = "unknown", page = null } = {}) {
  if (!documentId || typeof documentId !== "string") throw new TypeError("documentId is required");
  const text = normalizeLegalText(input);
  const lines = text.split("\n");
  const clauses = [];
  let current = null;
  let preamble = [];
  const startPattern = /^\s*(?:(?:article|art\.?|section|sec\.?|አንቀጽ)\s*[-.:#]?\s*([A-Za-z0-9-]+(?:\.[0-9]+)*)|((?:[0-9]{1,3})(?:\.[0-9]+){0,3})[.)]?\s+)(.*)$/i;

  const push = () => {
    if (!current) return;
    const body = current.body.join("\n").trim();
    if (body) clauses.push({
      id: documentId + ":" + current.number,
      documentId,
      clauseNumber: current.number,
      heading: current.heading,
      text: body,
      language,
      page,
      contentHash: hash(body),
    });
  };

  for (const line of lines) {
    const match = line.match(startPattern);
    if (match) {
      push();
      const number = match[1] ?? match[2].trim();
      current = {
        number,
        heading: (match[3] ?? "").replace(/^[.)]/, "").trim(),
        body: [],
      };
    } else if (current) {
      current.body.push(line);
    } else {
      preamble.push(line);
    }
  }
  push();

  if (clauses.length === 0 && text) {
    clauses.push({
      id: documentId + ":document",
      documentId,
      clauseNumber: "document",
      heading: "Full document",
      text,
      language,
      page,
      contentHash: hash(text),
    });
  } else if (preamble.join("\n").trim()) {
    const preambleText = preamble.join("\n").trim();
    clauses.unshift({
      id: documentId + ":preamble",
      documentId,
      clauseNumber: "preamble",
      heading: "Preamble",
      text: preambleText,
      language,
      page,
      contentHash: hash(preambleText),
    });
  }
  return clauses;
}

export function compareLegalVersions(previousClauses, currentClauses) {
  const previous = new Map(previousClauses.map(item => [item.clauseNumber, item]));
  const current = new Map(currentClauses.map(item => [item.clauseNumber, item]));
  const changes = [];
  for (const [number, clause] of current) {
    const old = previous.get(number);
    if (!old) changes.push({ clauseNumber: number, changeType: "added", previous: null, current: clause });
    else if (old.contentHash !== clause.contentHash) changes.push({
      clauseNumber: number, changeType: "amended", previous: old, current: clause,
    });
  }
  for (const [number, clause] of previous) {
    if (!current.has(number)) changes.push({
      clauseNumber: number, changeType: "removed", previous: clause, current: null,
    });
  }
  return changes.sort((a, b) => a.clauseNumber.localeCompare(b.clauseNumber, "en"));
}

export function mapLegalTopicsToModules(topics = [], text = "") {
  const corpus = [...topics, text].join(" ").toLowerCase();
  const matched = new Set();
  for (const [keyword, modules] of Object.entries(MODULES)) {
    if (corpus.includes(keyword)) modules.forEach(module => matched.add(module));
  }
  return [...matched].sort();
}

export function buildImpactProposal({
  documentId, sourceUrl, jurisdiction, publicationDate = null,
  effectiveDateCandidate = null, topics = [], changes = [], extractedTextHash,
}) {
  if (!documentId || !sourceUrl?.startsWith("https://") || !jurisdiction) {
    throw new Error("Document identity, HTTPS source and jurisdiction are required");
  }
  if (!Array.isArray(changes) || changes.length === 0) {
    throw new Error("At least one clause change is required");
  }
  const changedText = changes.map(change => [
    change.clauseNumber,
    change.changeType,
    change.current?.text ?? "",
    change.previous?.text ?? "",
  ].join(" ")).join("\n");
  const affectedModules = mapLegalTopicsToModules(topics, changedText);
  return {
    proposalId: "reg-" + hash(documentId + ":" + (extractedTextHash ?? changedText)).slice(0, 16),
    documentId,
    sourceUrl,
    jurisdiction,
    publicationDate,
    effectiveDateCandidate,
    extractedTextHash: extractedTextHash ?? hash(changedText),
    changeCount: changes.length,
    changes: changes.map(change => ({
      clauseNumber: change.clauseNumber,
      changeType: change.changeType,
      previousHash: change.previous?.contentHash ?? null,
      currentHash: change.current?.contentHash ?? null,
    })),
    affectedModules,
    status: "needs_legal_review",
    activationAllowed: false,
    generatedAt: new Date().toISOString(),
  };
}
