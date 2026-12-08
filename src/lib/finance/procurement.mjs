/**
 * Deterministic procurement-to-accounting workflow primitives.
 * Money: integer ETB santim. Quantities: integer milli-units.
 * Calculates and proposes only; never persists, approves or posts.
 */
const integer = (v, label) => {
  if (typeof v === "bigint") return v;
  if (typeof v === "number" && Number.isSafeInteger(v)) return BigInt(v);
  if (typeof v === "string" && /^-?\d+$/.test(v)) return BigInt(v);
  throw new TypeError(label + " must be an integer or integer string");
};
const nonNegative = (v, label) => { const n = integer(v, label); if (n < 0n) throw new RangeError(label + " cannot be negative"); return n; };
const positive = (v, label) => { const n = integer(v, label); if (n <= 0n) throw new RangeError(label + " must be greater than zero"); return n; };
const sum = xs => xs.reduce((a, b) => a + b, 0n);
const datePattern = /^\d{4}-\d{2}-\d{2}$/;
function uniqueLines(lines, label) {
  if (!Array.isArray(lines) || !lines.length) throw new RangeError(label + " must contain at least one line");
  const ids = new Set();
  for (const line of lines) {
    if (!line?.productId) throw new Error(label + " line requires productId");
    if (ids.has(line.productId)) throw new Error(label + " contains duplicate productId " + line.productId);
    ids.add(line.productId);
  }
  return ids;
}
export function validatePurchaseOrder(po) {
  if (!po?.id || !po?.supplierId || !po?.companyId) throw new Error("Purchase order requires id, supplierId and companyId");
  if (po.status !== "approved") throw new Error("Purchase order must be approved before goods receipt");
  if ((po.currency ?? "ETB") !== "ETB") throw new Error("Only ETB purchase orders are supported");
  const ids = uniqueLines(po.lines, "Purchase order");
  for (const line of po.lines) { positive(line.orderedQuantityMilli, "orderedQuantityMilli"); nonNegative(line.unitPriceMinor, "unitPriceMinor"); }
  return Object.freeze({ valid: true, lineCount: ids.size, currency: "ETB" });
}
export function validateGoodsReceipt({ purchaseOrder, receipt }) {
  validatePurchaseOrder(purchaseOrder);
  if (!receipt?.id || !datePattern.test(receipt.receivedOn ?? "")) throw new Error("Goods receipt requires id and receivedOn date");
  if (receipt.purchaseOrderId !== purchaseOrder.id) throw new Error("Goods receipt must reference the purchase order");
  const poLines = new Map(purchaseOrder.lines.map(x => [x.productId, x]));
  uniqueLines(receipt.lines, "Goods receipt");
  const lines = receipt.lines.map(line => {
    const poLine = poLines.get(line.productId);
    if (!poLine) throw new Error("Received product " + line.productId + " is not on the purchase order");
    const accepted = nonNegative(line.acceptedQuantityMilli, "acceptedQuantityMilli");
    const rejected = nonNegative(line.rejectedQuantityMilli ?? 0, "rejectedQuantityMilli");
    const prior = nonNegative(line.previouslyReceivedQuantityMilli ?? 0, "previouslyReceivedQuantityMilli");
    if (accepted + rejected === 0n) throw new Error("Receipt line must record accepted or rejected quantity");
    if (prior + accepted + rejected > positive(poLine.orderedQuantityMilli, "orderedQuantityMilli")) throw new RangeError("Receipt exceeds ordered quantity for " + line.productId);
    return Object.freeze({ productId: line.productId, acceptedQuantityMilli: accepted.toString(), rejectedQuantityMilli: rejected.toString(), cumulativeAcceptedQuantityMilli: (prior + accepted).toString(), poUnitPriceMinor: nonNegative(poLine.unitPriceMinor, "PO unit price").toString() });
  });
  return Object.freeze({ valid: true, receiptId: receipt.id, purchaseOrderId: purchaseOrder.id, lines });
}
export function performThreeWayMatch({ purchaseOrder, goodsReceipts, supplierInvoice, priceToleranceMinor = 0 }) {
  validatePurchaseOrder(purchaseOrder);
  if (!Array.isArray(goodsReceipts) || !goodsReceipts.length) throw new Error("At least one goods receipt is required");
  if (!supplierInvoice?.id || !supplierInvoice?.invoiceNumber || !supplierInvoice?.supplierId) throw new Error("Supplier invoice requires id, invoiceNumber and supplierId");
  if (supplierInvoice.supplierId !== purchaseOrder.supplierId) throw new Error("Supplier invoice supplier does not match purchase order");
  if (supplierInvoice.purchaseOrderId !== purchaseOrder.id) throw new Error("Supplier invoice must reference purchase order");
  if ((supplierInvoice.currency ?? "ETB") !== "ETB") throw new Error("Only ETB supplier invoices are supported");
  const tolerance = nonNegative(priceToleranceMinor, "priceToleranceMinor");
  const received = new Map();
  const receivedTotals = new Map();
  const poQuantities = new Map(purchaseOrder.lines.map(x => [x.productId, positive(x.orderedQuantityMilli, "orderedQuantityMilli")]));
  const receiptIds = new Set();
  for (const receipt of goodsReceipts) {
    if (receiptIds.has(receipt.id)) throw new Error("Duplicate goods receipt supplied to matching");
    receiptIds.add(receipt.id);
    const normalized = validateGoodsReceipt({ purchaseOrder, receipt });
    for (const line of normalized.lines) {
      const accepted = BigInt(line.acceptedQuantityMilli);
      const rejected = BigInt(line.rejectedQuantityMilli);
      received.set(line.productId, (received.get(line.productId) ?? 0n) + accepted);
      const cumulative = (receivedTotals.get(line.productId) ?? 0n) + accepted + rejected;
      if (cumulative > poQuantities.get(line.productId)) throw new RangeError("Cumulative goods receipts exceed ordered quantity for " + line.productId);
      receivedTotals.set(line.productId, cumulative);
    }
  }
  const poLines = new Map(purchaseOrder.lines.map(x => [x.productId, x]));
  uniqueLines(supplierInvoice.lines, "Supplier invoice");
  const calculatedLineSubtotal = sum(supplierInvoice.lines.map(line =>
    (positive(line.invoicedQuantityMilli, "invoicedQuantityMilli") * nonNegative(line.unitPriceMinor, "invoice unit price") + 500n) / 1000n
  ));
  const exceptions = [];
  const lines = supplierInvoice.lines.map(line => {
    const poLine = poLines.get(line.productId);
    if (!poLine) { exceptions.push({ code: "NOT_ON_PURCHASE_ORDER", productId: line.productId }); return { productId: line.productId, status: "exception" }; }
    const qty = positive(line.invoicedQuantityMilli, "invoicedQuantityMilli");
    const accepted = received.get(line.productId) ?? 0n;
    const poPrice = nonNegative(poLine.unitPriceMinor, "PO unit price");
    const invoicePrice = nonNegative(line.unitPriceMinor, "invoice unit price");
    const variance = invoicePrice - poPrice;
    const issues = [];
    if (accepted === 0n || qty > accepted) issues.push("INVOICE_QUANTITY_EXCEEDS_ACCEPTED_RECEIPT");
    if (variance > tolerance || variance < -tolerance) issues.push("UNIT_PRICE_VARIANCE");
    for (const code of issues) exceptions.push({ code, productId: line.productId });
    return Object.freeze({ productId: line.productId, invoicedQuantityMilli: qty.toString(), acceptedQuantityMilli: accepted.toString(), poUnitPriceMinor: poPrice.toString(), invoiceUnitPriceMinor: invoicePrice.toString(), priceVarianceMinor: variance.toString(), status: issues.length ? "exception" : "matched", exceptions: issues });
  });
  const subtotal = nonNegative(supplierInvoice.subtotalMinor, "invoice subtotal");
  const tax = nonNegative(supplierInvoice.taxMinor, "invoice tax");
  const freight = nonNegative(supplierInvoice.freightMinor ?? 0, "invoice freight");
  const gross = nonNegative(supplierInvoice.grossMinor, "invoice gross");
  if (calculatedLineSubtotal !== subtotal) exceptions.push({ code: "INVOICE_LINE_SUBTOTAL_MISMATCH", calculatedSubtotalMinor: calculatedLineSubtotal.toString(), statedSubtotalMinor: subtotal.toString() });
  if (subtotal + tax + freight !== gross) exceptions.push({ code: "INVOICE_TOTAL_DOES_NOT_ADD_UP" });
  return Object.freeze({ status: exceptions.length ? "exception" : "matched_pending_approval", requiresHumanReview: true, purchaseOrderId: purchaseOrder.id, goodsReceiptIds: goodsReceipts.map(x => x.id), supplierInvoiceId: supplierInvoice.id, supplierInvoiceNumber: supplierInvoice.invoiceNumber, supplierId: supplierInvoice.supplierId, currency: "ETB", lines, subtotalMinor: subtotal.toString(), taxMinor: tax.toString(), freightMinor: freight.toString(), grossMinor: gross.toString(), exceptions });
}
export function valueReceivedInventory({ goodsReceipt, purchaseOrder, freightMinor = 0 }) {
  const receipt = validateGoodsReceipt({ purchaseOrder, receipt: goodsReceipt });
  const freight = nonNegative(freightMinor, "freightMinor");
  const prices = new Map(purchaseOrder.lines.map(x => [x.productId, nonNegative(x.unitPriceMinor, "unitPriceMinor")]));
  const valued = receipt.lines.map(line => {
    const quantity = BigInt(line.acceptedQuantityMilli);
    return { productId: line.productId, quantity, baseValue: (quantity * prices.get(line.productId) + 500n) / 1000n, freightShare: 0n, remainder: 0n };
  });
  const baseTotal = sum(valued.map(x => x.baseValue));
  if (freight > 0n && baseTotal === 0n) throw new Error("Cannot allocate freight when accepted inventory value is zero");
  let allocated = 0n;
  for (const item of valued) { const n = freight * item.baseValue; item.freightShare = n / (baseTotal || 1n); item.remainder = n % (baseTotal || 1n); allocated += item.freightShare; }
  let remaining = freight - allocated;
  const ranked = [...valued].sort((a, b) => a.remainder === b.remainder ? a.productId.localeCompare(b.productId) : a.remainder > b.remainder ? -1 : 1);
  for (let i = 0; remaining > 0n; i++, remaining--) ranked[i % ranked.length].freightShare += 1n;
  const lines = valued.map(x => Object.freeze({ productId: x.productId, acceptedQuantityMilli: x.quantity.toString(), baseValueMinor: x.baseValue.toString(), allocatedFreightMinor: x.freightShare.toString(), inventoryValueMinor: (x.baseValue + x.freightShare).toString() }));
  return Object.freeze({ method: "receipt_cost_plus_pro_rata_freight", currency: "ETB", lines, baseValueMinor: baseTotal.toString(), freightMinor: freight.toString(), totalInventoryValueMinor: (baseTotal + freight).toString() });
}
export function calculateSupplierPayable({ invoiceGrossMinor, approvedCreditMinor = 0, postedPaymentMinor = 0 }) {
  const gross = nonNegative(invoiceGrossMinor, "invoiceGrossMinor");
  const credits = nonNegative(approvedCreditMinor, "approvedCreditMinor");
  const payments = nonNegative(postedPaymentMinor, "postedPaymentMinor");
  if (credits + payments > gross) throw new RangeError("Credits and posted payments cannot exceed invoice gross");
  return Object.freeze({ invoiceGrossMinor: gross.toString(), approvedCreditMinor: credits.toString(), postedPaymentMinor: payments.toString(), outstandingMinor: (gross - credits - payments).toString(), currency: "ETB" });
}
export function proposeProcurementJournal({ match, valuation, taxTreatment, accounts, sourceDate }) {
  if (match?.status !== "matched_pending_approval") throw new Error("Clean three-way match is required before journal proposal");
  if (!datePattern.test(sourceDate ?? "")) throw new Error("sourceDate must be YYYY-MM-DD");
  if (!taxTreatment || taxTreatment.status !== "approved" || typeof taxTreatment.recoverable !== "boolean" || !taxTreatment.approvedBy || !taxTreatment.authorityReference) throw new Error("Approved tax treatment with recoverability decision and authority reference is required");
  if (!accounts?.inventory || !accounts?.accountsPayable || (taxTreatment.recoverable && !accounts.taxRecoverable)) throw new Error("Required chart-of-accounts mappings are missing");
  const inventory = nonNegative(valuation.totalInventoryValueMinor, "inventory valuation");
  const tax = nonNegative(match.taxMinor, "invoice tax");
  const gross = nonNegative(match.grossMinor, "invoice gross");
  if (!taxTreatment.recoverable && tax > 0n) throw new Error("Nonrecoverable tax requires a separately approved inventory-cost valuation before journal proposal");
  if (inventory !== nonNegative(match.subtotalMinor, "invoice subtotal") + nonNegative(match.freightMinor, "invoice freight")) throw new Error("Inventory valuation must equal matched net goods plus capitalized freight");
  const lines = [{ accountCode: accounts.inventory, debitMinor: inventory.toString(), creditMinor: "0", memo: "Inventory and capitalized inbound freight" }];
  if (taxTreatment.recoverable && tax > 0n) lines.push({ accountCode: accounts.taxRecoverable, debitMinor: tax.toString(), creditMinor: "0", memo: "Recoverable tax per approved treatment" });
  lines.push({ accountCode: accounts.accountsPayable, debitMinor: "0", creditMinor: gross.toString(), memo: "Supplier invoice payable" });
  const debit = sum(lines.map(x => BigInt(x.debitMinor))), credit = sum(lines.map(x => BigInt(x.creditMinor)));
  if (debit !== credit || debit !== gross) throw new Error("Proposed procurement journal does not balance to supplier invoice");
  return Object.freeze({ status: "proposed_not_posted", sourceModule: "procurement", sourceReference: match.supplierInvoiceId, sourceDate, currency: "ETB", debitMinor: debit.toString(), creditMinor: credit.toString(), lines, requiresIndependentApproval: true, taxAuthorityReference: taxTreatment.authorityReference, taxApprovedBy: taxTreatment.approvedBy });
}
export function assertProcurementPostingAuthorized({ proposal, preparerId, approverId, posterId, approvalStatus, accountingPeriodStatus }) {
  if (proposal?.status !== "proposed_not_posted") throw new Error("Only an unposted proposal can enter posting authorization");
  if (!preparerId || !approverId || !posterId) throw new Error("Preparer, approver and poster identities are required");
  if (preparerId === approverId || preparerId === posterId || approverId === posterId) throw new Error("Preparer, approver and poster must be distinct people");
  if (approvalStatus !== "approved") throw new Error("Independent approval is required before posting");
  if (accountingPeriodStatus !== "open") throw new Error("Accounting period must be open");
  return Object.freeze({ authorized: true, status: "ready_for_server_side_posting", posterId });
}
