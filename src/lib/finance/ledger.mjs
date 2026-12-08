/**
 * Palma deterministic finance primitives.
 *
 * Amounts are integer ETB santim (100 santim = 1 ETB).
 * Quantities are integer milli-units (1,000 = one inventory unit).
 * No floating-point arithmetic is used for monetary calculations.
 * These functions calculate or identify candidates only; they never post,
 * approve, settle, or mutate accounting records.
 */

const asBigInt = (value, label) => {
  if (typeof value === "bigint") return value;
  if (typeof value === "number" && Number.isSafeInteger(value)) return BigInt(value);
  if (typeof value === "string" && /^-?\d+$/.test(value)) return BigInt(value);
  throw new TypeError(`${label} must be an integer or integer string`);
};

const nonNegative = (value, label) => {
  const parsed = asBigInt(value, label);
  if (parsed < 0n) throw new RangeError(`${label} cannot be negative`);
  return parsed;
};

const roundHalfUp = (numerator, denominator) => {
  if (denominator <= 0n) throw new RangeError("denominator must be positive");
  return (numerator + denominator / 2n) / denominator;
};

export function assertBalancedJournal(lines) {
  if (!Array.isArray(lines) || lines.length < 2) {
    throw new RangeError("A journal requires at least two lines");
  }
  let debits = 0n;
  let credits = 0n;
  for (const [index, line] of lines.entries()) {
    const debit = nonNegative(line.debitMinor ?? 0, `line ${index + 1} debitMinor`);
    const credit = nonNegative(line.creditMinor ?? 0, `line ${index + 1} creditMinor`);
    if ((debit === 0n) === (credit === 0n)) {
      throw new RangeError(`line ${index + 1} must contain either a debit or a credit, not both or neither`);
    }
    debits += debit;
    credits += credit;
  }
  if (debits === 0n || debits !== credits) {
    throw new RangeError("Journal debits and credits must be equal and greater than zero");
  }
  return Object.freeze({ balanced: true, debitMinor: debits.toString(), creditMinor: credits.toString() });
}

/**
 * Moving weighted-average cost after a receipt.
 * Quantities use milli-units; values and unit costs use santim.
 * Opening value is the carrying value before receipt, not a model estimate.
 */
export function calculateMovingAverageCost({
  openingQuantityMilli,
  openingValueMinor,
  receiptQuantityMilli,
  receiptUnitCostMinor,
}) {
  const openingQty = nonNegative(openingQuantityMilli, "openingQuantityMilli");
  const openingValue = nonNegative(openingValueMinor, "openingValueMinor");
  const receiptQty = nonNegative(receiptQuantityMilli, "receiptQuantityMilli");
  const receiptCost = nonNegative(receiptUnitCostMinor, "receiptUnitCostMinor");
  if (receiptQty === 0n) throw new RangeError("receiptQuantityMilli must be greater than zero");

  const totalQty = openingQty + receiptQty;
  // Round the receipt's extended value once to the currency's minor unit.
  // Carry that exact value forward; do not recreate the ledger value from a rounded unit cost.
  const receiptValue = roundHalfUp(receiptQty * receiptCost, 1000n);
  const inventoryValue = openingValue + receiptValue;
  const unitCost = roundHalfUp(inventoryValue * 1000n, totalQty);

  return Object.freeze({
    totalQuantityMilli: totalQty.toString(),
    weightedAverageUnitCostMinor: unitCost.toString(),
    receiptValueMinor: receiptValue.toString(),
    inventoryValueMinor: inventoryValue.toString(),
    method: "moving_weighted_average",
    currency: "ETB",
    quantityScale: 1000,
    monetaryScale: 100,
  });
}

/**
 * Calculate tax from an explicitly approved, effective-dated configuration.
 * No Ethiopian tax rate is embedded in code or silently defaulted.
 */
