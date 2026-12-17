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
  created_at?: string;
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

export interface SupplierQuotePriceRange {
  productId: string;
  recordedQuoteCount: number;
  eligibleQuoteCount: number;
  comparableQuoteCount: number;
  supplierCount: number;
  supersededQuoteCount: number;
  excludedQuoteCount: number;
  unverifiedCount: number;
  minimumUnitPriceMinor: string | null;
  maximumUnitPriceMinor: string | null;
  spreadMinor: string;
  spreadBasisPoints: string;
  spreadPercent: string;
  comparisonReady: boolean;
  currency: "ETB";
  requiresHumanReview: true;
  supplierRankingProduced: false;
  purchaseRecommendationMade: false;
}
export interface SupplierQuotePriceSummary {
  asOfDate: string;
  productCount: number;
  comparableProductCount: number;
  groups: readonly SupplierQuotePriceRange[];
}
export function summarizeSupplierQuotePrices(options: {
  quotes?: AuditQuote[];
  asOfDate: string;
}): SupplierQuotePriceSummary;

