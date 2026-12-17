export interface AuditQuote {
  id?: string;
  supplier_id?: string;
  product_id?: string;
  quoted_unit_cost?: string | number | null;
  currency?: string | null;
  minimum_order_qty?: string | number | null;
  lead_time_days?: string | number | null;
  quote_valid_until?: string | null;
  delivery_cost?: string | number | null;
  source_document?: string | null;
  verified?: boolean;
}
export interface AuditSupplier {
  id: string;
  status?: string | null;
}
export interface AuditProduct {
  id: string;
}
export interface SupplierQuoteAuditIssue {
  quoteId: string;
  supplierId: string;
  productId: string;
  code: string;
  severity: "blocker" | "review";
  message: string;
}
export interface SupplierQuoteAudit {
  asOfDate: string;
  quoteCount: number;
  cleanQuoteCount: number;
  affectedQuoteCount: number;
  issueCount: number;
  blockingCount: number;
  reviewCount: number;
  issues: readonly SupplierQuoteAuditIssue[];
  requiresHumanReview: true;
  supplierVerificationPerformed: false;
  purchaseRecommendationMade: false;
  purchaseAuthorized: false;
}
export function auditSupplierQuotes(options: {
  quotes?: AuditQuote[];
  suppliers?: AuditSupplier[];
  products?: AuditProduct[];
  asOfDate: string;
}): SupplierQuoteAudit;
