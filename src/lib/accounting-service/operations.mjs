const TASKS = [
  ["collect_documents", "Collect invoices, receipts, bank statements and payroll evidence", "client"],
  ["classify_transactions", "Categorise transactions and attach source evidence", "operator"],
  ["reconcile_banks", "Reconcile bank and cash accounts; resolve unmatched items", "operator"],
  ["reconcile_suppliers", "Reconcile supplier statements, invoices and payments", "operator"],
  ["review_inventory", "Review stock movements and inventory valuation", "operator"],
  ["prepare_journals", "Prepare proposed journals and exception schedules", "operator"],
  ["review_ledger", "Review trial balance, ledger and control accounts", "reviewer"],
  ["prepare_tax", "Prepare tax workpapers and filing schedules from approved rules", "operator"],
  ["review_tax", "Independently review tax workpapers and source-rule applicability", "reviewer"],
  ["prepare_reports", "Generate draft financial and management reports", "operator"],
  ["client_signoff", "Obtain client confirmation for outstanding matters", "client"],
  ["close_period", "Close the period after all mandatory gates pass", "approver"],
];

const ID = /^[a-zA-Z0-9][a-zA-Z0-9_-]{2,63}$/;
const MONTH = /^\d{4}-(0[1-9]|1[0-2])$/;

export function createClientAccount(input) {
  if (!input || !ID.test(input.clientId ?? "")) throw new Error("A stable clientId is required");
  if (!input.legalName?.trim()) throw new Error("Client legal name is required");
  if (!["sole_proprietor", "private_company", "partnership", "ngo", "other"].includes(input.entityType)) {
    throw new Error("Unsupported entityType");
  }
  if (!["ETB"].includes(input.baseCurrency)) throw new Error("Only ETB is enabled in this first Ethiopia service slice");
  if (!Array.isArray(input.serviceModules) || input.serviceModules.length === 0) {
    throw new Error("At least one service module is required");
  }
  return {
    clientId: input.clientId, legalName: input.legalName.trim(),
    entityType: input.entityType, jurisdiction: input.jurisdiction ?? "ET-FED",
    baseCurrency: "ETB", serviceModules: [...new Set(input.serviceModules)],
    engagementStatus: "pending_acceptance",
    dataResidency: input.dataResidency ?? "not_configured",
    createdAt: input.createdAt ?? new Date().toISOString(),
  };
}

export function assertClientScope(actorClientIds, requestedClientId) {
  if (!Array.isArray(actorClientIds) || !actorClientIds.includes(requestedClientId)) {
    throw new Error("Cross-client access denied");
  }
  return true;
}

export function createMonthlyClose(client, month) {
  if (!client?.clientId || !MONTH.test(month ?? "")) throw new Error("Valid client and YYYY-MM month are required");
  if (client.engagementStatus !== "active") throw new Error("Only active engagements can open a monthly close");
  const tasks = TASKS.filter(([key]) => {
    if (key === "review_inventory") return client.serviceModules.includes("inventory");
    if (key.startsWith("prepare_tax") || key === "review_tax") return client.serviceModules.includes("tax");
    return true;
  }).map(([taskId, title, ownerRole]) => ({
    taskId, title, ownerRole, status: "blocked",
    evidenceIds: [], completedBy: null, completedAt: null, reviewerId: null,
  }));
  return {
    closeId: `${client.clientId}:${month}`, clientId: client.clientId, month,
    status: "open", tasks, journalApprovals: [], filingApprovals: [],
    createdAt: new Date().toISOString(),
  };
}

export function updateCloseTask(close, taskId, update, actor) {
  const task = close.tasks.find(item => item.taskId === taskId);
  if (!task) throw new Error("Unknown close task");
  if (!actor?.userId || !actor?.role) throw new Error("Authenticated actor and role are required");
  if (update.status === "completed") {
    if (!Array.isArray(update.evidenceIds) || update.evidenceIds.length === 0) {
      throw new Error("A task cannot be completed without evidence references");
    }
    if (actor.role !== task.ownerRole) throw new Error("Only the task owner role can complete this task");
    if (task.taskId === "close_period" && !assessMonthlyClose(close).readyToClose) throw new Error("All other monthly close tasks must be completed first");
    task.status = "completed";
    task.evidenceIds = [...new Set(update.evidenceIds)];
    task.completedBy = actor.userId;
    task.completedAt = new Date().toISOString();
  } else if (update.status === "blocked" || update.status === "in_progress") {
    task.status = update.status;
  } else throw new Error("Unsupported task transition");
  return close;
}

export function approveJournalProposal({ preparerId, approverId, proposal, accountingPeriodOpen }) {
  if (!proposal?.balanced || proposal?.status !== "proposed" || proposal?.evidenceComplete !== true || proposal?.accountMappingApproved !== true) throw new Error("Only balanced proposed journals with complete evidence and approved account mapping can be approved");
  if (!preparerId || !approverId || preparerId === approverId) throw new Error("Independent preparer and approver identities must be distinct");
  if (accountingPeriodOpen !== true) throw new Error("Accounting period must be open");
  return { ...proposal, status: "approved", approvedBy: approverId, approvedAt: new Date().toISOString(), posted: false };
}

export function authorizeTaxFiling({ preparerId, reviewerId, submitterId, approvedRules, filingPeriodStart, filingPeriodEnd, filingPackage }) {
  if (!preparerId || !reviewerId || !submitterId ||
      new Set([preparerId, reviewerId, submitterId]).size !== 3) {
    throw new Error("Tax preparation, independent review and submission authorization require three distinct identities");
  }
  if (!Array.isArray(approvedRules) || approvedRules.length === 0 ||
      approvedRules.some(rule => rule.status !== "verified" || rule.applicability !== "confirmed" ||
        !rule.id || !rule.effectiveFrom || !filingPeriodStart || !filingPeriodEnd ||
        rule.effectiveFrom > filingPeriodEnd || (rule.effectiveTo && rule.effectiveTo < filingPeriodStart))) {
    throw new Error("Filing requires verified, effective-dated rules with confirmed applicability for the filing period");
  }
  if (!filingPackage?.complete || !filingPackage?.evidenceComplete) {
    throw new Error("Filing package and supporting evidence must be complete");
  }
  return {
    status: "authorized_for_external_submission",
    filingPackageId: filingPackage.id,
    approvedRuleIds: approvedRules.map(rule => rule.id),
    preparedBy: preparerId, reviewedBy: reviewerId, authorizedBy: submitterId,
    authorizedAt: new Date().toISOString(),
    submittedAt: null,
    externalReceiptId: null,
  };
}

export function assessMonthlyClose(close) {
  const incomplete = close.tasks.filter(task => task.status !== "completed").map(task => task.taskId);
  return {
    readyToClose: incomplete.length === 0,
    incompleteTaskIds: incomplete,
    taskCount: close.tasks.length,
    completedTaskCount: close.tasks.length - incomplete.length,
  };
}

export function finalizeMonthlyClose(close, actor) {
  if (!actor?.userId || actor.role !== "approver") throw new Error("An authorized approver is required to close the period");
  if (close.status !== "open") throw new Error("Only an open period can be closed");
  const assessment = assessMonthlyClose(close);
  if (!assessment.readyToClose) throw new Error("Monthly close has incomplete tasks");
  close.status = "closed";
  close.closedBy = actor.userId;
  close.closedAt = new Date().toISOString();
  return close;
}
