import test from "node:test";
import assert from "node:assert/strict";
import {
  assertBalancedJournal,
  calculateMovingAverageCost,
  calculateConfiguredTax,
  calculatePayablesAging,
  findReconciliationCandidates,
} from "./ledger.mjs";

test("journal accepts balanced integer-santim entries", () => {
  assert.deepEqual(
    assertBalancedJournal([{ debitMinor: "12500" }, { creditMinor: 12500 }]),
    { balanced: true, debitMinor: "12500", creditMinor: "12500" },
  );
});

test("journal rejects imbalance, negative values and dual-sided lines", () => {
  assert.throws(() => assertBalancedJournal([{ debitMinor: 100, creditMinor: 0 }, { debitMinor: 0, creditMinor: 99 }]), /equal/);
  assert.throws(() => assertBalancedJournal([{ debitMinor: -1 }, { creditMinor: 1 }]), /negative/);
  assert.throws(() => assertBalancedJournal([{ debitMinor: 1, creditMinor: 1 }, { creditMinor: 2 }]), /either/);
});

test("moving weighted-average cost uses integer arithmetic and rounds half up", () => {
  const result = calculateMovingAverageCost({
    openingQuantityMilli: 1000,
    openingValueMinor: 10000,
    receiptQuantityMilli: 1000,
    receiptUnitCostMinor: 12000,
  });
  assert.equal(result.weightedAverageUnitCostMinor, "11000");
  assert.equal(result.inventoryValueMinor, "22000");
  assert.equal(result.currency, "ETB");
});

test("tax calculation refuses implicit or unapproved tax settings", () => {
  assert.throws(() => calculateConfiguredTax({
    taxableBaseMinor: 10000, rateBasisPoints: 1500, transactionDate: "2026-12-08",
  }), /Tax configuration requires/);
});

test("tax calculation requires effective-dated approved configuration", () => {
  const result = calculateConfiguredTax({
    taxableBaseMinor: 10000,
    rateBasisPoints: 1500,
    transactionDate: "2026-12-08",
    taxConfig: {
      jurisdiction: "ET",
      taxType: "TEST_ONLY",
      effectiveFrom: "2026-01-01",
      effectiveTo: null,
      authorityReference: "synthetic-test-config",
      approvedBy: "test-fixture",
    },
  });
  assert.equal(result.taxMinor, "1500");
  assert.equal(result.currency, "ETB");
  assert.throws(() => calculateConfiguredTax({
    taxableBaseMinor: 10000, rateBasisPoints: 1500, transactionDate: "2025-12-31",
    taxConfig: {
      jurisdiction: "ET", taxType: "TEST_ONLY", effectiveFrom: "2026-01-01",
      authorityReference: "synthetic-test-config", approvedBy: "test-fixture",
    },
  }), /No applicable/);
});

test("payables aging distinguishes settled, current and overdue balances", () => {
  assert.equal(calculatePayablesAging({ outstandingMinor: 0, dueDate: "2026-12-01", asOfDate: "2026-12-08" }).status, "settled");
  assert.equal(calculatePayablesAging({ outstandingMinor: 100, dueDate: "2026-12-10", asOfDate: "2026-12-08" }).status, "not_overdue");
  assert.equal(calculatePayablesAging({ outstandingMinor: 100, dueDate: "2026-12-01", asOfDate: "2026-12-08" }).overdueDays, 7);
});

test("bank reconciliation returns candidates but never confirms a match", () => {
  const candidates = findReconciliationCandidates(
    { amountMinor: "45000", currency: "ETB", date: "2026-12-08", reference: "CBE-123" },
    [
      { id: "a", amountMinor: "45000", currency: "ETB", date: "2026-12-07", reference: "CBE 123" },
      { id: "b", amountMinor: "45000", currency: "USD", date: "2026-12-08", reference: "CBE-123" },
      { id: "c", amountMinor: "45001", currency: "ETB", date: "2026-12-08", reference: "CBE-123" },
    ],
  );
  assert.equal(candidates.length, 1);
  assert.equal(candidates[0].ledgerEntryId, "a");
  assert.equal(candidates[0].requiresHumanConfirmation, true);
});
