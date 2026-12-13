# PALMA OS — Master Capability Map v1

**Purpose:** Define the breadth of PALMA OS while preserving clear first-class product boundaries.
**Machine-readable source:** `src/lib/platform/capabilities.json`
**Canonical divisions:** `src/lib/platform/modules.json`

## 1. Architecture model

PALMA OS has three product layers and two cross-cutting experience/solution dimensions:

1. **Shared platform layer:** PALMA Core, Connect, Workflow, Governance, Documents and AI.
2. **Business application layer:** PALMA ERP, Finance, Commerce, CRM and People.
3. **Intelligence layer:** PALMA Intelligence and Analytics.
4. **Experience and ecosystem dimension:** customer, supplier, employee, partner, management and developer experiences.
5. **Industry solution dimension:** reusable configurations and capability bundles for target industries.

Experiences and industry packs are not additional product divisions. They are composed from the 13 first-class PALMA divisions.

## 2. Shared platform service catalogue

| Service | Accountable owner | Scope |
|---|---|---|
| Identity and access management | PALMA Core | Human/service identities, authentication, MFA/SSO, roles, permissions, access reviews |
| Organisation and tenancy registry | PALMA Core | Companies, legal entities, subsidiaries, divisions, branches, sites, warehouses, projects and cost centres |
| Security centre | PALMA Governance | Privileged access, security policy, secrets lifecycle integration, security events and incidents |
| Policy and configuration | PALMA Core | Localisation, currency and tax settings, approval policy, company configuration and feature flags |
| Notifications | PALMA Connect | In-app, email and SMS adapters, templates, delivery tracking, retry and escalation |
| Workflow engine | PALMA Workflow | State machines, approvals, maker-checker, delegated authority, tasks, timers and idempotent actions |
| Audit, records and evidence | PALMA Governance | Append-only events, provenance, retention, legal hold, control attestations and remediation |
| Document service | PALMA Documents | Private object storage, versions, hashes, classification, OCR interface, retention and secure sharing |
| API and integration hub | PALMA Connect | Versioned APIs, credentials, webhooks, adapters, import/export and reconciliation |
| Governed AI runtime | PALMA AI | Scoped tools, risk tiers, human approvals, model/tool versioning, evaluations and action logs |
| Operations and observability | PALMA Governance | Logs, metrics, traces, health, alerts, incidents, backup/restore and release evidence |
| Extensions and developer ecosystem | PALMA Connect | Developer sandbox, extension manifests, permission scopes, compatibility and marketplace lifecycle |
| Constraint optimization runtime | PALMA Core | Versioned solver adapters, OR-Tools CP-SAT/routing/linear optimization, run evidence and bounded execution |

## 3. Business capability ownership

### PALMA ERP
- Procurement and supplier management.
- Inventory, warehouse and stock control.
- Procurement and inventory replenishment optimization: SKU/location demand, safety stock, supplier MOQs/pack sizes, lead times, warehouse capacity, budgets and service-level trade-offs.
- Enterprise asset management.
- Manufacturing and quality management.
- Logistics, fleet and distribution.
- Project and service-delivery operations.

### PALMA Finance
- Accounts payable and supplier settlement.
- Accounts receivable and collections.
- Accounting, subledgers and the authoritative general ledger.
- Treasury, cash, banking and liquidity.
- Budgeting, financial planning and statutory/management reporting.

**Ledger rule:** one authoritative general ledger per legal entity and accounting basis. Finance may be independently deployable in the future, but it must not create a competing ledger alongside ERP.

### PALMA CRM
- Customer, organisation, account and contact 360° records.
- Lead capture, qualification, assignment, deduplication and conversion.
- Opportunity pipelines, stages, value, probability and close-date tracking.
- Sales activities, meetings, tasks, follow-ups and interaction history.
- Proposal engagement linked to Commerce's authoritative pricing and quotation records.
- Segmentation, campaign engagement, consent/preferences, attribution and retention.
- Customer service cases, complaints, SLAs and escalation history.

### PALMA Commerce
- Authoritative price lists, discounts, commercial terms and priced quotations.
- Sales orders, amendments, fulfilment, delivery, returns and refunds.
- B2B, online and assisted commerce channels.
- Order execution and hand-off to PALMA Finance.

### PALMA People
- Employee and contractor records.
- Recruitment, onboarding and position management.
- Leave, attendance, time and workforce operations.
- Performance, learning and employee self-service.
- Payroll interfaces, subject to jurisdictional law and verified provider support.

