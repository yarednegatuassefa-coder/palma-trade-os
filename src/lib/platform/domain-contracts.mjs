const DOMAIN_CONTRACTS = [
  {
    id: "core", layer: "platform", owner: "core",
    responsibility: "Identity, tenancy, legal-entity context, shared master-data stewardship and permission resolution.",
    authoritativeRecords: ["human_and_service_identities", "company_memberships", "legal_entities", "organisation_units", "permission_catalogue", "policy_versions"],
    commands: ["resolve_principal", "manage_membership", "register_legal_entity", "propose_permission_change", "approve_permission_change", "revoke_permission"],
    permissions: ["core.identity.read", "core.membership.manage", "core.entity.manage", "core.permission.propose", "core.permission.approve", "core.permission.revoke"],
    publishes: ["core.membership.changed.v1", "core.legal_entity.changed.v1", "core.permission.changed.v1"],
    consumes: [],
    dependsOn: [],
    prohibitedDirectWrites: ["all_other_domain_authoritative_tables"]
  },
  {
    id: "connect", layer: "platform", owner: "connect",
    responsibility: "Versioned APIs, external connectors, webhook intake, delivery, retries and reconciliation.",
    authoritativeRecords: ["connector_registry", "credential_references", "webhook_receipts", "integration_jobs", "delivery_attempts", "dead_letter_records"],
    commands: ["register_connector", "rotate_credential_reference", "accept_signed_webhook", "retry_delivery", "reconcile_import"],
    permissions: ["connect.connector.read", "connect.connector.manage", "connect.webhook.accept", "connect.delivery.retry", "connect.import.reconcile"],
    publishes: ["connect.webhook.accepted.v1", "connect.delivery.failed.v1", "connect.import.reconciled.v1"],
    consumes: ["domain_events_from_registered_contracts"],
    dependsOn: ["core", "governance"],
    prohibitedDirectWrites: ["business_domain_records"]
  },
  {
    id: "workflow", layer: "platform", owner: "workflow",
    responsibility: "Durable process instances, task assignment, approval routing, timers, retries and escalation.",
    authoritativeRecords: ["workflow_definitions", "workflow_instances", "workflow_tasks", "approval_decisions", "workflow_timer_jobs"],
    commands: ["start_workflow", "claim_task", "complete_task", "record_approval", "cancel_workflow", "retry_workflow_step"],
    permissions: ["workflow.definition.manage", "workflow.instance.start", "workflow.task.claim", "workflow.task.complete", "workflow.approval.decide", "workflow.instance.cancel"],
    publishes: ["workflow.started.v1", "workflow.task.assigned.v1", "workflow.approval.recorded.v1", "workflow.completed.v1"],
    consumes: ["versioned_domain_events"],
    dependsOn: ["core", "governance", "connect"],
    prohibitedDirectWrites: ["source_domain_business_records"]
  },
  {
    id: "governance", layer: "platform", owner: "governance",
    responsibility: "Policy evaluation, segregation of duties, audit, risk, control evidence and remediation oversight.",
    authoritativeRecords: ["policy_definitions", "control_definitions", "audit_events", "risk_register", "control_attestations", "remediation_records"],
    commands: ["evaluate_policy", "record_audit_event", "open_risk", "attest_control", "assign_remediation", "close_remediation"],
    permissions: ["governance.policy.manage", "governance.audit.read", "governance.risk.manage", "governance.control.attest", "governance.remediation.manage"],
    publishes: ["governance.risk.opened.v1", "governance.control.attested.v1", "governance.remediation.changed.v1"],
    consumes: ["versioned_domain_events"],
    dependsOn: ["core", "documents"],
    prohibitedDirectWrites: ["source_domain_business_records", "posted_financial_records"]
  },
  {
    id: "documents", layer: "platform", owner: "documents",
    responsibility: "Private document metadata, object versions, integrity, retention, legal holds and authorised retrieval.",
    authoritativeRecords: ["document_records", "document_versions", "document_links", "retention_policies", "legal_holds", "access_receipts"],
    commands: ["register_document", "add_document_version", "link_document", "classify_document", "place_legal_hold", "request_authorized_download"],
    permissions: ["documents.document.read", "documents.document.create", "documents.document.classify", "documents.retention.manage", "documents.access.grant"],
    publishes: ["documents.document.registered.v1", "documents.document.versioned.v1", "documents.legal_hold.changed.v1"],
    consumes: ["versioned_domain_events"],
    dependsOn: ["core", "governance", "connect"],
    prohibitedDirectWrites: ["business_domain_records", "public_object_storage"]
  },
  {
    id: "ai", layer: "platform", owner: "ai",
    responsibility: "Model-independent AI runtime, scoped tools, evaluations, retrieval and human-authorised agent execution.",
    authoritativeRecords: ["model_registry", "prompt_versions", "agent_definitions", "tool_scopes", "evaluation_runs", "agent_execution_logs"],
    commands: ["register_model", "publish_prompt_version", "evaluate_agent", "request_tool_execution", "record_human_decision", "disable_agent"],
    permissions: ["ai.model.manage", "ai.agent.manage", "ai.evaluation.run", "ai.tool.request", "ai.execution.review"],
    publishes: ["ai.agent.execution.requested.v1", "ai.agent.execution.completed.v1", "ai.agent.disabled.v1"],
    consumes: ["approved_context_and_domain_events"],
    dependsOn: ["core", "governance", "documents", "connect"],
    prohibitedDirectWrites: ["all_financial_legal_and_business_authority_records"]
  },
  {
    id: "erp", layer: "business", owner: "erp",
    responsibility: "Procurement, suppliers, inventory, warehouses, assets, manufacturing, projects and operational execution.",
    authoritativeRecords: ["suppliers", "purchase_requisitions", "purchase_orders", "goods_receipts", "items", "stock_movements", "warehouses", "assets", "work_orders"],
    commands: ["create_purchase_requisition", "submit_purchase_requisition", "approve_purchase_order", "receive_goods", "record_stock_movement", "complete_work_order"],
    permissions: ["erp.procurement.create", "erp.procurement.submit", "erp.procurement.approve", "erp.receiving.record", "erp.inventory.move", "erp.operations.manage"],
    publishes: ["erp.purchase_order.approved.v1", "erp.goods_received.v1", "erp.stock_movement.recorded.v1", "erp.work_order.completed.v1"],
    consumes: ["commerce.fulfilment.requested.v1", "finance.payment.status_changed.v1", "workflow.approval.recorded.v1"],
    dependsOn: ["core", "governance", "workflow", "documents", "connect"],
    prohibitedDirectWrites: ["finance_ledger_tables", "crm_relationship_tables", "commerce_order_tables"]
  },
  {
    id: "finance", layer: "business", owner: "finance",
    responsibility: "The single authoritative accounting ledger per legal entity and accounting basis, AP, AR, treasury and close.",
    authoritativeRecords: ["chart_of_accounts", "accounting_periods", "journal_entries", "journal_lines", "subledger_balances", "bank_reconciliations", "payment_records", "tax_returns"],
    commands: ["prepare_journal", "approve_journal", "post_journal", "reverse_journal", "allocate_receipt", "reconcile_bank_statement", "close_period"],
    permissions: ["finance.journal.prepare", "finance.journal.approve", "finance.journal.post", "finance.journal.reverse", "finance.receipt.allocate", "finance.bank.reconcile", "finance.period.close"],
    publishes: ["finance.journal.posted.v1", "finance.payment.status_changed.v1", "finance.receipt.allocated.v1", "finance.period.closed.v1"],
    consumes: ["erp.goods_received.v1", "commerce.order.accepted.v1", "commerce.refund.approved.v1"],
    dependsOn: ["core", "governance", "workflow", "documents"],
    prohibitedDirectWrites: ["other_domain_authoritative_records", "posted_journal_mutation"]
  },
  {
    id: "commerce", layer: "business", owner: "commerce",
    responsibility: "Commercial offers, pricing, quotations, sales orders, channels, fulfilment orchestration, returns and refunds.",
    authoritativeRecords: ["product_catalogue", "price_lists", "quotes", "quote_revisions", "sales_orders", "order_lines", "fulfilment_requests", "returns", "refunds"],
    commands: ["create_quote", "revise_quote", "issue_quote", "accept_quote", "create_order_from_accepted_quote", "request_fulfilment", "approve_return", "approve_refund"],
    permissions: ["commerce.quote.create", "commerce.quote.issue", "commerce.quote.accept", "commerce.order.create", "commerce.fulfilment.request", "commerce.return.approve", "commerce.refund.approve"],
    publishes: ["commerce.quote.issued.v1", "commerce.order.accepted.v1", "commerce.fulfilment.requested.v1", "commerce.refund.approved.v1"],
    consumes: ["crm.opportunity.won.v1", "erp.stock_movement.recorded.v1", "finance.payment.status_changed.v1"],
    dependsOn: ["core", "crm", "erp", "finance", "governance", "workflow", "documents"],
    prohibitedDirectWrites: ["crm_opportunity_tables", "finance_ledger_tables", "erp_stock_movement_tables"]
  },
  {
    id: "crm", layer: "business", owner: "crm",
    responsibility: "Customer and contact relationships, lead qualification, opportunities, engagement, consent and service cases.",
    authoritativeRecords: ["customer_accounts", "contacts", "account_relationships", "leads", "opportunities", "activities", "consent_evidence", "service_cases"],
    commands: ["create_account", "create_contact", "capture_lead", "qualify_lead", "create_opportunity", "record_activity", "record_consent", "withdraw_consent", "open_service_case"],
    permissions: ["crm.account.manage", "crm.contact.manage", "crm.lead.capture", "crm.lead.qualify", "crm.opportunity.manage", "crm.activity.record", "crm.consent.record", "crm.case.manage"],
    publishes: ["crm.opportunity.won.v1", "crm.consent.changed.v1", "crm.service_case.opened.v1"],
    consumes: ["commerce.order.accepted.v1", "finance.receipt.allocated.v1"],
    dependsOn: ["core", "governance", "workflow", "documents", "connect"],
    prohibitedDirectWrites: ["commerce_quote_and_order_tables", "finance_invoice_and_ledger_tables", "erp_supplier_tables"]
  },
  {
    id: "people", layer: "business", owner: "people",
    responsibility: "Employee lifecycle, workforce structure, recruitment, time, leave, compensation, learning and payroll interfaces.",
    authoritativeRecords: ["employee_records", "positions", "employment_contracts", "recruitment_cases", "time_records", "leave_records", "compensation_records", "payroll_runs"],
    commands: ["hire_employee", "change_employment", "record_time", "request_leave", "approve_leave", "prepare_payroll", "approve_payroll"],
    permissions: ["people.employee.read", "people.employee.manage", "people.time.record", "people.leave.request", "people.leave.approve", "people.payroll.prepare", "people.payroll.approve"],
    publishes: ["people.employee.hired.v1", "people.leave.approved.v1", "people.payroll.approved.v1"],
    consumes: ["workflow.approval.recorded.v1", "finance.payment.status_changed.v1"],
    dependsOn: ["core", "governance", "workflow", "documents", "finance"],
    prohibitedDirectWrites: ["finance_ledger_tables", "core_identity_records"]
  },
  {
    id: "intelligence", layer: "intelligence", owner: "intelligence",
    responsibility: "Evidence-linked market, risk, regulatory and decision intelligence; includes Regulatory Intelligence.",
    authoritativeRecords: ["source_registry", "source_snapshots", "intelligence_observations", "regulatory_instruments", "regulatory_versions", "regulatory_obligations", "impact_assessments", "decision_briefs"],
    commands: ["register_source", "ingest_source_snapshot", "review_regulatory_instrument", "record_regulatory_interpretation", "map_obligation", "assess_regulatory_impact", "publish_decision_brief"],
    permissions: ["intelligence.source.manage", "intelligence.regulatory.review", "intelligence.obligation.manage", "intelligence.impact.assess", "intelligence.brief.publish"],
    publishes: ["intelligence.regulatory_change.reviewed.v1", "intelligence.obligation.approved.v1", "intelligence.impact.assessed.v1"],
    consumes: ["versioned_domain_events", "official_source_publications"],
    dependsOn: ["core", "documents", "governance", "connect", "workflow", "ai"],
    prohibitedDirectWrites: ["business_domain_authority_records", "legal_rule_activation_without_human_review"]
  },
  {
    id: "analytics", layer: "intelligence", owner: "analytics",
    responsibility: "Governed metrics, semantic definitions, data quality, lineage, reporting and analytical datasets.",
    authoritativeRecords: ["metric_definitions", "semantic_models", "data_products", "data_lineage", "quality_results", "report_definitions", "dashboard_definitions"],
    commands: ["define_metric", "publish_semantic_model", "run_data_quality_check", "publish_data_product", "generate_report"],
    permissions: ["analytics.metric.manage", "analytics.model.publish", "analytics.quality.run", "analytics.report.generate"],
    publishes: ["analytics.data_product.published.v1", "analytics.quality.failed.v1"],
    consumes: ["versioned_domain_events", "approved_domain_data_products"],
    dependsOn: ["core", "governance", "connect", "documents"],
    prohibitedDirectWrites: ["source_domain_authoritative_records"]
  }
];

