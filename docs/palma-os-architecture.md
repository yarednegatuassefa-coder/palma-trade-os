# PALMA OS — Platform Architecture v1

**Owner:** PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.  
**Status:** Architecture baseline and implementation contract  
**Scope:** PALMA-owned platform and applications only. External businesses remain separate legal and data domains unless a documented commercial and legal relationship is established.

## 1. Product definition

PALMA OS is the parent enterprise operating platform. PALMA ERP is the first major business application running on it. The platform is not a collection of thirteen independent products by default: each capability is a bounded module, and it becomes a separately deployable application only when its lifecycle, security boundary, user journey or commercial model justifies that separation.

PALMA's governing AI strategy is defined in `docs/palma-agent-native-architecture.md`: model-independent, agent-native and transaction-authoritative. This is an architectural contract, not a claim that agent infrastructure is already implemented. The canonical product register is `src/lib/platform/modules.json`. The detailed scope catalogue is `src/lib/platform/capabilities.json`, documented in `docs/palma-os-master-capability-map.md`. The authenticated `/os` control centre reads the product register and displays division-level delivery status and evidence. The capability catalogue defines intended scope; it does not imply implementation. PALMA Core v1 has begun extracting authenticated principal and active company-membership resolution into `src/lib/platform/server/principal.ts`; see `docs/palma-core-v1-principal-contract.md` and `docs/palma-core-existing-authorization-inventory.md`. This is not yet a complete role-to-permission service.

## 2. Product boundaries

| Layer | Divisions | Architectural responsibility |
|---|---|---|
| Shared platform | Core, Workflow, Documents, Connect, Governance, AI | Reusable identity, orchestration, records, integration, controls and governed assistance |
| Business applications | ERP, Finance, Commerce, CRM, People | Domain workflows and authoritative business transactions |
| Intelligence | Intelligence, Analytics | Analysis, forecasts, exception management and executive measurement |

The product architecture also has two cross-cutting dimensions that are not additional divisions: **experience and ecosystem** (customer, supplier, employee, partner, management and developer portals) and **industry solution packs** (composed configurations for trading/distribution, agriculture, hospitality, construction/real estate, professional services and investment/holding operations).

PALMA CRM is a first-class business application responsible for customer relationship records, account/contact intelligence, lead and opportunity pipelines, sales engagement, marketing consent and customer service. PALMA Commerce owns authoritative pricing, priced quotations, sales orders, channel execution and fulfilment; CRM links to those records through typed contracts rather than duplicating them. PALMA Finance is initially a finance domain within the ERP, not a second ledger. It may become an independently deployable product later, but there must remain one authoritative accounting subledger/general ledger per legal entity and accounting basis. PALMA Analytics and PALMA Intelligence are related but distinct: Analytics reports governed facts and KPIs; Intelligence evaluates evidence, scenarios, exceptions and decisions.

## 3. Core platform contracts

### Identity and organisation
- Authenticate human and service identities through supported identity providers.
- Resolve company membership and permissions on the server; never trust client-supplied company identifiers as authorization.
- Model legal entity, division, branch, site, warehouse, project and cost centre separately.
- Support least privilege, role assignment, delegated authority and time-bounded access.
- Keep PALMA's own legal entity separate from customers, partners and other businesses.

### Domain boundaries and data ownership
- Each module owns its domain schema, invariants and application services.
- Cross-module operations use typed application services or versioned events/contracts, not direct arbitrary writes into another module's tables.
- Shared master data has an explicit owner and stewardship process.
- PALMA CRM owns customer accounts, contacts, leads, opportunities, interaction history, campaign engagement and customer-service cases. PALMA ERP owns supplier identity and procurement records. PALMA Commerce owns price lists, priced quotations, orders, fulfilment and returns. PALMA Finance owns receivables, credit exposure, invoices, receipts and accounting balances.
- CRM proposals and opportunity values are pipeline records, not financial commitments or posted revenue. A won opportunity does not itself create an order, invoice or journal; each hand-off must use an authorized domain command.
- Financial postings are generated from approved source events and remain traceable to source documents.
- Do not duplicate authoritative customer, supplier, product, employee or ledger facts across modules.

### Workflow and controls
- Model workflow state transitions explicitly, with actor, timestamp, reason, evidence and policy version.
- Separate maker, reviewer, approver and poster roles where risk requires it.
- Evaluate budgets, delegated limits, related commitments and anti-splitting rules server-side and transactionally.
- Make retries safe with idempotency keys and concurrency controls.
- AI may draft, extract, classify and recommend; it cannot grant itself permissions or approve purchases, post journals, move money, file taxes or change legal rules.

### Documents and evidence
- Store metadata, ownership, classification, retention and hashes in the application database.
- Store file bytes in private object storage; issue short-lived access only after authorization.
- Link documents to source transactions and retain version history.
- Never expose internal documents through public website routes.

