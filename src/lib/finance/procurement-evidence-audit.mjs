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
