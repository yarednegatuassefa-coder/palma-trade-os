import { NextResponse } from "next/server";
import { auditSupplierQuotes } from "../../../../../../../lib/finance/procurement-evidence-audit.mjs";
import { resolvePalmaCompanyContext } from "../../../../../../../lib/platform/server/principal";
import { createClient } from "../../../../../../../lib/supabase/server";

export const dynamic = "force-dynamic";
export const revalidate = 0;

const PAGE_SIZE = 500;
const MAX_RECORDS = 5000;

function addisToday(): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Addis_Ababa",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date());
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return `${values.year}-${values.month}-${values.day}`;
}

function errorResponse(status: number, code: string, message: string) {
  return NextResponse.json(
    { ok: false, error: { code, message } },
    { status, headers: { "Cache-Control": "private, no-store" } },
  );
}

async function readCompanyRows<T>(
  queryFactory: () => {
    range: (from: number, to: number) => PromiseLike<{ data: T[] | null; error: { message: string } | null }>;
  },
): Promise<{ rows: T[]; error: string | null; tooMany: boolean }> {
  const rows: T[] = [];
  for (let from = 0; from < MAX_RECORDS; from += PAGE_SIZE) {
    const { data, error } = await queryFactory().range(from, from + PAGE_SIZE - 1);
    if (error) return { rows: [], error: error.message, tooMany: false };
    const page = data ?? [];
    rows.push(...page);
    if (page.length < PAGE_SIZE) return { rows, error: null, tooMany: false };
  }
  return { rows: [], error: null, tooMany: true };
}

export async function GET(
  _request: Request,
  context: { params: Promise<{ companyId: string }> },
) {
  const { companyId } = await context.params;
  if (!companyId || companyId.length > 128) {
    return errorResponse(400, "INVALID_COMPANY_ID", "A valid company identifier is required.");
  }

  let resolution;
  try {
    resolution = await resolvePalmaCompanyContext(companyId);
  } catch {
    return errorResponse(503, "IDENTITY_UNAVAILABLE", "PALMA could not verify identity and company membership.");
  }
  if (resolution.status === "unauthenticated") {
    return errorResponse(401, "UNAUTHENTICATED", "Sign in with an active PALMA account.");
  }
  if (resolution.status === "no-active-membership" || resolution.status === "company-not-authorized") {
    return errorResponse(403, "COMPANY_ACCESS_DENIED", "You do not have active access to this company.");
  }
  if (resolution.status === "company-not-authorized") {
    return errorResponse(403, "COMPANY_ACCESS_DENIED", "You do not have active access to this company.");
  }
  if (resolution.status === "authentication-unavailable" || resolution.status === "membership-unavailable") {
    return errorResponse(503, "IDENTITY_UNAVAILABLE", "PALMA could not verify identity and company membership.");
  }
  if (resolution.status !== "authorized") {
    return errorResponse(503, "IDENTITY_UNAVAILABLE", "PALMA could not verify identity and company membership.");
  }

  let db;
  try {
    db = await createClient();
  } catch {
    return errorResponse(503, "DATA_SERVICE_UNAVAILABLE", "The company data service is unavailable.");
  }

  const quotes = await readCompanyRows(() =>
    db.from("supplier_quotes")
      .select("id,supplier_id,product_id,quoted_unit_cost,currency,minimum_order_qty,lead_time_days,quote_valid_until,delivery_cost,source_document,verified")
      .eq("company_id", companyId)
      .order("id", { ascending: true }),
  );
  const suppliers = await readCompanyRows(() =>
    db.from("counterparties")
      .select("id,status")
      .eq("company_id", companyId)
      .eq("kind", "supplier")
      .order("id", { ascending: true }),
  );
  const products = await readCompanyRows(() =>
    db.from("products")
      .select("id")
      .eq("company_id", companyId)
      .eq("active", true)
      .order("id", { ascending: true }),
  );

  for (const result of [quotes, suppliers, products]) {
    if (result.tooMany) {
      return errorResponse(422, "DATASET_LIMIT_EXCEEDED", "The read-only audit is limited to 5,000 records per dataset. Narrow the dataset before retrying.");
    }
    if (result.error) {
      return errorResponse(503, "DATA_READ_FAILED", "PALMA could not load the complete company-scoped audit dataset.");
    }
  }

  try {
    const asOfDate = addisToday();
    const audit = auditSupplierQuotes({
      quotes: quotes.rows,
      suppliers: suppliers.rows,
      products: products.rows,
      asOfDate,
    });
    return NextResponse.json(
      {
        ok: true,
        data: {
          companyId,
          audit,
          scope: {
            quoteRecords: quotes.rows.length,
            supplierRecords: suppliers.rows.length,
            activeProductRecords: products.rows.length,
            completeWithinConfiguredLimit: true,
            supplierVerificationPerformed: false,
            purchaseRecommendationMade: false,
            purchaseAuthorized: false,
          },
        },
        meta: {
          apiVersion: "v1",
          operation: "procurement.quote_evidence_audit",
          generatedAt: new Date().toISOString(),
          asOfDate,
          timezone: "Africa/Addis_Ababa",
          readOnly: true,
          humanReviewRequired: true,
        },
      },
      { headers: { "Cache-Control": "private, no-store" } },
    );
  } catch {
    return errorResponse(500, "AUDIT_EXECUTION_FAILED", "The deterministic evidence audit could not be completed.");
  }
}
