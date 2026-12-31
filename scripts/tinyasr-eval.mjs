#!/usr/bin/env node
import { readFile } from "node:fs/promises";

function normalize(value) {
  if (typeof value !== "string") throw new TypeError("transcript values must be strings");
  return value.normalize("NFC").toLocaleLowerCase()
    .replace(/[^\p{L}\p{N}\s']/gu, " ").replace(/\s+/gu, " ").trim();
}
function editDistance(reference, hypothesis) {
  const previous = Array.from({ length: hypothesis.length + 1 }, (_, i) => i);
  for (let i = 1; i <= reference.length; i += 1) {
    let diagonal = previous[0]; previous[0] = i;
    for (let j = 1; j <= hypothesis.length; j += 1) {
      const above = previous[j], cost = reference[i - 1] === hypothesis[j - 1] ? 0 : 1;
      previous[j] = Math.min(previous[j] + 1, previous[j - 1] + 1, diagonal + cost);
      diagonal = above;
    }
  }
  return previous[hypothesis.length];
}
function score(reference, hypothesis) {
  const ref = normalize(reference), hyp = normalize(hypothesis);
  const rw = ref.split(" ").filter(Boolean), hw = hyp.split(" ").filter(Boolean);
  const rc = [...ref.replace(/\s/gu, "")], hc = [...hyp.replace(/\s/gu, "")];
  return { referenceWords: rw.length, wordErrors: editDistance(rw, hw),
    referenceCharacters: rc.length, characterErrors: editDistance(rc, hc) };
}
export function evaluatePairs(rows) {
  if (!Array.isArray(rows) || rows.length === 0) throw new Error("evaluation_rows_required");
  const groups = new Map();
  for (const [index, row] of rows.entries()) {
    if (!row || typeof row.language !== "string" || !row.language.trim() ||
        typeof row.reference !== "string" || typeof row.hypothesis !== "string")
      throw new Error("invalid_evaluation_row_" + index);
    const m = score(row.reference, row.hypothesis);
    const g = groups.get(row.language) ?? { samples: 0, referenceWords: 0, wordErrors: 0, referenceCharacters: 0, characterErrors: 0 };
    g.samples++; g.referenceWords += m.referenceWords; g.wordErrors += m.wordErrors;
    g.referenceCharacters += m.referenceCharacters; g.characterErrors += m.characterErrors;
    groups.set(row.language, g);
  }
  return Object.fromEntries([...groups.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([language, g]) =>
    [language, { ...g, wer: g.referenceWords ? g.wordErrors / g.referenceWords : null,
      cer: g.referenceCharacters ? g.characterErrors / g.referenceCharacters : null }]));
}
async function main() {
  const path = process.argv[2];
  if (!path) { process.stderr.write("Usage: node scripts/tinyasr-eval.mjs <paired-transcripts.jsonl>\n"); process.exitCode = 2; return; }
  const raw = await readFile(path, "utf8");
  const rows = raw.split(/\r?\n/u).filter(line => line.trim()).map((line, i) => {
    try { return JSON.parse(line); } catch { throw new Error("invalid_jsonl_line_" + (i + 1)); }
  });
  process.stdout.write(JSON.stringify({ schemaVersion: 1, metrics: evaluatePairs(rows) }, null, 2) + "\n");
}
if (process.argv[1] && import.meta.url === new URL("file://" + process.argv[1]).href)
  main().catch(error => { process.stderr.write((error?.message || "evaluation_failed") + "\n"); process.exitCode = 1; });
