import test from "node:test";
import assert from "node:assert/strict";
import { getPalmaDomainContract, listPalmaDomainContracts, validatePalmaDomainEvent } from "../src/lib/platform/domain-contracts.mjs";

const expected = ["core","connect","workflow","governance","documents","ai","erp","finance","commerce","crm","people","intelligence","analytics"];
const uuid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const validEvent = {
  contractVersion: 1,
  eventId: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
  eventType: "crm.opportunity.won.v1",
  sourceDomain: "crm",
  targetDomain: "commerce",
  companyId: uuid,
  actor: { type: "human", id: "user-123" },
  correlationId: uuid,
  causationId: null,
  idempotencyKey: "crm-opportunity-won-0001",
  occurredAt: "2026-12-13T10:00:00.000Z",
  sensitivity: "confidential",
  payload: { opportunityId: uuid, expectedValueMinor: 125000 }
};

test("PALMA domain contract registry covers all thirteen first-class domains exactly once", () => {
  const contracts = listPalmaDomainContracts();
  assert.deepEqual(contracts.map((contract) => contract.id).sort(), [...expected].sort());
  assert.equal(new Set(contracts.map((contract) => contract.id)).size, 13);
  for (const contract of contracts) {
    assert.ok(contract.responsibility.length > 20);
    assert.ok(contract.authoritativeRecords.length > 0);
    assert.ok(contract.commands.length > 0);
    assert.ok(contract.permissions.length > 0);
    assert.ok(Array.isArray(contract.prohibitedDirectWrites));
  }
});

test("every domain dependency references a registered domain and no domain depends on itself", () => {
  const ids = new Set(expected);
  for (const contract of listPalmaDomainContracts()) {
    for (const dependency of contract.dependsOn) {
      assert.ok(ids.has(dependency), `${contract.id} has unknown dependency ${dependency}`);
      assert.notEqual(contract.id, dependency);
    }
  }
});

test("CRM to Commerce is an explicit event boundary, not a shared-table write", () => {
  const crm = getPalmaDomainContract("crm");
  const commerce = getPalmaDomainContract("commerce");
  assert.ok(crm.publishes.includes("crm.opportunity.won.v1"));
  assert.ok(commerce.consumes.includes("crm.opportunity.won.v1"));
  assert.ok(crm.prohibitedDirectWrites.includes("commerce_quote_and_order_tables"));
});

test("Finance owns the authoritative ledger and other domains are prohibited from writing it", () => {
  const finance = getPalmaDomainContract("finance");
  const erp = getPalmaDomainContract("erp");
  const crm = getPalmaDomainContract("crm");
  assert.ok(finance.authoritativeRecords.includes("journal_entries"));
  assert.ok(erp.prohibitedDirectWrites.includes("finance_ledger_tables"));
  assert.ok(crm.prohibitedDirectWrites.includes("finance_invoice_and_ledger_tables"));
});

test("PALMA AI has no direct financial or legal authority", () => {
  const ai = getPalmaDomainContract("ai");
  assert.ok(ai.prohibitedDirectWrites.includes("all_financial_legal_and_business_authority_records"));
  assert.ok(ai.commands.includes("request_tool_execution"));
  assert.ok(ai.commands.includes("record_human_decision"));
});

test("event envelope accepts a versioned, tenant-scoped, attributable and idempotent event", () => {
  assert.deepEqual(validatePalmaDomainEvent(validEvent), { valid: true, errors: [] });
});

test("event envelope rejects unknown domains, missing tenant, weak idempotency and malformed actor", () => {
  const invalid = { ...validEvent, sourceDomain: "unknown", companyId: "", idempotencyKey: "short", actor: { type: "robot" } };
  const result = validatePalmaDomainEvent(invalid);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("sourceDomain")));
  assert.ok(result.errors.some((error) => error.includes("companyId")));
  assert.ok(result.errors.some((error) => error.includes("idempotencyKey")));
  assert.ok(result.errors.some((error) => error.includes("actor")));
});

test("event envelope rejects cross-domain self routing and unversioned event types", () => {
  const invalid = { ...validEvent, targetDomain: "crm", eventType: "opportunity_won" };
  const result = validatePalmaDomainEvent(invalid);
  assert.ok(result.errors.some((error) => error.includes("must differ")));
  assert.ok(result.errors.some((error) => error.includes("versioned")));
});

test("returned contracts are defensive copies and cannot mutate the registry", () => {
  const contract = getPalmaDomainContract("finance");
  contract.authoritativeRecords.push("fake_ledger");
  assert.ok(!getPalmaDomainContract("finance").authoritativeRecords.includes("fake_ledger"));
});
