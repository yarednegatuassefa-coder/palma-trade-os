/**
 * Palma regulatory rule registry.
 *
 * Registry entries are evidence records, not legal interpretations. Only a
 * reviewed, approved rule with a source and effective date can be evaluated.
 * This module intentionally contains no tax rates, filing thresholds or legal
 * conclusions.
 */

const STATUSES = new Set(["unverified", "pending_validation", "verified", "superseded", "repealed"]);
const ISO_DATE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;

function validDate(value, label) {
  if (typeof value !== "string" || !ISO_DATE.test(value) ||
      Number.isNaN(Date.parse(`${value}T00:00:00Z`))) {
    throw new TypeError(`${label} must be a valid YYYY-MM-DD date`);
  }
}

export function validateRegulatoryRecord(record) {
  if (!record || typeof record !== "object") throw new TypeError("record is required");
  for (const field of ["id", "title", "instrumentType", "jurisdiction", "status"]) {
    if (typeof record[field] !== "string" || !record[field].trim()) {
      throw new TypeError(`${field} is required`);
    }
  }
  if (!STATUSES.has(record.status)) throw new RangeError("unsupported regulatory status");
  if (!Array.isArray(record.sourceUrls) || record.sourceUrls.length === 0 ||
      record.sourceUrls.some(url => typeof url !== "string" || !url.startsWith("https://"))) {
    throw new TypeError("at least one HTTPS source URL is required");
  }
  validDate(record.publishedOn, "publishedOn");
  if (record.effectiveFrom) validDate(record.effectiveFrom, "effectiveFrom");
  if (record.effectiveTo) validDate(record.effectiveTo, "effectiveTo");
  if (record.effectiveFrom && record.effectiveTo && record.effectiveTo < record.effectiveFrom) {
    throw new RangeError("effectiveTo cannot precede effectiveFrom");
  }
  if (record.status === "verified" &&
      (!record.effectiveFrom || !record.reviewedBy || !record.reviewedAt || !record.interpretation)) {
    throw new Error("verified records require effectiveFrom, reviewer, review timestamp and interpretation");
  }
  return Object.freeze({ ...record, sourceUrls: Object.freeze([...record.sourceUrls]) });
}

/**
 * Find records eligible for a transaction date. Pending/unverified sources are
 * returned as blocked evidence, never treated as an applicable legal rule.
 */
export function evaluateRegulatoryRecords(records, { jurisdiction, topic, transactionDate }) {
  if (!Array.isArray(records)) throw new TypeError("records must be an array");
  if (!jurisdiction || !topic) throw new TypeError("jurisdiction and topic are required");
  validDate(transactionDate, "transactionDate");

  const matching = records.filter(record =>
    record.jurisdiction === jurisdiction &&
    Array.isArray(record.topics) && record.topics.includes(topic) &&
    record.status !== "superseded" && record.status !== "repealed"
  );

  const applicable = [];
  const blocked = [];
  for (const raw of matching) {
    const record = validateRegulatoryRecord(raw);
    if (record.status !== "verified" || !record.effectiveFrom ||
        transactionDate < record.effectiveFrom ||
        (record.effectiveTo && transactionDate > record.effectiveTo)) {
      blocked.push({ id: record.id, status: record.status, reason: "not_verified_or_not_effective" });
      continue;
    }
    applicable.push(record);
  }
  return Object.freeze({
    jurisdiction,
    topic,
    transactionDate,
    applicable: Object.freeze(applicable),
    blocked: Object.freeze(blocked),
    requiresHumanReview: blocked.length > 0,
    mayCalculateObligation: applicable.length > 0 && blocked.length === 0,
  });
}
