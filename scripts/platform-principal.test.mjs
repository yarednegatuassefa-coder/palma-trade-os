import test from "node:test";
import assert from "node:assert/strict";
import { parseActiveMemberships, findCompanyMembership, getAuthorizedCompanyIds } from "../src/lib/platform/server/membership-policy.mjs";

const companyA = "00000000-0000-4000-8000-000000000001";
const companyB = "00000000-0000-4000-8000-000000000002";

test("membership resolver accepts only known roles and active membership records", () => {
  assert.deepEqual(parseActiveMemberships([
    { company_id: companyA, role: "founder_a", active: true },
    { company_id: companyB, role: "read_only", active: false },
  ]), [{ company_id: companyA, role: "founder_a", active: true }]);
});

test("membership resolver fails closed on malformed rows or unknown roles", () => {
  assert.equal(parseActiveMemberships(null), null);
  assert.equal(parseActiveMemberships([{ company_id: companyA, role: "super_admin", active: true }]), null);
  assert.equal(parseActiveMemberships([{ company_id: companyA, role: "finance", active: "true" }]), null);
  assert.equal(parseActiveMemberships([{ company_id: "", role: "finance", active: true }]), null);
});

test("membership resolver rejects duplicate company memberships instead of guessing a role", () => {
  assert.equal(parseActiveMemberships([
    { company_id: companyA, role: "founder_a", active: true },
    { company_id: companyA, role: "finance", active: true },
  ]), null);
});

test("company lookup requires an exact active membership", () => {
  const memberships = parseActiveMemberships([
    { company_id: companyA, role: "founder_a", active: true },
  ]);
  assert.equal(findCompanyMembership(memberships, companyA).role, "founder_a");
  assert.equal(findCompanyMembership(memberships, companyB), null);
  assert.equal(findCompanyMembership(memberships, ""), null);
  assert.deepEqual(getAuthorizedCompanyIds(memberships), [companyA]);
});
