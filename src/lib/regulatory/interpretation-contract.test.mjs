import test from "node:test";
import assert from "node:assert/strict";
import { validateInterpretation } from "./interpretation-contract.mjs";

const sourceDocument = {
  documentId: "law-1",
  clauses: [{ clauseNumber: "4", text: "A registered taxpayer shall submit a return each month." }],
};
const valid = {
  summary: "The clause describes a monthly return obligation.",
  affectedModules: ["tax", "filing-calendar"],
  obligations: [{ description: "Prepare a monthly return", status: "proposed" }],
  uncertainties: ["The commencement date must be confirmed in the Gazette."],
  confidence: "medium", status: "needs_legal_review", activationAllowed: false,
  citations: [{ documentId: "law-1", clauseNumber: "4", quote: "A registered taxpayer shall submit a return" }],
};

test("accepts exact source-grounded interpretation with uncertainty", () => {
  assert.equal(validateInterpretation(valid, sourceDocument).valid, true);
});

test("rejects invented quotations and mismatched documents", () => {
  const bad = { ...valid, citations: [{ documentId: "other-law", clauseNumber: "4", quote: "A registered taxpayer must pay immediately" }] };
  assert.equal(validateInterpretation(bad, sourceDocument).valid, false);
});

test("rejects AI attempts to authorize activation", () => {
  assert.equal(validateInterpretation({ ...valid, activationAllowed: true }, sourceDocument).valid, false);
});