### PALMA Governance
- Contract repository and obligation oversight.
- Risk, compliance and internal-control registers.
- Policy, evidence and audit oversight.
- Cross-module access review and control assurance.

### PALMA Intelligence and Analytics
- Governed KPI definitions and executive reporting.
- Data quality, lineage and freshness.
- Actual-versus-budget and divisional performance.
- Scenario analysis, forecasting, risk signals and source-linked decision briefs.

Analytics reports governed facts. Intelligence interprets evidence, evaluates scenarios and supports decisions. Neither becomes a competing system of record.

## 4. Experience and ecosystem

| Experience | Primary audience | Owning domain |
|---|---|---|
| Customer portal | Customers | Commerce |
| Supplier portal | Suppliers | ERP |
| Employee self-service | Employees | People |
| Partner portal | Business partners | Connect |
| Management and board workspace | Executives and board | Analytics |
| Developer portal | Developers and integrators | Connect |

Each experience must use server-derived identity and organisation context, least-privilege scopes, and explicit tenant boundaries. Portal access does not imply access to internal workspaces or unrelated legal entities.

## 5. Industry solution packs

Industry packs compose capabilities; they do not fork the platform or duplicate master data.

- **Trading and distribution:** procurement, inventory, sales, AP/AR, accounting, logistics, import/export documents, landed costs and replenishment.
- **Agriculture and agribusiness:** farm/plot operations, crop cycles, inputs, harvest, grading, traceability and seasonal costing.
- **Hospitality and food service:** property/room operations, reservations, restaurant/POS, recipes, inventory, workforce and maintenance.
- **Construction and real estate:** projects/sites, BOQ, procurement, contractors, variations, properties, leases and project cash flow.
- **Professional and technology services:** client engagements, projects, resource utilisation, time capture, recurring billing and service-level agreements.
- **Investment and holding operations:** investment proposals, approvals, portfolio register, treasury, portfolio valuation and performance analysis, scenario modelling, related-party and conflict controls.

Industry packs should be activated only when PALMA has a real operating need, appropriate licensing and verified local legal requirements.

## 6. Additional cross-cutting requirements

The capability catalogue also tracks multilingual support, multi-currency, jurisdiction-specific tax packs, data governance, enterprise search, mobile/offline workflows and accessibility.

These are platform-wide requirements, not new divisions. They must be implemented through explicit ownership and shared contracts.

## 7. Optimization capability and first vertical slice

Google OR-Tools is the initial solver toolkit behind a replaceable PALMA optimization adapter; it is not a new division and is not itself a system of record. PALMA Core provides isolated, versioned solver execution and evidence. PALMA Intelligence interprets scenarios. Domain applications own the business models and validate proposed actions.

The first vertical slice is procurement and inventory replenishment for trading/distribution. It produces read-only recommendations from a company-scoped input snapshot. It must account for on-hand/reserved/on-order/in-transit stock, demand assumptions, safety stock, supplier lead times, MOQs, pack sizes, order calendars, warehouse capacity, budget and existing authority commitments. Hard constraints cannot be relaxed to make a model feasible. CP-SAT monetary/fractional values use documented integer scaling. Every run records model and solver versions, input hash, parameters, termination status, objective, bound/gap and constraint diagnostics. A recommendation never creates or approves a purchase order; accepted proposals re-enter the normal governed procurement command path and are revalidated against live state.

## 8. Delivery status and evidence rules

The capability catalogue defines **scope**, not delivery status. The 13-division registry remains the authoritative source for division-level status.

When implementation begins, each feature must additionally be tracked as one of:
- **Planned:** no usable implementation.
- **Foundation:** partial infrastructure or limited workflow exists.
- **Implemented:** code and automated tests exist, but production readiness is not yet established.
- **Verified:** end-to-end behaviour, authorization, tenant isolation and operational requirements have been tested.
- **Production-ready:** released against the intended commit, monitored, recoverable and documented.

Do not promote a feature's status because a route, mockup, migration draft or passing unit test exists alone.

## 9. Non-negotiable boundaries

- No unrelated business (including Cloud L or LYRA) is automatically part of PALMA or its tenant/data estate.
- No direct arbitrary writes across module-owned schemas.
- No browser-supplied company identifier is trusted as authorization.
- No AI agent can independently approve purchasing, post journals, move money, file taxes or alter legal rules.
- No production database migration is released without a faithful disposable baseline, replay, schema diff, security tests, restore evidence and explicit approval.
- No second authoritative ledger is created for the same legal entity/accounting basis.
