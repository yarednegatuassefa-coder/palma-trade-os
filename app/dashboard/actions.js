"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { getWorkspace } from "@/lib/workspace";

function value(formData, name) {
  return String(formData.get(name) ?? "").trim();
}
function positiveNumber(formData, name, label) {
  const n = Number(value(formData, name));
  if (!Number.isFinite(n) || n <= 0) throw new Error(`${label} must be greater than zero.`);
  return n;
}
function requireRole(role, allowed) {
  if (!allowed.includes(role)) throw new Error("Your Palma role does not permit this action.");
}

export async function createRetailerInterview(formData) {
  const { supabase, userId, membership, company } = await getWorkspace();
  requireRole(membership.role, ["founder_a", "founder_b", "sales", "operations"]);
  const retailerCode = value(formData, "retailer_code").toUpperCase();
  if (!/^RET-[0-9]{3,6}$/.test(retailerCode)) throw new Error("Use an anonymous retailer code such as RET-001.");
  const productName = value(formData, "product_name");
  const specification = value(formData, "specification");
  const unit = value(formData, "unit");
  const evidenceGrade = value(formData, "evidence_grade");
  if (!productName || !specification || !unit || !["A", "B", "C"].includes(evidenceGrade)) {
    throw new Error("Complete the product specification, unit and evidence grade.");
  }

  let { data: retailer, error } = await supabase
    .from("counterparties")
    .select("id")
    .eq("company_id", company.id)
    .eq("kind", "retailer")
    .eq("legal_name", retailerCode)
    .maybeSingle();
  if (error) throw error;

  if (!retailer) {
    const created = await supabase.from("counterparties").insert({
      company_id: company.id,
      kind: "retailer",
      legal_name: retailerCode,
      status: "prospect",
    }).select("id").single();
    if (created.error) throw created.error;
    retailer = created.data;
  }

  const notes = [
    `Evidence grade: ${evidenceGrade}`,
    `Redacted source record reviewed: ${value(formData, "document_seen") || "not stated"}`,
    `Follow-up permission: ${value(formData, "follow_up_permission") || "not stated"}`,
    value(formData, "evidence_notes"),
  ].filter(Boolean).join("\n");

  const { error: insertError } = await supabase.from("retailer_interviews").insert({
    company_id: company.id,
    retailer_id: retailer.id,
    interviewer: userId,
    interview_date: value(formData, "interview_date"),
    products_bought: [{ name: productName, specification, unit }],
    quantities: {
      cycle_1: value(formData, "cycle_1"),
      cycle_2: value(formData, "cycle_2"),
      cycle_3: value(formData, "cycle_3"),
    },
    price_points: {
      last_price: value(formData, "last_price"),
      currency: "ETB",
      delivery_cost: value(formData, "delivery_cost"),
      tax_basis: value(formData, "tax_basis") || "unknown",
    },
    buying_frequency: value(formData, "buying_frequency"),
    current_supplier: value(formData, "current_supplier"),
    pain_points: value(formData, "pain_points"),
    willingness_to_trial: value(formData, "willingness_to_trial") === "yes",
    evidence_grade: evidenceGrade,
    document_seen: value(formData, "document_seen") === "yes",
    follow_up_permission: value(formData, "follow_up_permission") === "yes",
    evidence_notes: notes,
  });
  if (insertError) throw insertError;
  revalidatePath("/dashboard");
  revalidatePath("/dashboard/retailers");
  redirect("/dashboard/retailers?saved=1");
}

export async function createSupplier(formData) {
  const { supabase, membership, company } = await getWorkspace();
  requireRole(membership.role, ["founder_a", "founder_b", "operations", "finance"]);
  const legalName = value(formData, "legal_name");
  if (legalName.length < 2) throw new Error("Supplier name is required.");
  const { error } = await supabase.from("counterparties").insert({
    company_id: company.id,
    kind: "supplier",
    legal_name: legalName,
    trading_name: value(formData, "trading_name") || null,
    status: "prospect",
    notes: "Created as a prospect. Licence, TIN and product compliance remain unverified.",
  });
  if (error) throw error;
  revalidatePath("/dashboard/sourcing");
  redirect("/dashboard/sourcing?supplier_saved=1");
}

export async function createProduct(formData) {
  const { supabase, membership, company } = await getWorkspace();
  requireRole(membership.role, ["founder_a", "founder_b", "operations", "finance"]);
  const sku = value(formData, "sku").toUpperCase();
  const name = value(formData, "name");
  const unit = value(formData, "unit");
  if (!sku || !name || !unit) throw new Error("SKU, product name and unit are required.");
  const { error } = await supabase.from("products").insert({
    company_id: company.id,
    sku,
    name,
    category: value(formData, "category") || null,
    unit,
    reorder_level: Number(value(formData, "reorder_level") || 0),
    active: true,
  });
  if (error) throw error;
  revalidatePath("/dashboard/sourcing");
  revalidatePath("/dashboard/inventory");
  redirect("/dashboard/sourcing?product_saved=1");
}

export async function createSupplierQuote(formData) {
  const { supabase, membership, company } = await getWorkspace();
  requireRole(membership.role, ["founder_a", "founder_b", "operations", "finance"]);
  const supplierId = value(formData, "supplier_id");
  const productId = value(formData, "product_id");
  const cost = positiveNumber(formData, "quoted_unit_cost", "Quoted unit cost");
  const delivery = Number(value(formData, "delivery_cost") || 0);
  const minQty = Number(value(formData, "minimum_order_qty") || 0);
  const lead = Number(value(formData, "lead_time_days") || 0);
  if (!supplierId || !productId || delivery < 0 || minQty < 0 || lead < 0) {
    throw new Error("Select a supplier and product, and enter valid quotation terms.");
  }
  const { error } = await supabase.from("supplier_quotes").insert({
    company_id: company.id,
    supplier_id: supplierId,
    product_id: productId,
    quoted_unit_cost: cost,
    currency: "ETB",
    minimum_order_qty: minQty || null,
    lead_time_days: lead || null,
    quote_valid_until: value(formData, "quote_valid_until") || null,
    delivery_cost: delivery,
    payment_terms: value(formData, "payment_terms") || null,
    source_document: value(formData, "quote_reference") || null,
    verified: false,
  });
  if (error) throw error;
  revalidatePath("/dashboard/sourcing");
  redirect("/dashboard/sourcing?quote_saved=1");
}

export async function createPurchaseRequest(formData) {
  const { supabase, userId, membership, company } = await getWorkspace();
  requireRole(membership.role, ["founder_a", "founder_b", "operations", "sales"]);
  const purpose = value(formData, "purpose");
  const estimatedTotal = positiveNumber(formData, "estimated_total", "Estimated total");
  if (purpose.length < 8) throw new Error("Describe the business purpose in at least eight characters.");
  const { error } = await supabase.from("purchase_requests").insert({
    company_id: company.id,
    requested_by: userId,
    purpose,
    estimated_total: estimatedTotal,
    currency: "ETB",
    status: "submitted",
  });
  if (error) throw error;
  revalidatePath("/dashboard/procurement");
  redirect("/dashboard/procurement?request_saved=1");
}