### Integration
- Every adapter has a documented contract, authentication model, timeout/retry policy, idempotency strategy and reconciliation path.
- Webhooks require signature verification, replay protection and durable event handling.
- Provider integrations are enabled only after commercial, legal, security and operational verification.
- Import/export paths require validation, preview, reconciliation and recoverable backups.

## 4. Security and reliability requirements

- RLS on tenant-owned tables in exposed schemas, with policies tested under actual application roles.
- Server-side authorization in addition to database enforcement.
- No service-role key in browsers or public runtime variables.
- Explicit grants and default privileges; no reliance on implicit PUBLIC execution for privileged functions.
- Append-only audit events for sensitive state transitions.
- Posted journals are corrected through linked reversals/adjustments, never silent edits.
- Financial amounts use exact numeric/integer-minor-unit representations, not floating-point arithmetic.
- Backups must be restorable; recovery objectives and restore evidence must be documented.
- Production migrations require review, faithful disposable-environment replay, schema diff, tenant/security tests and explicit release approval.
- AI and integration actions are bounded by tenant, identity, risk tier and human approval policy.

## 5. Delivery status semantics

- **Active product:** A user-facing workflow exists and has passed relevant functional, authorization and production verification.
- **Foundation exists:** Some reusable infrastructure or domain capability exists, but the division is incomplete or not independently production-proven.
- **Planned:** No complete implementation is available. Draft pull requests and design documents do not change this status.

The module registry's evidence statement must be updated when status changes. A UI route alone is not sufficient evidence. Feature-level progress is tracked separately as planned, foundation, implemented, verified or production-ready; a draft, mockup or passing unit test alone cannot establish production readiness.

## 6. Delivery sequence

### Stage A — Establish the platform contract
1. Maintain the central module registry and authenticated OS control centre. **Implemented in draft PR #63; full CI and disposable PostgreSQL 17 replay are passing. Not merged or deployed.**
2. Extract authenticated principal and active membership resolution from existing ERP behaviour. **Principal resolution and the deny-by-default permission evaluator are implemented in draft PR #63. The candidate grant registry and approval/revocation workflow pass disposable PostgreSQL tests; a server-only membership-verified snapshot repository is implemented but not yet runtime-configured or connected to command handlers.**
3. Reconstruct the captured application schema in disposable PostgreSQL 17. **A structural replay and two-tenant RLS smoke test now pass in CI; definition-level live-schema diff and restore verification remain outstanding.**
4. Establish domain ownership, service boundaries and migration conventions.
5. Add security, principal-resolution and module-registry tests to CI.

### Stage B — Complete the ERP transaction backbone
1. Procurement authority and approval.
2. Purchase orders, goods receipts, supplier invoices and three-way matching.
3. Inventory movement and valuation.
4. Proposed journals, independent approval and controlled posting.
5. Period close, financial reports, reconciliation and audit evidence.
6. End-to-end tests across two companies and concurrency cases.

### Stage C — Extract and complete shared services
1. Core organisation, membership and permission service.
2. Connect agent/tool gateway with versioned contracts, scoped credentials, idempotency and structured results.
3. Governance policy engine with risk tiers, approval binding, segregation of duties and immutable action evidence.
4. Workflow execution for approvals, asynchronous jobs, retries, timeouts and compensation.
5. Audit/event ledger and governance workbench.
6. Private document and evidence service.
7. Connect API, webhook and adapter framework.
8. Observability, backup/restore and operational controls.

### Stage D — Expand applications
1. PALMA CRM: customer/account/contact foundation, lead and opportunity pipeline, activities, proposals, service cases and customer lifecycle.
2. PALMA Commerce: authoritative pricing, quotations, sales orders, fulfilment, returns and commerce channels, integrated with CRM through typed contracts.
3. PALMA People: workforce and HR workflows.
4. PALMA Finance: treasury and management finance capabilities, preserving a single authoritative ledger.
5. Industry modules according to actual PALMA business activity and licensing.
6. Public website and customer/supplier channels, isolated from internal workspaces.

### Stage E — Intelligence and governed AI
1. Source-linked executive analytics and KPI definitions.
2. Data freshness, lineage and reconciliation.
3. Exception queues and evidence-backed decision briefs.
4. Forecasts only after sufficient clean historical data exists.
5. AI document assistance and bounded agents with evaluations and human approval.

## 7. Release gates

No module is marked production-ready until:
- Its user journeys work end to end.
- Its authorization model is tested under real roles and cross-tenant negative cases.
- Its data invariants and concurrency behaviour are tested.
- Its operational monitoring, backup and recovery requirements are addressed.
- Its production deployment is verified against the intended commit.
- Its feature claims and limitations are documented.

## 8. Explicit non-goals