export function calculateConfiguredTax({ taxableBaseMinor, rateBasisPoints, taxConfig, transactionDate }) {
  const base = nonNegative(taxableBaseMinor, "taxableBaseMinor");
  const rate = nonNegative(rateBasisPoints, "rateBasisPoints");
  if (rate > 10000n) throw new RangeError("rateBasisPoints cannot exceed 10000");
  if (!taxConfig || !taxConfig.jurisdiction || !taxConfig.taxType ||
      !taxConfig.effectiveFrom || !taxConfig.authorityReference || !taxConfig.approvedBy) {
    throw new Error("Tax configuration requires jurisdiction, taxType, effectiveFrom, authorityReference and approvedBy");
  }
  if (!transactionDate || transactionDate < taxConfig.effectiveFrom ||
      (taxConfig.effectiveTo && transactionDate > taxConfig.effectiveTo)) {
    throw new Error("No applicable approved tax configuration for transaction date");
  }
  const taxMinor = roundHalfUp(base * rate, 10000n);
  return Object.freeze({
    taxableBaseMinor: base.toString(),
    rateBasisPoints: rate.toString(),
    taxMinor: taxMinor.toString(),
    jurisdiction: taxConfig.jurisdiction,
    taxType: taxConfig.taxType,
    effectiveFrom: taxConfig.effectiveFrom,
    effectiveTo: taxConfig.effectiveTo ?? null,
    authorityReference: taxConfig.authorityReference,
    approvedBy: taxConfig.approvedBy,
    transactionDate,
    currency: "ETB",
  });
}

/** Calculate overdue exposure; does not decide whether credit should be granted. */
export function calculatePayablesAging({ outstandingMinor, dueDate, asOfDate }) {
  const outstanding = nonNegative(outstandingMinor, "outstandingMinor");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dueDate) || !/^\d{4}-\d{2}-\d{2}$/.test(asOfDate)) {
    throw new TypeError("dueDate and asOfDate must be YYYY-MM-DD dates");
  }
  const due = Date.parse(`${dueDate}T00:00:00Z`);
  const asOf = Date.parse(`${asOfDate}T00:00:00Z`);
  if (!Number.isFinite(due) || !Number.isFinite(asOf)) throw new TypeError("Invalid date");
  const overdueDays = outstanding > 0n && asOf > due ? Math.floor((asOf - due) / 86400000) : 0;
  return Object.freeze({
    outstandingMinor: outstanding.toString(),
    overdueDays,
    status: outstanding === 0n ? "settled" : overdueDays > 0 ? "overdue" : "not_overdue",
    currency: "ETB",
  });
}

/**
 * Suggest possible bank-statement matches. A candidate is not a reconciliation.
 * A human must inspect evidence and confirm the match in the application.
 */
export function findReconciliationCandidates(statementLine, ledgerEntries, { dateToleranceDays = 3 } = {}) {
  if (!statementLine || !Array.isArray(ledgerEntries)) throw new TypeError("statementLine and ledgerEntries are required");
  if (!Number.isInteger(dateToleranceDays) || dateToleranceDays < 0 || dateToleranceDays > 31) {
    throw new RangeError("dateToleranceDays must be an integer from 0 to 31");
  }
  const amount = asBigInt(statementLine.amountMinor, "statementLine.amountMinor");
  const statementDate = Date.parse(`${statementLine.date}T00:00:00Z`);
  if (!Number.isFinite(statementDate)) throw new TypeError("statementLine.date must be YYYY-MM-DD");
  const normalizeRef = value => String(value ?? "").toLowerCase().replace(/[^a-z0-9]/g, "");
  const statementRef = normalizeRef(statementLine.reference);

  return ledgerEntries.flatMap(entry => {
    if (entry.currency !== statementLine.currency) return [];
    if (asBigInt(entry.amountMinor, "ledger amountMinor") !== amount) return [];
    const ledgerDate = Date.parse(`${entry.date}T00:00:00Z`);
    if (!Number.isFinite(ledgerDate)) return [];
    const dayDifference = Math.abs(statementDate - ledgerDate) / 86400000;
    if (dayDifference > dateToleranceDays) return [];
    const ledgerRef = normalizeRef(entry.reference);
    const referenceAgrees = statementRef.length > 0 && ledgerRef.length > 0 && statementRef === ledgerRef;
    return [{
      ledgerEntryId: entry.id,
      matchType: referenceAgrees ? "amount_date_reference_candidate" : "amount_date_candidate",
      amountMinor: amount.toString(),
      currency: statementLine.currency,
      dayDifference,
      referenceAgrees,
      requiresHumanConfirmation: true,
    }];
  }).sort((a, b) => Number(b.referenceAgrees) - Number(a.referenceAgrees) || a.dayDifference - b.dayDifference);
}
