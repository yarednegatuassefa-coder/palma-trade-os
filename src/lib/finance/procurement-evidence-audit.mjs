const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

function validDate(value) {
  if (typeof value !== "string" || !DATE_PATTERN.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00.000Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

function finiteNumber(value) {
  if (value === null || value === undefined || value === "") return null;
  const parsed = typeof value === "number" ? value : Number(String(value).replace(/,/g, ""));
  return Number.isFinite(parsed) ? parsed : null;
}

function cleanReference(value) {
  return typeof value === "string" && value.trim().length > 0;
}

const severityRank = { blocker: 0, review: 1 };

export function auditSupplierQuotes({ quotes = [], suppliers = [], products = [], asOfDate } = {}) {
  if (!Array.isArray(quotes) || !Array.isArray(suppliers) || !Array.isArray(products)) {
    throw new TypeError("quotes, suppliers and products must be arrays");
  }
  if (!validDate(asOfDate)) throw new TypeError("asOfDate must be a valid YYYY-MM-DD date");

  const supplierById = new Map(suppliers.map((supplier) => [supplier.id, supplier]));
  const productById = new Map(products.map((product) => [product.id, product]));
  const issues = [];

  const addIssue = (quote, code, severity, message) => {
    issues.push(Object.freeze({
      quoteId: String(quote?.id ?? ""),
      supplierId: String(quote?.supplier_id ?? ""),
      productId: String(quote?.product_id ?? ""),
      code,
      severity,
      message,
    }));
  };

  for (const quote of quotes) {
    const supplier = supplierById.get(quote?.supplier_id);
    const product = productById.get(quote?.product_id);

    if (!supplier) addIssue(quote, "SUPPLIER_NOT_IN_LOADED_REGISTER", "blocker", "Supplier is not present in the currently loaded company supplier register.");
    else if (supplier.status === "prospect") addIssue(quote, "SUPPLIER_STILL_PROSPECT", "review", "Supplier remains a prospect; authorized due diligence is still required.");

    if (!product) addIssue(quote, "PRODUCT_NOT_IN_ACTIVE_CATALOGUE", "review", "Product is not present in the currently loaded active product catalogue.");

    if (quote?.verified !== true) addIssue(quote, "QUOTE_UNVERIFIED", "review", "Quotation has not been marked verified by an authorized reviewer.");

    if (quote?.quote_valid_until === null || quote?.quote_valid_until === undefined || quote?.quote_valid_until === "") {
      addIssue(quote, "QUOTE_VALIDITY_MISSING", "review", "Quotation validity date is missing.");
    } else if (!validDate(String(quote.quote_valid_until))) {
      addIssue(quote, "QUOTE_VALIDITY_INVALID", "blocker", "Quotation validity date is not a valid calendar date.");
    } else if (String(quote.quote_valid_until) < asOfDate) {
      addIssue(quote, "QUOTE_EXPIRED", "blocker", "Quotation validity date has passed; obtain a current quotation before relying on it.");
    }

    if (!cleanReference(quote?.source_document)) {
      addIssue(quote, "SOURCE_REFERENCE_MISSING", "review", "No source document/reference is recorded for this quotation.");
    }

    const minimumOrder = finiteNumber(quote?.minimum_order_qty);
    if (minimumOrder === null || minimumOrder <= 0) {
      addIssue(quote, "MOQ_MISSING_OR_INVALID", "review", "Minimum order quantity is missing or invalid.");
    }

    const leadTime = finiteNumber(quote?.lead_time_days);
    if (leadTime === null || !Number.isInteger(leadTime) || leadTime <= 0) {
      addIssue(quote, "LEAD_TIME_MISSING_OR_INVALID", "review", "Lead time must be a positive whole number of days.");
    }

    if (quote?.currency !== "ETB") {
      addIssue(quote, "UNSUPPORTED_QUOTE_CURRENCY", "blocker", "This initial procurement review supports ETB quotations only.");
    }

    const unitCost = finiteNumber(quote?.quoted_unit_cost);
    if (unitCost === null || unitCost <= 0) {
      addIssue(quote, "UNIT_COST_INVALID", "blocker", "Quoted unit cost must be a positive numeric amount.");
    }

    const deliveryCost = finiteNumber(quote?.delivery_cost);
    if (deliveryCost === null || deliveryCost < 0) {
      addIssue(quote, "DELIVERY_COST_INVALID", "blocker", "Delivery cost must be a non-negative numeric amount.");
    }
  }

  issues.sort((a, b) => severityRank[a.severity] - severityRank[b.severity] || a.code.localeCompare(b.code) || a.quoteId.localeCompare(b.quoteId));

  const blockingCount = issues.filter((issue) => issue.severity === "blocker").length;
  const reviewCount = issues.filter((issue) => issue.severity === "review").length;
  const affectedQuoteIds = new Set(issues.map((issue) => issue.quoteId));

  return Object.freeze({
    asOfDate,
    quoteCount: quotes.length,
    cleanQuoteCount: quotes.length - affectedQuoteIds.size,
    affectedQuoteCount: affectedQuoteIds.size,
    issueCount: issues.length,
    blockingCount,
    reviewCount,
    issues: Object.freeze(issues),
    requiresHumanReview: true,
    supplierVerificationPerformed: false,
    purchaseRecommendationMade: false,
    purchaseAuthorized: false,
  });
}

const etbMinor = (value) => {
  const raw = typeof value === "number" && Number.isFinite(value)
    ? String(value)
    : typeof value === "string" ? value.trim() : "";
  const match = /^(\d{1,12})(?:\.(\d{1,2}))?$/.exec(raw);
  if (!match) return null;
  const fraction = (match[2] ?? "").padEnd(2, "0");
  const amount = BigInt(match[1]) * 100n + BigInt(fraction || "0");
  return amount > 0n ? amount : null;
};

const percentFromBasisPoints = (basisPoints) => {
  const whole = basisPoints / 100n;
  const fraction = String(basisPoints % 100n).padStart(2, "0");
  return whole.toString() + "." + fraction + "%";
};

/**
 * Describes the current ETB unit-price range for each product.
 * It uses only current, valid quotations and keeps the newest current quote
 * per supplier. It does not rank suppliers or recommend a purchase.
 */
export function summarizeSupplierQuotePrices({ quotes = [], asOfDate } = {}) {
  if (!Array.isArray(quotes)) throw new TypeError("quotes must be an array");
  if (!validDate(asOfDate)) throw new TypeError("asOfDate must be a valid YYYY-MM-DD date");

  const groups = new Map();
  for (const quote of quotes) {
    const productId = typeof quote?.product_id === "string" ? quote.product_id : "";
    if (!productId) continue;
    if (!groups.has(productId)) {
      groups.set(productId, {
        productId,
        recordedQuoteCount: 0,
        eligible: [],
        excludedQuoteCount: 0,
      });
    }
    const group = groups.get(productId);
    group.recordedQuoteCount += 1;

    const priceMinor = etbMinor(quote?.quoted_unit_cost);
    const validUntil = typeof quote?.quote_valid_until === "string" ? quote.quote_valid_until : "";
    if (
      typeof quote?.supplier_id !== "string" ||
      !quote.supplier_id ||
      quote?.currency !== "ETB" ||
      priceMinor === null ||
      !validDate(validUntil) ||
      validUntil < asOfDate
    ) {
      group.excludedQuoteCount += 1;
      continue;
    }

    group.eligible.push({
      supplierId: quote.supplier_id,
      quoteId: String(quote?.id ?? ""),
      createdAt: typeof quote?.created_at === "string" ? quote.created_at : "",
      priceMinor,
      verified: quote?.verified === true,
    });
  }

  const results = [...groups.values()].sort((a, b) => a.productId.localeCompare(b.productId)).map((group) => {
    const latestBySupplier = new Map();
    for (const quote of group.eligible) {
      const previous = latestBySupplier.get(quote.supplierId);
      if (
        !previous ||
        quote.createdAt > previous.createdAt ||
        (quote.createdAt === previous.createdAt && quote.quoteId > previous.quoteId)
      ) {
        latestBySupplier.set(quote.supplierId, quote);
      }
    }

    const selected = [...latestBySupplier.values()];
    const prices = selected.map((quote) => quote.priceMinor);
    let minimum = null;
    let maximum = null;
    for (const price of prices) {
      if (minimum === null || price < minimum) minimum = price;
      if (maximum === null || price > maximum) maximum = price;
    }
    const spread = minimum === null || maximum === null ? 0n : maximum - minimum;
    const spreadBasisPoints = minimum === null
      ? 0n
      : (spread * 10000n + minimum / 2n) / minimum;

    return Object.freeze({
      productId: group.productId,
      recordedQuoteCount: group.recordedQuoteCount,
      eligibleQuoteCount: group.eligible.length,
      comparableQuoteCount: selected.length,
      supplierCount: selected.length,
      supersededQuoteCount: group.eligible.length - selected.length,
      excludedQuoteCount: group.excludedQuoteCount,
      unverifiedCount: selected.filter((quote) => !quote.verified).length,
      minimumUnitPriceMinor: minimum?.toString() ?? null,
      maximumUnitPriceMinor: maximum?.toString() ?? null,
      spreadMinor: spread.toString(),
      spreadBasisPoints: spreadBasisPoints.toString(),
      spreadPercent: percentFromBasisPoints(spreadBasisPoints),
      comparisonReady: selected.length >= 2,
      currency: "ETB",
      requiresHumanReview: true,
      supplierRankingProduced: false,
      purchaseRecommendationMade: false,
    });
  });

  return Object.freeze({
    asOfDate,
    productCount: results.length,
    comparableProductCount: results.filter((item) => item.comparisonReady).length,
    groups: Object.freeze(results),
  });
}