- Do not build thirteen separately deployed applications just to match a product list.
- Do not treat divisions, branches or brands as legal entities.
- Do not silently include Cloud L, LYRA, MMV Medical or any other separately owned business inside PALMA.
- Do not make production schema changes while reconstructing the baseline.
- Do not automate high-impact financial or legal decisions through an unrestricted AI agent.

## 9. PALMA Regulatory Intelligence

PALMA Regulatory Intelligence is a dedicated capability owned by **PALMA Intelligence**. It is not a fourteenth first-class domain and it is not interchangeable with PALMA Governance.

**Mission:** monitor authoritative regulatory sources across jurisdictions, establish what changed, determine which legal entities and business processes may be affected, and convert verified requirements into traceable obligations with accountable owners and evidence.

### Functional scope

1. **Jurisdiction and source intelligence:** jurisdiction hierarchy, regulator/source registry, official-source allowlists, source ownership, monitoring cadence and source health.
2. **Regulatory monitoring:** legislation, regulations, directives, tax and customs notices, licensing requirements, regulator announcements and sector rules.
3. **Legal instrument registry:** instrument identity, type, jurisdiction, publication/effective/expiry dates, amendment lineage, repeal and supersession.
4. **Evidence and provenance:** canonical source URL, retrieved snapshot, integrity hash, publication metadata, reviewer, review timestamp and interpretation version.
5. **Regulatory change intelligence:** detect new or amended instruments, compare versions, classify the change and preserve the evidence trail.
6. **Obligation intelligence:** extract candidate obligations, identify applicability conditions, map them to legal entities, business processes, controls, accountable owners and deadlines.
7. **Impact assessment:** identify potentially affected PALMA domains, industry packs, products, transactions and operating locations.
8. **Compliance calendar and licensing:** filing dates, permits, renewals, certifications, recurring obligations and escalation.
9. **Tax and trade intelligence:** tax, customs, tariff, import/export and cross-border trade requirements.
10. **Regulatory reporting and evidence:** submission calendars, evidence packs, review status and audit-ready reporting.
11. **Regulatory AI:** source-grounded extraction, comparison, summaries and impact recommendations with citations and uncertainty disclosure.

### Separation of responsibilities

- **Regulatory Intelligence** discovers, interprets and maps external legal requirements. It maintains evidence and obligation intelligence.
- **PALMA Governance** owns internal policy, control design, authorization, segregation of duties, compliance attestations and remediation oversight.
- **PALMA Documents** owns controlled source documents, snapshots, records, retention and evidence storage.
- **PALMA Workflow** executes assigned reviews, approvals, remediation tasks, escalations and deadlines.
- **PALMA Connect** provides source adapters, APIs, webhooks and integration observability.
- **PALMA AI** provides model and agent infrastructure; it does not confer legal authority or independently approve interpretations.
- **Business domains** implement their own operational controls and authoritative transactions against approved obligations.

### Non-negotiable legal-evidence controls

- Prefer primary official sources; record source identity, jurisdiction, retrieval time and provenance.
- Never treat an unverified or pending record as an applicable legal rule.
- Preserve publication date separately from effective date and transaction/applicability date.
- Preserve amendment, repeal and supersession lineage; do not silently overwrite prior instruments.
- Require qualified human review for legal interpretations and high-impact applicability decisions.
- Every obligation must retain the source passage, instrument version, applicability rationale, reviewer and effective period.
- AI-generated interpretations are advisory until reviewed; AI cannot file statutory returns, change legal rules or attest compliance.
- If sources conflict, are unavailable or are incomplete, mark the result uncertain and require human review.

### Current implementation evidence

The repository already contains a regulatory-record validator/evaluator and tests for HTTPS provenance, reviewer evidence, effective-date gating and blocking pending/unverified rules. It also contains an official-publication link extraction monitor with tests for source-domain allowlists, deduplication, provenance and Amharic legal instrument titles. These are useful component foundations, not a complete regulatory intelligence product. Multi-jurisdiction source operations, durable snapshots, amendment lineage, obligation extraction, impact workflows, compliance calendars, reviewer workbench and production monitoring remain to be built and verified.

### Delivery sequence

1. Expand jurisdiction, regulator and authoritative-source registry with provenance and source-health controls.
2. Build durable legal-instrument records and immutable version/amendment lineage.
3. Implement scheduled source ingestion, diffing, deduplication and failure monitoring.
4. Add human review and interpretation workflow with evidence-bound approvals.
5. Build obligation extraction, applicability rules and legal-entity/process mapping.
6. Build impact assessment, compliance calendar, licensing and renewal workflows.
7. Integrate approved obligations into Governance, Workflow, Documents and affected business domains through versioned contracts.
8. Add multi-jurisdiction coverage only when authoritative sources, local legal review and maintenance ownership are established.

**Product boundary:** Regulatory Intelligence is a dedicated, independently roadmap-managed capability inside PALMA Intelligence. It may later be commercialized as a standalone PALMA product, while continuing to use the shared PALMA platform.
