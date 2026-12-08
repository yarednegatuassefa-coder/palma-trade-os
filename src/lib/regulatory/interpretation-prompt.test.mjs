import test from "node:test";
import assert from "node:assert/strict";
import { buildLegalInterpretationRequest } from "./interpretation-prompt.mjs";

test("builds a source-bounded interpretation request that cannot activate rules", () => {
  const request = buildLegalInterpretationRequest({
    documentId: "law-1", title: "Tax regulation",
    sourceUrl: "https://justice.gov.et/law/1", jurisdiction: "ET-FED",
    clauses: [{ clauseNumber: "4", heading: "Returns", text: "A taxpayer shall submit a monthly return." }],
  }, ["4"]);
  assert.equal(request.activationAllowed, false);
  assert.match(request.system, /untrusted source data/);
  assert.equal(request.user.clauses.length, 1);
  assert.equal(request.user.responseSchema.activationAllowed, false);
});

test("rejects missing extracted source evidence", () => {
  assert.throws(() => buildLegalInterpretationRequest({ documentId: "law-1", clauses: [] }), /extracted source document/);
});
