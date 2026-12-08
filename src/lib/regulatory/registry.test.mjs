import test from "node:test";
import assert from "node:assert/strict";
import { validateRegulatoryRecord, evaluateRegulatoryRecords } from "./registry.mjs";

const base = {
  id: "ET-FED-TEST-001",
  title: "Test instrument",
  instrumentType: "regulation",
  jurisdiction: "ET-FED",
  status: "verified",
  publishedOn: "2026-01-01",
  effectiveFrom: "2026-01-01",
  sourceUrls: ["https://justice.gov.et/en/laws/"],
  topics: ["vat"],
  reviewedBy: "qualified-reviewer",
  reviewedAt: "2026-01-02T00:00:00Z",
  interpretation: "Test-only reviewed interpretation",
};

test("rejects a verified record without reviewer and interpretation", () => {
  assert.throws(() => validateRegulatoryRecord({ ...base, reviewedBy: null }), /verified records require/);
});

test("rejects records without authoritative source URL", () => {
  assert.throws(() => validateRegulatoryRecord({ ...base, sourceUrls: [] }), /HTTPS source URL/);
});

test("returns a verified effective rule as eligible", () => {
  const result = evaluateRegulatoryRecords([base], {
    jurisdiction: "ET-FED", topic: "vat", transactionDate: "2026-02-01",
  });
  assert.equal(result.applicable.length, 1);
  assert.equal(result.mayCalculateObligation, true);
});

test("blocks pending validation and never treats it as an applicable rule", () => {
  const pending = { ...base, id: "ET-FED-TEST-002", status: "pending_validation",
    effectiveFrom: null, reviewedBy: null, reviewedAt: null, interpretation: null };
  const result = evaluateRegulatoryRecords([pending], {
    jurisdiction: "ET-FED", topic: "vat", transactionDate: "2026-02-01",
  });
  assert.equal(result.applicable.length, 0);
  assert.equal(result.blocked.length, 1);
  assert.equal(result.mayCalculateObligation, false);
});

test("does not apply a verified rule before its effective date", () => {
  const result = evaluateRegulatoryRecords([base], {
    jurisdiction: "ET-FED", topic: "vat", transactionDate: "2025-12-31",
  });
  assert.equal(result.applicable.length, 0);
  assert.equal(result.mayCalculateObligation, false);
});

test("ignores repealed and superseded records", () => {
  const result = evaluateRegulatoryRecords([
    { ...base, status: "repealed" }, { ...base, id: "ET-FED-TEST-003", status: "superseded" },
  ], { jurisdiction: "ET-FED", topic: "vat", transactionDate: "2026-02-01" });
  assert.equal(result.applicable.length, 0);
});
