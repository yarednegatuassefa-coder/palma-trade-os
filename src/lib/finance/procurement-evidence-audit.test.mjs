import assert from "node:assert/strict";
import test from "node:test";
import { auditSupplierQuotes } from "./procurement-evidence-audit.mjs";

const asOfDate = "2026-12-17";
const suppliers = [{ id: "supplier-1", status: "verified" }];
const products = [{ id: "product-1", name: "Dishwashing liquid" }];
const cleanQuote = {
  id: "quote-1",
  supplier_id: "supplier-1",
  product_id: "product-1",
  quoted_unit_cost: "125.50",
  currency: "ETB",
  minimum_order_qty: "24",
  lead_time_days: 7,
  quote_valid_until: "2026-12-31",
  delivery_cost: "250.00",
  source_document: "supplier-quotation-2026-12-10.pdf",
  verified: true,
};

test("clean, current ETB quotation has no evidence gaps and never authorizes a purchase", () => {
  const result = auditSupplierQuotes({ quotes: [cleanQuote], suppliers, products, asOfDate });
  assert.equal(result.quoteCount, 1);
  assert.equal(result.cleanQuoteCount, 1);
  assert.equal(result.affectedQuoteCount, 0);
  assert.equal(result.issueCount, 0);
  assert.equal(result.requiresHumanReview, true);
  assert.equal(result.supplierVerificationPerformed, false);
  assert.equal(result.purchaseRecommendationMade, false);
  assert.equal(result.purchaseAuthorized, false);
});

test("unverified quote, prospect supplier and missing source evidence remain review-only", () => {
  const result = auditSupplierQuotes({
    quotes: [{ ...cleanQuote, verified: false, source_document: "" }],
    suppliers: [{ id: "supplier-1", status: "prospect" }],
    products,
    asOfDate,
  });
  const codes = result.issues.map((issue) => issue.code);
  assert.ok(codes.includes("SUPPLIER_STILL_PROSPECT"));
  assert.ok(codes.includes("QUOTE_UNVERIFIED"));
  assert.ok(codes.includes("SOURCE_REFERENCE_MISSING"));
  assert.equal(result.blockingCount, 0);
  assert.equal(result.purchaseAuthorized, false);
});

test("expired quotation blocks reliance but does not modify the source record", () => {
  const result = auditSupplierQuotes({ quotes: [{ ...cleanQuote, quote_valid_until: "2026-12-16" }], suppliers, products, asOfDate });
  assert.equal(result.blockingCount, 1);
  assert.equal(result.issues[0].code, "QUOTE_EXPIRED");
  assert.equal(cleanQuote.quote_valid_until, "2026-12-31");
});

test("invalid calendar dates, unsupported currencies and invalid amounts are blockers", () => {
  const result = auditSupplierQuotes({
    quotes: [{ ...cleanQuote, quote_valid_until: "2026-02-30", currency: "USD", quoted_unit_cost: "0", delivery_cost: "-1" }],
    suppliers,
    products,
    asOfDate,
  });
  const codes = result.issues.map((issue) => issue.code);
  assert.ok(codes.includes("QUOTE_VALIDITY_INVALID"));
  assert.ok(codes.includes("UNSUPPORTED_QUOTE_CURRENCY"));
  assert.ok(codes.includes("UNIT_COST_INVALID"));
  assert.ok(codes.includes("DELIVERY_COST_INVALID"));
  assert.equal(result.blockingCount, 4);
});

test("missing supplier/product, MOQ and lead time are surfaced without invented data", () => {
  const result = auditSupplierQuotes({
    quotes: [{ ...cleanQuote, supplier_id: "missing", product_id: "inactive", minimum_order_qty: null, lead_time_days: 0 }],
    suppliers,
    products,
    asOfDate,
  });
  const codes = result.issues.map((issue) => issue.code);
  assert.ok(codes.includes("SUPPLIER_NOT_IN_LOADED_REGISTER"));
  assert.ok(codes.includes("PRODUCT_NOT_IN_ACTIVE_CATALOGUE"));
  assert.ok(codes.includes("MOQ_MISSING_OR_INVALID"));
  assert.ok(codes.includes("LEAD_TIME_MISSING_OR_INVALID"));
});

test("validity on the as-of date is current and empty datasets are valid", () => {
  const current = auditSupplierQuotes({ quotes: [{ ...cleanQuote, quote_valid_until: asOfDate }], suppliers, products, asOfDate });
  assert.equal(current.issueCount, 0);
  const empty = auditSupplierQuotes({ quotes: [], suppliers: [], products: [], asOfDate });
  assert.equal(empty.quoteCount, 0);
  assert.equal(empty.issueCount, 0);
});

