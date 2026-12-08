import test from "node:test";
import assert from "node:assert/strict";
import {
  createClientAccount, assertClientScope, createMonthlyClose, updateCloseTask,
  approveJournalProposal, authorizeTaxFiling, assessMonthlyClose, finalizeMonthlyClose,
} from "./operations.mjs";

const client = { ...createClientAccount({
  clientId: "client_001", legalName: "Example Trading PLC",
  entityType: "private_company", baseCurrency: "ETB",
  serviceModules: ["bookkeeping", "tax", "inventory"],
}), engagementStatus: "active" };

test("creates an isolated Ethiopia client engagement", () => {
  assert.equal(client.baseCurrency, "ETB");
  assert.throws(() => assertClientScope(["client_002"], "client_001"), /Cross-client/);
  assert.equal(assertClientScope(["client_001"], "client_001"), true);
});

test("monthly close requires evidence for every completed task", () => {
  const close = createMonthlyClose(client, "2026-11");
  assert.throws(() => updateCloseTask(close, "collect_documents", { status: "completed", evidenceIds: [] }, { userId: "client1", role: "client" }), /evidence/);
  updateCloseTask(close, "collect_documents", { status: "completed", evidenceIds: ["doc-1"] }, { userId: "client1", role: "client" });
  assert.equal(assessMonthlyClose(close).readyToClose, false);
});

test("journal approval enforces maker-checker separation", () => {
  const proposal = { balanced: true, status: "proposed", evidenceComplete: true, accountMappingApproved: true };
  assert.throws(() => approveJournalProposal({ preparerId: "same", approverId: "same", proposal, accountingPeriodOpen: true }), /distinct/);
  assert.equal(approveJournalProposal({ preparerId: "maker", approverId: "checker", proposal, accountingPeriodOpen: true }).posted, false);
});

test("tax filing requires three people, approved rules and complete evidence", () => {
  const args = {
    preparerId: "a", reviewerId: "b", submitterId: "c",
    approvedRules: [{ id: "vat-rule-v1", status: "verified", applicability: "confirmed", effectiveFrom: "2026-01-01", effectiveTo: null }],
    filingPeriodStart: "2026-11-01", filingPeriodEnd: "2026-11-30",
    filingPackage: { id: "filing-1", complete: true, evidenceComplete: true },
  };
  assert.equal(authorizeTaxFiling(args).status, "authorized_for_external_submission");
  assert.throws(() => authorizeTaxFiling({ ...args, submitterId: "b" }), /three distinct/);
  assert.throws(() => authorizeTaxFiling({ ...args, approvedRules: [] }), /verified/);
});

test("monthly close cannot be finalized while tasks remain incomplete", () => {
  const close = createMonthlyClose(client, "2026-10");
  assert.throws(() => finalizeMonthlyClose(close, { userId: "approver", role: "approver" }), /incomplete/);
});
