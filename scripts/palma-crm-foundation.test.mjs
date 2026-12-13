import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const catalog = JSON.parse(readFileSync(new URL("../src/lib/platform/server/permission-catalog.json", import.meta.url), "utf8"));
const sql = readFileSync(new URL("../supabase/proposals/palma_crm_customer_360_v1.sql", import.meta.url), "utf8");
const registrySql = readFileSync(new URL("../supabase/proposals/palma_core_permission_registry_v1.sql", import.meta.url), "utf8");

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

test("CRM row policies apply explicit deny precedence", () => {
  for (const policy of ["crm_accounts_read", "crm_contacts_read", "crm_account_contacts_read", "crm_audit_read"]) {
    const start = sql.indexOf(`CREATE POLICY ${policy}`);
    assert.notEqual(start, -1, `missing ${policy}`);
    const next = sql.indexOf("CREATE POLICY ", start + 1);
    const body = sql.slice(start, next === -1 ? sql.length : next);
    assert.match(body, /effect='deny'/, `${policy} must deny when an explicit deny exists`);
    assert.match(body, /palma_permission_revocations/, `${policy} must exclude revoked grants`);
  }
});