test("rejects malformed collection and as-of date inputs", () => {
  assert.throws(() => auditSupplierQuotes({ quotes: {}, suppliers, products, asOfDate }), /must be arrays/);
  assert.throws(() => auditSupplierQuotes({ quotes: [], suppliers, products, asOfDate: "2026-02-30" }), /valid YYYY-MM-DD/);
});

import { summarizeSupplierQuotePrices } from "./procurement-evidence-audit.mjs";

const priceQuote = (overrides = {}) => ({
  id: "quote-1",
  supplier_id: "supplier-1",
  product_id: "product-1",
  quoted_unit_cost: "125.50",
  currency: "ETB",
  quote_valid_until: "2026-12-31",
  created_at: "2026-12-10T10:00:00.000Z",
  verified: true,
  ...overrides,
});

test("price comparison reports exact ETB range across distinct suppliers without ranking", () => {
  const result = summarizeSupplierQuotePrices({
    quotes: [
      priceQuote({ id: "quote-a", supplier_id: "supplier-a", quoted_unit_cost: "125.50" }),
      priceQuote({ id: "quote-b", supplier_id: "supplier-b", quoted_unit_cost: "130.00", verified: false }),
    ],
    asOfDate,
  });
  const group = result.groups[0];
  assert.equal(result.comparableProductCount, 1);
  assert.equal(group.comparisonReady, true);
  assert.equal(group.supplierCount, 2);
  assert.equal(group.minimumUnitPriceMinor, "12550");
  assert.equal(group.maximumUnitPriceMinor, "13000");
  assert.equal(group.spreadMinor, "450");
  assert.equal(group.spreadPercent, "3.59%");
  assert.equal(group.unverifiedCount, 1);
  assert.equal(group.supplierRankingProduced, false);
  assert.equal(group.purchaseRecommendationMade, false);
});

test("only the newest current quote per supplier enters the comparison", () => {
  const result = summarizeSupplierQuotePrices({
    quotes: [
      priceQuote({ id: "old", supplier_id: "supplier-a", quoted_unit_cost: "100.00", created_at: "2026-12-01T10:00:00.000Z" }),
      priceQuote({ id: "new", supplier_id: "supplier-a", quoted_unit_cost: "110.00", created_at: "2026-12-12T10:00:00.000Z" }),
      priceQuote({ id: "other", supplier_id: "supplier-b", quoted_unit_cost: "120.00" }),
    ],
    asOfDate,
  });
  const group = result.groups[0];
  assert.equal(group.eligibleQuoteCount, 3);
  assert.equal(group.comparableQuoteCount, 2);
  assert.equal(group.supersededQuoteCount, 1);
  assert.equal(group.minimumUnitPriceMinor, "11000");
  assert.equal(group.maximumUnitPriceMinor, "12000");
});

test("expired, undated, unsupported-currency and malformed-price quotes are excluded", () => {
  const result = summarizeSupplierQuotePrices({
    quotes: [
      priceQuote({ id: "expired", supplier_id: "supplier-a", quote_valid_until: "2026-12-16" }),
      priceQuote({ id: "undated", supplier_id: "supplier-b", quote_valid_until: null }),
      priceQuote({ id: "fx", supplier_id: "supplier-c", currency: "USD" }),
      priceQuote({ id: "bad-price", supplier_id: "supplier-d", quoted_unit_cost: "1,250.00" }),
    ],
    asOfDate,
  });
  const group = result.groups[0];
  assert.equal(group.recordedQuoteCount, 4);
  assert.equal(group.eligibleQuoteCount, 0);
  assert.equal(group.excludedQuoteCount, 4);
  assert.equal(group.comparisonReady, false);
  assert.equal(group.minimumUnitPriceMinor, null);
});

test("validity through the as-of date is current and one supplier is not a comparison", () => {
  const result = summarizeSupplierQuotePrices({
    quotes: [priceQuote({ quote_valid_until: asOfDate })],
    asOfDate,
  });
  assert.equal(result.comparableProductCount, 0);
  assert.equal(result.groups[0].eligibleQuoteCount, 1);
  assert.equal(result.groups[0].supplierCount, 1);
  assert.equal(result.groups[0].comparisonReady, false);
});

test("comparison groups are deterministic and malformed inputs are rejected", () => {
  const result = summarizeSupplierQuotePrices({
    quotes: [
      priceQuote({ product_id: "z-product", supplier_id: "supplier-z" }),
      priceQuote({ product_id: "a-product", supplier_id: "supplier-a" }),
    ],
    asOfDate,
  });
  assert.deepEqual(result.groups.map((group) => group.productId), ["a-product", "z-product"]);
  assert.throws(() => summarizeSupplierQuotePrices({ quotes: {}, asOfDate }), /must be an array/);
  assert.throws(() => summarizeSupplierQuotePrices({ quotes: [], asOfDate: "2026-02-30" }), /valid YYYY-MM-DD/);
});

