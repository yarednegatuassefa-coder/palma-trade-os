import test from "node:test";
import assert from "node:assert/strict";
import { decodeBackup, encodeBackup, BACKUP_FORMAT, BACKUP_VERSION } from "../src/lib/backup.ts";

const row = { id: "r1", date: "2026-12-01", zone: "Merkato", kind: "retailer", name: "RET-001", sku: "Laundry detergent powder", status: "Observed purchase", qty: 4, price: 12.5, cost: 0, notes: "redacted evidence reference" };

test("versioned backup round-trips with deterministic timestamp", () => {
  const encoded = encodeBackup({ category: "Test category", rows: [row] }, "2026-12-08T12:00:00.000Z");
  const parsed = JSON.parse(encoded);
  assert.equal(parsed.format, BACKUP_FORMAT);
  assert.equal(parsed.version, BACKUP_VERSION);
  assert.deepEqual(decodeBackup(parsed), { category: "Test category", rows: [row] });
});

test("accepts a complete valid pre-versioned backup", () => {
  assert.deepEqual(decodeBackup({ category: "Legacy", rows: [row] }), { category: "Legacy", rows: [row] });
});

test("rejects unsupported versions and malformed records", () => {
  assert.throws(() => decodeBackup({ format: BACKUP_FORMAT, version: 2, exportedAt: "2026-12-08T12:00:00Z", category: "x", rows: [] }), /Unsupported backup version/);
  assert.throws(() => decodeBackup({ category: "x", rows: [{ ...row, price: Infinity }] }), /invalid price/);
  assert.throws(() => decodeBackup({ category: "x", rows: [{ ...row, kind: "unknown" }] }), /invalid kind/);
});

test("rejects invalid documents without producing partial data", () => {
  assert.throws(() => decodeBackup(null), /JSON object/);
  assert.throws(() => decodeBackup({ format: BACKUP_FORMAT, version: BACKUP_VERSION, exportedAt: "bad", category: "x", rows: [] }), /timestamp/);
  assert.throws(() => decodeBackup({ category: "x", rows: [{ ...row }, { ...row, qty: -1 }] }), /invalid qty/);
});
