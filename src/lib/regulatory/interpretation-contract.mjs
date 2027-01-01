const ALLOWED_CONFIDENCE = new Set(["low", "medium", "high"]);
const ALLOWED_STATUSES = new Set(["draft", "needs_legal_review", "reviewed", "rejected"]);

export function validateInterpretation(result, sourceDocument) {
  const errors = [];
  if (!result || typeof result !== "object" || Array.isArray(result)) {
    return { valid: false, errors: ["Interpretation must be an object"] };
  }
  if (typeof result.summary !== "string" || !result.summary.trim()) errors.push("summary is required");
  if (!Array.isArray(result.affectedModules)) errors.push("affectedModules must be an array");
  if (!Array.isArray(result.obligations)) errors.push("obligations must be an array");
  if (!Array.isArray(result.uncertainties) || result.uncertainties.length === 0) {
    errors.push("uncertainties must be explicit, including when none are identified");
  }
  if (!ALLOWED_CONFIDENCE.has(result.confidence)) errors.push("confidence must be low, medium or high");
  if (!ALLOWED_STATUSES.has(result.status)) errors.push("status is invalid");
  if (result.activationAllowed !== false) errors.push("AI interpretation cannot authorize activation");
  if (!Array.isArray(result.citations) || result.citations.length === 0) errors.push("at least one source citation is required");
  for (const citation of result.citations ?? []) {
    if (citation.documentId !== sourceDocument?.documentId) errors.push("citation documentId does not match the source document");
    if (typeof citation.clauseNumber !== "string" || !citation.clauseNumber) errors.push("citation clauseNumber is required");
    if (typeof citation.quote !== "string" || citation.quote.length < 8 || citation.quote.length > 1200) {
      errors.push("citation quote must contain 8–1200 characters");
    }
    const clauses = sourceDocument?.clauses ?? [];
    if (!clauses.some(clause => clause.clauseNumber === citation.clauseNumber &&
      clause.text.includes(citation.quote))) errors.push("citation quote must be an exact excerpt from the extracted source clause");
  }
  for (const obligation of result.obligations ?? []) {
    if (!obligation || typeof obligation.description !== "string" ||
        !["proposed", "uncertain", "not_applicable"].includes(obligation.status)) {
      errors.push("each obligation needs a description and proposed/uncertain/not_applicable status");
    }
  }
  return { valid: errors.length === 0, errors };
}
