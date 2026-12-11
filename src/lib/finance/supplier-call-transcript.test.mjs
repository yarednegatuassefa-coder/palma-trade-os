import test from "node:test";
import assert from "node:assert/strict";
import { validateSupplierCallTranscript, validateSupplierQuoteDraft } from "./supplier-call-transcript.mjs";

const provenance = {
  sourceId: "call-fixture-001", supplierId: "supplier-fixture-01",
  staffActorId: "staff-fixture-01", sourceKind: "supplier_call_recording",
  consentReference: "consent-fixture-01", provider: "offline-fixture",
  model: "fixture-transcriber", createdAt: "2026-12-11T09:00:00.000Z",
};
const transcript = {
  language: "am-ET", durationMs: 5_000,
  segments: [
    { startMs: 0, endMs: 2_000, text: "The detergent powder costs 1,250 birr per bag." },
    { startMs: 2_000, endMs: 4_000, text: "Minimum order is 40 bags and delivery takes five days." },
  ],
};

test("validates timestamped supplier-call evidence and preserves source provenance", () => {
  const result = validateSupplierCallTranscript({ transcript, provenance });
  assert.equal(result.status, "transcript_pending_quote_review");
  assert.equal(result.provenance.supplierId, provenance.supplierId);
  assert.equal(result.requiresHumanReview, true);
  assert.equal(result.verified, false);
});

test("requires consent for recorded supplier calls but permits manual notes", () => {
  assert.throws(() => validateSupplierCallTranscript({
    transcript, provenance: { ...provenance, consentReference: null },
  }), { message: "recorded_supplier_call_requires_consent" });
  const manual = validateSupplierCallTranscript({
    transcript, provenance: { ...provenance, sourceKind: "manual_supplier_call_note", consentReference: null },
  });
  assert.equal(manual.provenance.consentReference, null);
});

test("rejects malformed timestamps, oversized segments and private identifiers", () => {
  assert.throws(() => validateSupplierCallTranscript({
    transcript: { segments: [{ startMs: 100, endMs: 200, text: "Second" }, { startMs: 0, endMs: 50, text: "First" }] },
    provenance,
  }), /invalid_segment_1/);
  assert.throws(() => validateSupplierCallTranscript({
    transcript: { segments: [{ startMs: 0, endMs: 1000, text: "Call +251 911 222 333 for the quote." }] },
    provenance,
  }), { message: "private_data_requires_redaction" });
});

const quote = {
  supplierId: "supplier-fixture-01", productId: "sku-detergent",
  sourceId: "call-fixture-001", quotedUnitCostMinor: 125000,
  deliveryCostMinor: 50000, minimumOrderQuantityMilli: 40000,
  leadTimeDays: 5, quoteValidUntil: "2026-12-31", paymentTerms: "Cash on delivery",
  currency: "ETB", verified: false, humanReviewRequired: true,
};

test("validates quote extraction only within trusted supplier and product context", () => {
  const result = validateSupplierQuoteDraft(quote, {
    supplierId: "supplier-fixture-01", sourceId: "call-fixture-001",
    allowedProductIds: ["sku-detergent"],
  });
  assert.equal(result.ok, true);
  assert.equal(result.draft.quotedUnitCostMinor, 125000);
  assert.equal(result.draft.status, "unverified_evidence");
  assert.equal(result.draft.verified, false);
});

test("rejects model-invented supplier/product/source context and non-ETB currency", () => {
  const context = { supplierId: "supplier-fixture-01", sourceId: "call-fixture-001", allowedProductIds: ["sku-detergent"] };
  assert.equal(validateSupplierQuoteDraft({ ...quote, supplierId: "invented" }, context).code, "supplier_context_mismatch");
  assert.equal(validateSupplierQuoteDraft({ ...quote, productId: "sku-other" }, context).code, "product_not_in_selected_context");
  assert.equal(validateSupplierQuoteDraft({ ...quote, sourceId: "other-call" }, context).code, "source_context_mismatch");
  assert.equal(validateSupplierQuoteDraft({ ...quote, currency: "USD" }, context).code, "unsupported_currency");
});

test("rejects invalid amounts, dates, unsafe payment terms and missing review", () => {
  const context = { supplierId: "supplier-fixture-01", sourceId: "call-fixture-001", allowedProductIds: ["sku-detergent"] };
  assert.equal(validateSupplierQuoteDraft({ ...quote, quotedUnitCostMinor: -1 }, context).ok, false);
  assert.equal(validateSupplierQuoteDraft({ ...quote, quoteValidUntil: "31-12-2026" }, context).code, "invalid_quote_valid_until");
  assert.equal(validateSupplierQuoteDraft({ ...quote, paymentTerms: "Bank account: 1234567890" }, context).code, "invalid_payment_terms");
  assert.equal(validateSupplierQuoteDraft({ ...quote, humanReviewRequired: false }, context).code, "review_and_unverified_flags_required");
});
