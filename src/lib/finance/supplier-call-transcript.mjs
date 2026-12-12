const MAX_SEGMENTS = 2_000;
const MAX_TRANSCRIPT_CHARS = 60_000;
const MAX_TERMS_CHARS = 240;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

const PRIVATE_PATTERNS = [
  /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i,
  /(?:\+?\d[\d ()-]{7,}\d)/,
  /\b(?:password|api[_ -]?key|secret|access token)\s*[:=]\s*\S+/i,
  /\b(?:bank account|account number|card number|IBAN)\s*[:=]?\s*[A-Z0-9 -]{6,}/i,
];

function text(value, field, max = 160) {
  if (typeof value !== "string" || !value.trim() || value.trim().length > max) {
    throw new Error("invalid_" + field);
  }
  return value.trim();
}
function integer(value, field, { min = 0, max = Number.MAX_SAFE_INTEGER } = {}) {
  const number = typeof value === "string" && /^\d+$/.test(value) ? Number(value) : value;
  if (!Number.isSafeInteger(number) || number < min || number > max) throw new Error("invalid_" + field);
  return number;
}
function hasPrivateData(value) {
  return PRIVATE_PATTERNS.some((pattern) => pattern.test(value));
}

/**
 * Validates a supplier-call transcript as internal procurement evidence.
 * It performs no recording, network request, provider call or persistence.
 */
export function validateSupplierCallTranscript({ transcript, provenance } = {}) {
  if (!transcript || typeof transcript !== "object" || !Array.isArray(transcript.segments)) {
    throw new Error("invalid_transcript");
  }
  const sourceId = text(provenance?.sourceId, "source_id");
  const supplierId = text(provenance?.supplierId, "supplier_id");
  const staffActorId = text(provenance?.staffActorId, "staff_actor_id");
  const provider = text(provenance?.provider, "provider", 80);
  const model = text(provenance?.model, "model", 120);
  if (!["supplier_call_recording", "manual_supplier_call_note"].includes(provenance?.sourceKind)) {
    throw new Error("unsupported_source_kind");
  }
  if (provenance.sourceKind === "supplier_call_recording" &&
      (typeof provenance.consentReference !== "string" || !provenance.consentReference.trim())) {
    throw new Error("recorded_supplier_call_requires_consent");
  }
  if (typeof provenance?.createdAt !== "string" || !Number.isFinite(Date.parse(provenance.createdAt))) {
    throw new Error("invalid_created_at");
  }
  if (transcript.segments.length < 1 || transcript.segments.length > MAX_SEGMENTS) {
    throw new Error("invalid_segment_count");
  }
  let previousStart = -1;
  const segments = transcript.segments.map((segment, index) => {
    if (!segment || !Number.isSafeInteger(segment.startMs) || !Number.isSafeInteger(segment.endMs) ||
        segment.startMs < 0 || segment.endMs <= segment.startMs || segment.startMs < previousStart ||
        typeof segment.text !== "string" || !segment.text.trim() || segment.text.length > 3_000) {
      throw new Error("invalid_segment_" + index);
    }
    previousStart = segment.startMs;
    return { startMs: segment.startMs, endMs: segment.endMs, text: segment.text.trim() };
  });
  const combined = segments.map((segment) => segment.text).join("\n");
  if (combined.length > MAX_TRANSCRIPT_CHARS) throw new Error("transcript_too_large");
  if (hasPrivateData(combined)) throw new Error("private_data_requires_redaction");
  return Object.freeze({
    status: "transcript_pending_quote_review",
    provenance: Object.freeze({
      sourceId, supplierId, staffActorId, sourceKind: provenance.sourceKind,
      consentReference: provenance.consentReference?.trim() || null,
      provider, model, createdAt: new Date(provenance.createdAt).toISOString(),
    }),
    language: typeof transcript.language === "string" ? transcript.language.slice(0, 24) : null,
    durationMs: Number.isSafeInteger(transcript.durationMs) && transcript.durationMs > 0
      ? transcript.durationMs : null,
    segments,
    requiresHumanReview: true,
    verified: false,
  });
}

/**
 * Validates extracted quotation facts against operator-selected supplier/product context.
 * All money is integer ETB santim; quantities are integer milli-units.
 * The result is evidence-only and cannot approve, create a PO or pay a supplier.
 */
export function validateSupplierQuoteDraft(output, context = {}) {
  if (!output || typeof output !== "object" || Array.isArray(output)) {
    return { ok: false, code: "invalid_output" };
  }
  const supplierId = context.supplierId;
  const sourceId = context.sourceId;
  const allowedProductIds = new Set(Array.isArray(context.allowedProductIds) ? context.allowedProductIds : []);
  if (typeof supplierId !== "string" || !supplierId || typeof sourceId !== "string" || !sourceId) {
    return { ok: false, code: "missing_trusted_context" };
  }
  if (output.supplierId !== supplierId) return { ok: false, code: "supplier_context_mismatch" };
  if (output.sourceId !== sourceId) return { ok: false, code: "source_context_mismatch" };
  if (!allowedProductIds.has(output.productId)) return { ok: false, code: "product_not_in_selected_context" };
  if (output.currency !== "ETB") return { ok: false, code: "unsupported_currency" };
  if (output.humanReviewRequired !== true || output.verified !== false) {
    return { ok: false, code: "review_and_unverified_flags_required" };
  }
  let quotedUnitCostMinor, deliveryCostMinor, minimumOrderQuantityMilli, leadTimeDays;
  try {
    quotedUnitCostMinor = integer(output.quotedUnitCostMinor, "quoted_unit_cost_minor", { min: 1 });
    deliveryCostMinor = integer(output.deliveryCostMinor ?? 0, "delivery_cost_minor");
    minimumOrderQuantityMilli = output.minimumOrderQuantityMilli == null
      ? null : integer(output.minimumOrderQuantityMilli, "minimum_order_quantity_milli", { min: 1 });
    leadTimeDays = output.leadTimeDays == null ? null : integer(output.leadTimeDays, "lead_time_days", { max: 3_650 });
  } catch (error) {
    return { ok: false, code: error.message };
  }
  const quoteValidUntil = output.quoteValidUntil ?? null;
  if (quoteValidUntil !== null && (typeof quoteValidUntil !== "string" ||
      !ISO_DATE.test(quoteValidUntil) || !Number.isFinite(Date.parse(quoteValidUntil)))) {
    return { ok: false, code: "invalid_quote_valid_until" };
  }
  if (output.paymentTerms != null && typeof output.paymentTerms !== "string") {
    return { ok: false, code: "invalid_payment_terms" };
  }
  const paymentTerms = output.paymentTerms == null ? null : output.paymentTerms.trim();
  if (paymentTerms !== null && (paymentTerms.length > MAX_TERMS_CHARS || hasPrivateData(paymentTerms))) {
    return { ok: false, code: "invalid_payment_terms" };
  }
  return {
    ok: true,
    draft: Object.freeze({
      supplierId, productId: output.productId, sourceId,
      quotedUnitCostMinor, deliveryCostMinor, minimumOrderQuantityMilli,
      leadTimeDays, quoteValidUntil, paymentTerms,
      currency: "ETB", verified: false, humanReviewRequired: true,
      status: "unverified_evidence",
    }),
  };
}
