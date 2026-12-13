import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const catalog = JSON.parse(readFileSync(new URL("../src/lib/platform/server/permission-catalog.json", import.meta.url), "utf8"));
const sql = readFileSync(new URL("../supabase/proposals/palma_crm_customer_360_v1.sql", import.meta.url), "utf8");
const registrySql = readFileSync(new URL("../supabase/proposals/palma_core_permission_registry_v1.sql", import.meta.url), "utf8");
const pipelineSql = readFileSync(new URL("../supabase/proposals/palma_crm_pipeline_v1.sql", import.meta.url), "utf8");
const serviceSql = readFileSync(new URL("../supabase/proposals/palma_crm_service_consent_v1.sql", import.meta.url), "utf8");

test("CRM permission catalogue is namespaced and contains no implicit role grants", () => {
  const crm = catalog.filter((permission) => permission.id.startsWith("crm."));
  assert.ok(crm.length >= 20);
  assert.equal(new Set(crm.map((permission) => permission.id)).size, crm.length);
  assert.ok(crm.every((permission) => permission.implementationStatus === "catalog_only_no_role_grants"));
  for (const permission of crm) {
    assert.ok(registrySql.includes(`('${permission.id}',`), `missing SQL seed for ${permission.id}`);
  }
});

test("customer 360 schema is tenant-scoped and preserves contact/account ownership", () => {
  for (const table of ["crm_accounts", "crm_contacts", "crm_account_contacts", "crm_duplicate_candidates", "crm_audit_events", "crm_command_receipts"]) {
    assert.ok(sql.includes(`CREATE TABLE public.${table}`), `missing ${table}`);
  }
  assert.match(sql, /FOREIGN KEY \(account_id, company_id\) REFERENCES public\.crm_accounts\(id, company_id\)/);
  assert.match(sql, /FOREIGN KEY \(contact_id, company_id\) REFERENCES public\.crm_contacts\(id, company_id\)/);
  assert.match(sql, /CREATE UNIQUE INDEX crm_one_primary_contact_per_account/);
});

test("CRM commands bind actors to auth.uid, explicit permissions and company policy serialization", () => {
  assert.match(sql, /v_actor uuid := auth\.uid\(\)/);
  assert.match(sql, /palma_crm_assert_permission\(p_company_id, 'crm\.account\.create'\)/);
  assert.match(sql, /palma_crm_assert_permission\(p_company_id, 'crm\.contact\.create'\)/);
  assert.match(sql, /FOR SHARE/);
  assert.match(sql, /Idempotency key reused with different payload/);
  assert.match(sql, /crm\.account\.created/);
  assert.match(sql, /crm\.contact\.created/);
  assert.match(sql, /crm\.contact\.linked/);
  assert.doesNotMatch(sql, /p_actor_id/);
});

test("CRM audit history is append-only and client table writes are not granted", () => {
  assert.match(sql, /crm_audit_events_immutable/);
  assert.match(sql, /BEFORE UPDATE OR DELETE ON public\.crm_audit_events/);
  assert.match(sql, /REVOKE ALL ON public\.crm_accounts, public\.crm_contacts/);
  assert.doesNotMatch(sql, /GRANT (INSERT|UPDATE|DELETE) ON public\.crm_(accounts|contacts)/);
});

test("CRM row policies use the shared explicit-grant reader with deny precedence", () => {
  for (const [policy, permission] of [["crm_accounts_read","crm.account.read"],["crm_contacts_read","crm.contact.read"],["crm_account_contacts_read","crm.relationship.read"],["crm_audit_read","audit.events.read"]]) {
    assert.ok(sql.includes(`CREATE POLICY ${policy}`), `missing ${policy}`);
    assert.ok(sql.includes(`palma_crm_can_read(company_id,'${permission}')`), `${policy} must use the shared permission reader`);
  }
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.palma_crm_can_read/);
  assert.match(sql, /d\.effect='deny'/);
  assert.match(sql, /palma_permission_revocations/);
});

test("CRM pipeline model preserves tenant references and append-only stage history", () => {
  for (const table of ["crm_pipelines", "crm_pipeline_stages", "crm_leads", "crm_opportunities", "crm_opportunity_stage_events", "crm_activities"]) {
    assert.ok(pipelineSql.includes(`CREATE TABLE public.${table}`), `missing ${table}`);
  }
  assert.match(pipelineSql, /FOREIGN KEY \(account_id, company_id\) REFERENCES public\.crm_accounts\(id, company_id\)/);
  assert.match(pipelineSql, /FOREIGN KEY \(lead_id, company_id\) REFERENCES public\.crm_leads\(id, company_id\)/);
  assert.match(pipelineSql, /crm_opportunity_stage_events_immutable/);
  assert.match(pipelineSql, /CRM opportunity stage history is append-only/);
});

test("lead, opportunity and activity commands use explicit permission checks and idempotency", () => {
  for (const permission of ["crm.lead.create", "crm.lead.qualify", "crm.opportunity.create", "crm.activity.create"]) {
    assert.ok(pipelineSql.includes(`palma_crm_assert_permission(p_company_id,'${permission}')`), `missing ${permission}`);
  }
  assert.match(pipelineSql, /Idempotency key reused with different payload/);
  assert.match(pipelineSql, /crm\.lead\.qualified/);
  assert.match(pipelineSql, /crm\.opportunity\.created/);
  assert.match(pipelineSql, /crm\.activity\.created/);
  assert.doesNotMatch(pipelineSql, /INSERT INTO public\.(sales_orders|invoices|journal_entries)/);
});

test("CRM service cases and consent evidence are tenant-scoped and append-only", () => {
  for (const table of ["crm_cases", "crm_case_events", "crm_consent_records", "crm_campaigns", "crm_campaign_audience"]) {
    assert.ok(serviceSql.includes(`CREATE TABLE public.${table}`), `missing ${table}`);
  }
  assert.match(serviceSql, /FOREIGN KEY \(consent_record_id,company_id\) REFERENCES public\.crm_consent_records\(id,company_id\)/);
  assert.match(serviceSql, /crm_consent_records_immutable/);
  assert.match(serviceSql, /crm_case_events_immutable/);
  assert.match(serviceSql, /crm\.case\.create/);
  assert.match(serviceSql, /crm\.case\.resolve/);
  assert.match(serviceSql, /crm\.consent\.read/);
  assert.match(serviceSql, /crm\.campaign\.read/);
  assert.match(serviceSql, /REVOKE ALL ON public\.crm_cases,public\.crm_case_events,public\.crm_consent_records/);
  assert.doesNotMatch(serviceSql, /send_campaign|campaign_send|provider_send/i);
});
