"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "../../lib/supabase/server";
import { resolvePalmaCompanyContext } from "../../lib/platform/server/principal";

export type CrmActionState = { ok: boolean; message: string };

async function authorizedClient(companyId: string) {
  if (!companyId || companyId.length > 80) return null;
  const context = await resolvePalmaCompanyContext(companyId);
  if (context.status !== "authorized") return null;
  return createClient();
}

export async function createCrmAccount(
  companyId: string,
  _previous: CrmActionState,
  formData: FormData,
): Promise<CrmActionState> {
  const displayName = String(formData.get("display_name") ?? "").trim();
  const accountType = String(formData.get("account_type") ?? "");
  const legalName = String(formData.get("legal_name") ?? "").trim();
  if (displayName.length < 2 || displayName.length > 240) return { ok: false, message: "Enter an account name between 2 and 240 characters." };
  if (!["organization", "individual"].includes(accountType)) return { ok: false, message: "Choose a valid account type." };
  if (accountType === "organization" && !legalName) return { ok: false, message: "A legal name is required for an organisation." };

  const db = await authorizedClient(companyId);
  if (!db) return { ok: false, message: "Your company access could not be verified. Refresh and sign in again." };
  const { error } = await db.rpc("palma_crm_create_account", {
    p_company_id: companyId,
    p_idempotency_key: crypto.randomUUID(),
    p_account_type: accountType,
    p_display_name: displayName,
    p_legal_name: legalName || null,
    p_owner_user_id: null,
    p_source: "manual",
  });
  if (error) return { ok: false, message: "Account was not created. The CRM schema or explicit account-creation permission may not yet be installed." };
  revalidatePath("/crm");
  return { ok: true, message: "Customer account created and audit event recorded." };
}

export async function createCrmContact(
  companyId: string,
  _previous: CrmActionState,
  formData: FormData,
): Promise<CrmActionState> {
  const fullName = String(formData.get("full_name") ?? "").trim();
  const email = String(formData.get("email") ?? "").trim();
  const phone = String(formData.get("phone") ?? "").trim();
  const jobTitle = String(formData.get("job_title") ?? "").trim();
  const preferredChannel = String(formData.get("preferred_channel") ?? "");
  if (fullName.length < 2 || fullName.length > 240) return { ok: false, message: "Enter a contact name between 2 and 240 characters." };
  if (email.length > 320 || phone.length > 80 || jobTitle.length > 160) return { ok: false, message: "One or more contact fields are too long." };
  if (preferredChannel && !["email", "phone", "sms", "whatsapp", "none"].includes(preferredChannel)) return { ok: false, message: "Choose a valid preferred channel." };

  const db = await authorizedClient(companyId);
  if (!db) return { ok: false, message: "Your company access could not be verified. Refresh and sign in again." };
  const { error } = await db.rpc("palma_crm_create_contact", {
    p_company_id: companyId,
    p_idempotency_key: crypto.randomUUID(),
    p_full_name: fullName,
    p_email: email || null,
    p_phone: phone || null,
    p_job_title: jobTitle || null,
    p_preferred_channel: preferredChannel || null,
  });
  if (error) return { ok: false, message: "Contact was not created. The CRM schema or explicit contact-creation permission may not yet be installed." };
  revalidatePath("/crm");
  return { ok: true, message: "Contact created and audit event recorded." };
}

export async function createCrmLead(
  companyId: string,
  _previous: CrmActionState,
  formData: FormData,
): Promise<CrmActionState> {
  const fullName = String(formData.get("full_name") ?? "").trim();
  const organisationName = String(formData.get("organisation_name") ?? "").trim();
  const email = String(formData.get("email") ?? "").trim();
  const phone = String(formData.get("phone") ?? "").trim();
  const source = String(formData.get("source") ?? "manual");
  if (fullName.length < 2 || fullName.length > 240) return { ok: false, message: "Enter a lead name between 2 and 240 characters." };
  if (email.length > 320 || phone.length > 80 || organisationName.length > 240) return { ok: false, message: "One or more lead fields are too long." };
  if (!["manual", "web_form", "referral", "event", "import", "integration"].includes(source)) return { ok: false, message: "Choose a valid lead source." };
  const db = await authorizedClient(companyId);
  if (!db) return { ok: false, message: "Your company access could not be verified. Refresh and sign in again." };
  const { error } = await db.rpc("palma_crm_create_lead", {
    p_company_id: companyId,
    p_idempotency_key: crypto.randomUUID(),
    p_full_name: fullName,
    p_organisation_name: organisationName || null,
    p_email: email || null,
    p_phone: phone || null,
    p_source: source,
    p_owner_user_id: null,
  });
  if (error) return { ok: false, message: "Lead was not created. The CRM pipeline schema or explicit lead-creation permission may not yet be released." };
  revalidatePath("/crm");
  return { ok: true, message: "Lead captured and audit event recorded." };
}

export async function qualifyCrmLead(
  companyId: string,
  _previous: CrmActionState,
  formData: FormData,
): Promise<CrmActionState> {
  const leadId = String(formData.get("lead_id") ?? "");
  const version = Number(formData.get("version"));
  const notes = String(formData.get("qualification_notes") ?? "").trim();
  if (!/^[0-9a-f-]{36}$/i.test(leadId) || !Number.isInteger(version) || version < 1) return { ok: false, message: "Lead reference is invalid. Refresh the list." };
  if (notes.length > 2000) return { ok: false, message: "Qualification notes must be 2,000 characters or fewer." };
  const db = await authorizedClient(companyId);
  if (!db) return { ok: false, message: "Your company access could not be verified. Refresh and sign in again." };
  const { error } = await db.rpc("palma_crm_qualify_lead", {
    p_company_id: companyId,
    p_lead_id: leadId,
    p_expected_version: version,
    p_qualification_notes: notes || null,
  });
  if (error) return { ok: false, message: "Lead was not qualified. Check its current status, version and explicit qualification permission." };
  revalidatePath("/crm");
  return { ok: true, message: "Lead qualified. No opportunity or order was created automatically." };
}
