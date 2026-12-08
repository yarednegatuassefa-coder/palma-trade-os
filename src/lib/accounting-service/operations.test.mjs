import test from "node:test";
import assert from "node:assert/strict";
import {
  createClientAccount, assertClientScope, createMonthlyClose, updateCloseTask,
  approveJournalProposal, authorizeTaxFiling, assessMonthlyClose,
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
  assert.throws(() => updateCloseTask(close, "collect_documents", { status: "completed", evidenceIds: [] }, { userId: "op1", role: "operator" }), /evidence/);
  updateCloseTask(close, "collect_documents", { status: "completed", evidenceIds: ["doc-1"] }, { userId: "op1", role: "operator" });
  assert.equal(assessMonthlyClose(close).readyToClose, false);
});

test("journal approval enforces maker-checker separation", () => {
  const proposal = { balanced: true, status: "proposed" };
  assert.throws(() => approveJournalProposal({ preparerId: "same", approverId: "same", proposal, accountingPeriodOpen: true }), /distinct/);
  assert.equal(approveJournalProposal({ preparerId: "maker", approverId: "checker", proposal, accountingPeriodOpen: true }).posted, false);
});

test("tax filing requires three people, approved rules and complete evidence", () => {
  const args = {
    preparerId: "a", reviewerId: "b", submitterId: "c",
    approvedRuleIds: ["vat-rule-v1"],
    filingPackage: { id: "filing-1", complete: true, evidenceComplete: true },
  };
  assert.equal(authorizeTaxFiling(args).status, "authorized_for_external_submission");
  assert.throws(() => authorizeTaxFiling({ ...args, submitterId: "b" }), /three distinct/);
  assert.throws(() => authorizeTaxFiling({ ...args, approvedRuleIds: [] }), /approved/);
});