const DOMAIN_IDS = Object.freeze(DOMAIN_CONTRACTS.map((contract) => contract.id));
const DOMAIN_ID_SET = new Set(DOMAIN_IDS);
const CONTRACTS_BY_ID = new Map(DOMAIN_CONTRACTS.map((contract) => [contract.id, contract]));

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function listPalmaDomainContracts() {
  return DOMAIN_CONTRACTS.map((contract) => ({
    ...contract,
    authoritativeRecords: [...contract.authoritativeRecords],
    commands: [...contract.commands],
    permissions: [...contract.permissions],
    publishes: [...contract.publishes],
    consumes: [...contract.consumes],
    dependsOn: [...contract.dependsOn],
    prohibitedDirectWrites: [...contract.prohibitedDirectWrites],
  }));
}

export function getPalmaDomainContract(domainId) {
  const contract = CONTRACTS_BY_ID.get(domainId);
  if (!contract) return null;
  return listPalmaDomainContracts().find((entry) => entry.id === domainId) ?? null;
}

export function validatePalmaDomainEvent(event) {
  const errors = [];
  if (!isRecord(event)) return { valid: false, errors: ["event must be an object"] };

  if (event.contractVersion !== 1) errors.push("contractVersion must equal 1");
  if (typeof event.eventId !== "string" || !/^[0-9a-f-]{36}$/i.test(event.eventId)) errors.push("eventId must be a UUID");
  if (typeof event.eventType !== "string" || !/^[a-z][a-z0-9_-]*\.[a-z][a-z0-9_.-]*\.v[1-9][0-9]*$/.test(event.eventType)) errors.push("eventType must be a versioned domain event name");
  if (typeof event.sourceDomain !== "string" || !DOMAIN_ID_SET.has(event.sourceDomain)) errors.push("sourceDomain is not a registered PALMA domain");
  if (typeof event.targetDomain !== "string" || !DOMAIN_ID_SET.has(event.targetDomain)) errors.push("targetDomain is not a registered PALMA domain");
  if (event.sourceDomain === event.targetDomain) errors.push("sourceDomain and targetDomain must differ");
  if (typeof event.companyId !== "string" || !/^[0-9a-f-]{36}$/i.test(event.companyId)) errors.push("companyId must be a UUID");
  if (!isRecord(event.actor) || !["human", "service", "agent"].includes(event.actor.type) || typeof event.actor.id !== "string" || event.actor.id.length === 0) errors.push("actor must identify a human, service or agent");
  if (typeof event.correlationId !== "string" || !/^[0-9a-f-]{36}$/i.test(event.correlationId)) errors.push("correlationId must be a UUID");
  if (event.causationId !== null && event.causationId !== undefined && (typeof event.causationId !== "string" || !/^[0-9a-f-]{36}$/i.test(event.causationId))) errors.push("causationId must be null or a UUID");
  if (typeof event.idempotencyKey !== "string" || event.idempotencyKey.length < 16 || event.idempotencyKey.length > 200) errors.push("idempotencyKey must contain 16 to 200 characters");
  if (typeof event.occurredAt !== "string" || Number.isNaN(Date.parse(event.occurredAt))) errors.push("occurredAt must be an ISO-compatible timestamp");
  if (!isRecord(event.payload)) errors.push("payload must be an object");
  if (event.sensitivity !== undefined && !["public", "internal", "confidential", "restricted"].includes(event.sensitivity)) errors.push("sensitivity is invalid");
  return { valid: errors.length === 0, errors };
}
