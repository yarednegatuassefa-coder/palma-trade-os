import test from "node:test";
import assert from "node:assert/strict";
import { extractClauses, compareLegalVersions, buildImpactProposal } from "./intelligence.mjs";

test("extracts numbered legal clauses and stable hashes", () => {
  const clauses = extractClauses("PREAMBLE\nArticle 1. Scope\nThis law applies.\nArticle 2. Tax\nTax is due.", { documentId: "law-1", language: "en" });
  assert.equal(clauses.length, 3);
  assert.equal(clauses[1].clauseNumber, "1");
  assert.equal(clauses[2].heading, "Tax");
  assert.equal(clauses[2].contentHash.length, 64);
});

test("detects added, amended and removed clauses", () => {
  const oldVersion = extractClauses("Article 1. Scope\nOld text.\nArticle 2. Tax\nTax text.", { documentId: "old" });
  const newVersion = extractClauses("Article 1. Scope\nNew text.\nArticle 3. Penalty\nPenalty text.", { documentId: "new" });
  const changes = compareLegalVersions(oldVersion, newVersion);
  assert.deepEqual(changes.map(item => item.changeType).sort(), ["added", "amended", "removed"]);
});

test("builds non-activatable, module-mapped impact proposal", () => {
  const clauses = extractClauses("Article 4. VAT\nA VAT registration requirement is changed.", { documentId: "law-new" });
  const old = extractClauses("Article 4. VAT\nPrevious VAT registration requirement.", { documentId: "law-old" });
  const changes = compareLegalVersions(old, clauses);
  const proposal = buildImpactProposal({
    documentId: "law-new", sourceUrl: "https://justice.gov.et/law/1",
    jurisdiction: "ET-FED", topics: ["vat"], changes,
  });
  assert.equal(proposal.status, "needs_legal_review");
  assert.equal(proposal.activationAllowed, false);
  assert.ok(proposal.affectedModules.includes("tax"));
  assert.ok(proposal.affectedModules.includes("sales"));
});

test("rejects documents without official HTTPS source", () => {
  assert.throws(() => buildImpactProposal({ documentId: "x", sourceUrl: "http://example.com", jurisdiction: "ET-FED", changes: [{ clauseNumber: "1", changeType: "added" }] }));
});
