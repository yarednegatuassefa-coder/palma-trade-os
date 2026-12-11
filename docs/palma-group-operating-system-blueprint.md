# Palma Group Operating System — Master Scope and Delivery Register

**Legal identity:** PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.  
**Registered Amharic name:** Use the exact wording on Palma's approved Memorandum and Articles of Association; the English legal name above is the current authoritative wording in this product brief.  
**Document status:** Target-state architecture and delivery register. This document is a planning baseline, not a statement that every capability is implemented, licensed, deployed or operational.

## 1. Strategic objective

Build the digital and operational backbone for a diversified Ethiopian PLC that can operate multiple business lines under one governed corporate structure. The platform must not encode Palma as a trading-only business.

The target is one modular enterprise platform with:
- A shared corporate and financial control plane.
- Reusable operational services and master data.
- Industry-specific modules for each business line.
- Separate divisional performance and consolidated company reporting.
- Controlled integrations with websites, payment providers, banks, suppliers, logistics providers and public authorities where supported.
- A clear path to multiple branches, warehouses, production sites and, if Palma later establishes subsidiaries or acquires other legal entities, multiple legal entities.

A legal entity, a division, a branch and a brand are different concepts. Do not represent every division as a separate company. Consolidation, intercompany transactions and separate statutory books are enabled only when Palma's actual legal structure requires them.

## 2. Palma's business portfolio

The ERP must be capable of supporting the following business lines. Enabling a module does not itself grant a licence or regulatory permission to conduct the activity.

### 2.1 Trading, import, export and distribution
- Supplier and customer master records; due diligence and verification.
- Product catalogue, SKUs, barcodes, units of measure and price lists.
- Local purchasing, import/export documentation references, landed costs and customs-cost capture.
- Purchase requests, quotations, purchase orders, receipts, supplier bills, returns and payment allocations.
- Multi-warehouse inventory, transfers, reservations, counts and stock adjustments.
- Wholesale, retail, B2B and online orders; delivery, invoicing, collections and returns.
- Margin, stock-turn, supplier-performance and working-capital reporting.

### 2.2 Manufacturing and industrial operations
- Product engineering, product versions and bills of materials (BOMs/formulas).
- Routings, work centres, machines, labour and capacity calendars.
- Demand planning, material requirements planning (MRP) and production scheduling.
- Production orders, material issue/return, substitutions and subcontracting.
- Work-in-progress (WIP), yield, scrap, rework and variance capture.
- Quality plans, inspections, non-conformance and batch/lot/serial traceability.
- Finished-goods receipt, standard/actual cost comparison and manufacturing variance analysis.
- Maintenance schedules, downtime and equipment history.
- Discrete, batch/process and simple assembly production patterns, introduced according to actual product needs.

### 2.3 Technology and digital services
- Client, opportunity, proposal, contract and subscription management.
- Project scope, milestones, time/cost capture, delivery acceptance and billing.
- Software/service catalogue, recurring billing and support requests.
- Product roadmap, release/change records and service-level tracking.
- Hosting, domain, integration and software asset registers where relevant.

### 2.4 Hospitality, restaurants and accommodation
- Outlet/branch operations, menus, recipes and ingredient-level bills of material.
- POS, table/order management, kitchen tickets and delivery channels.
- Ingredient purchasing, stock depletion, wastage, expiry and recipe costing.
- Cash-up, payment settlement, tips/service charges where lawful, and outlet profitability.
- Reservations and accommodation operations only if those business lines are actually entered.

### 2.5 Transport, fleet and logistics
- Fleet, vehicle, driver, licence and insurance records.
- Trip/route planning, dispatch, proof of delivery and freight jobs.
- Fuel, maintenance, tyres, repairs, downtime and vehicle cost per kilometre.
- Load planning, carrier/supplier contracts, freight quotations and landed-cost allocation.
- Warehouse, delivery and shipment status integrations only when a reliable provider/API is available.

### 2.6 Agriculture and agribusiness
- Farm, field/plot, crop cycle, input and activity records.
- Seed, fertiliser, chemical and equipment inventory with appropriate safety controls.
- Labour, irrigation, machinery and production-cost capture.
- Harvest, grading, storage, loss, processing and sales records.
- Livestock functionality only if adopted and designed for the actual operating model.

### 2.7 Construction and real estate
- Opportunity, feasibility, tender, contract and project budgets.
- Work breakdown structures, schedules, milestones and progress claims.
- BOQ, estimates, subcontractors, site procurement and material issue.
- Labour, equipment, variations, retention, certificates and project cash flow.
- Property, lease, tenant, maintenance and asset registers where applicable.

### 2.8 Investments and ventures
- Investment pipeline, due diligence, investment committee decisions and approval records.
- Ownership/shareholding register, cost basis, valuation evidence and distributions.
- Portfolio company/venture performance and risk monitoring.
- Related-party and conflict-of-interest disclosures.
- No automated investment execution or unsupported valuation claims.

### 2.9 Consultancy and business services
- Client onboarding, scope, proposals, engagement letters and contracts.
- Project/task delivery, timesheets, expenses and deliverables.
- Billing, collections, renewals and profitability by engagement.
- Document retention and professional review controls appropriate to the service.

## 3. Shared corporate ERP core

These are shared capabilities, not separate disconnected systems.

### Corporate governance and organisation
- Company profile, legal identifiers, directors, ownership and statutory records.
- Organisation chart, divisions, branches, sites, warehouses and cost centres.
- Role-based access, delegated authority, maker-checker approvals and conflict controls.
- Contract register, board/management decisions, policy versions and audit history.
- Configurable approval workflows with explicit thresholds, budget checks and escalation.

### Finance and accounting
- Double-entry general ledger, chart of accounts and accounting periods.
- Cashbook, bank accounts, bank reconciliation and payment-provider settlement reconciliation.
- Accounts payable, accounts receivable, customer/supplier statements and ageing.
- Budgeting, cash-flow forecasting, cost centres, project accounting and allocations.
- Fixed assets, depreciation schedules and disposals.
- Inventory, production, landed, freight and project costing.
- Tax configuration with effective dates and source provenance.
- Trial balance, P&L, balance sheet, cash-flow statement and management accounts.
- Multi-currency capture and revaluation only with reviewed exchange-rate sources and policies.
- Consolidation and intercompany accounting only when multiple legal entities exist.

### Procurement and supplier management
- Purchase requisition → budget reservation → quotation → approval → PO.
- Goods receipt → supplier invoice → line-level three-way match → AP liability.
- Credit notes, returns, payment allocation and supplier reconciliation.
- Related-transaction aggregation, anti-splitting safeguards and immutable approval history.
- Supplier onboarding, verification, performance and contract management.

### Inventory and warehouse management
- Item master, units, locations, warehouses and stock status.
- Receipts, issues, transfers, reservations, counts and adjustments.
- Batch, lot, expiry and serial traceability where relevant.
- Valuation policy, landed-cost allocation, stock ageing and reorder proposals.
- Inventory movement ledger with links to source documents and accounting effects.

### Sales, CRM and customer operations
- Leads, contacts, opportunities, quotations, orders and contracts.
- Pricing, discount controls, delivery, invoicing, credit notes and collections.
- Customer support, service cases, warranties and complaints where applicable.
- Customer statements, sales channels and revenue/margin analytics.

### People, assets and administration
- Employee and contractor records, roles and organisation assignments.
- Attendance, leave, payroll interfaces and HR workflows subject to local law and provider capability.
- Equipment, vehicle, facility and maintenance registers.
- Document management, retention schedules and controlled access.

## 4. Website and digital presence

The corporate website is a separate public-facing product connected to, but not confused with, the authenticated ERP.

### Corporate website
- Palma identity, legal company profile, purpose, leadership and contact details.
- Business portfolio pages for each active division; clearly label planned ventures as planned.
- Products/services, capability statements, case studies and verified announcements.
- Careers, supplier registration/enquiry and partnership enquiry routes.
- News/insights and official contact channels.
- Search-engine fundamentals: accessible semantic pages, metadata, sitemap, robots policy, structured data where accurate, performance and analytics with privacy controls.
- Responsive mobile-first design, low-bandwidth performance, accessibility and multilingual support (English and Amharic initially; other languages only when maintained).
- Content management and publication approval so unverified claims are not published.

### Future digital channels
- Customer portal for quotations, orders, invoices, statements and support.
- Supplier portal for onboarding, quotations, PO acknowledgements, delivery documents and invoice status.
- Recruitment/careers application workflow.
- E-commerce or B2B ordering storefront for divisions that sell products.
- Investor/partner information area only when governance and disclosure rules are defined.

The public website must never expose ERP records, customer data, supplier pricing, employee data or internal financial information.

## 5. Integration and platform services

- Supabase/Postgres persistence, authenticated sessions and row-level tenant/company controls.
- Vercel-hosted web application and deployment pipeline, subject to quota and production readiness.
- Private document storage with short-lived access, hashes and source metadata.
- Email and notification delivery with delivery/error tracking.
- Payment, bank, mobile-money, tax, customs, logistics, POS and e-commerce adapters only after provider capability, contracts, security and reconciliation are verified.
- API contracts and webhooks with signature verification, idempotency and replay protection.
- Import/export tools for CSV and JSON, with preview, validation, reconciliation and recoverable backups.
- Monitoring, error reporting, uptime checks, database backup and tested restore.
- Low-bandwidth web experience and carefully scoped offline drafts; never imply offline data has synced until confirmed.

## 6. Data, security and control standards

- Authenticated identity and server-derived company membership; never trust client-supplied company IDs as authorization.
- Least-privilege roles and row-level security on every tenant-owned table.
- Separate legal entity, division, branch, site, warehouse, project and cost-centre dimensions.
- Explicit data ownership and versioned master data.
- Append-only audit events for sensitive transitions.
- Idempotency for imports, payments, callbacks and journal generation.
- Integer minor units/scaled quantities for authoritative financial calculations.
- No direct editing of posted journals; correct through linked reversals/adjustments.
- Independent preparation, approval and posting for financial transactions.
- Evidence-linked status: source document, actor, timestamp, decision and reason.
- Data minimisation, retention, privacy and access review.
- Backup/restore drills and incident response.
- AI may extract, classify, summarise and propose with citations/confidence; it must not autonomously approve purchases, post journals, move money, file taxes or change legal rules.
- No production schema/data mutation without reviewed migration, tested recovery and explicit release approval.

## 7. Intelligence and automation layer

- Executive dashboards with source-linked actuals, budgets, forecasts and data freshness.
- Exception queues for overdue receivables, unmatched invoices, low stock, supplier risks and policy violations.
- Deterministic calculations for finance, inventory, costing, production and approval rules.
- Regulatory intelligence monitoring of official sources with document hashes, clause comparisons, jurisdiction and effective-date review.
- AI-assisted document extraction, search, summaries and draft analysis with human verification.
- Forecasting only when there is adequate historical data and visible assumptions.
- Workflow agents limited by role, tenant, tool permission, risk tier and human approval.
- Evaluation datasets, regression tests, action logs and measurable accuracy; no claims of autonomous superintelligence.

## 8. Existing products and project boundaries

Palma's ERP is the intended internal corporate backbone. Other businesses/projects such as Cloud L Restaurant and MMV Medical must not silently be represented as Palma divisions or subsidiaries. They can become customers, partners, portfolio companies or connected entities only after ownership, contracts, data-sharing rights and legal structure are confirmed.

The same principle applies to products built for other operators: reusable software capabilities may be shared, but each company's data, users, finances and legal identity remain isolated.

## 9. Delivery register — current verified baseline

This register separates code in the repository from live operational capability.

### Built or merged into the repository
- Supabase SSR authentication foundation, magic-link flow, callback and protected workspace.
- Server-side company membership check and tenant-scoped data access patterns.
- Commercial fieldwork evidence model and authenticated fieldwork UI.
- Legacy localStorage/exported-JSON validation, preview, mapping and idempotent import path; actual source-device migration still requires the user's export and reconciliation.
- Procurement, receiving, payables and accounting workspaces; agent-governance controls are also present on the stacked implementation branch.
- Draft purchase-request, supplier-prospect and quotation capture within the current supported workflow.
- On open PR #54 (not merged or production-applied): operational supplier master, Founder A-defined related-transaction groups, atomic multi-line purchase orders, server-enforced Founder B ETB 2,000 per-related-group and ETB 10,000 monthly controls, atomic goods-receipt drafts, over-receipt protection, accepted-stock ledger posting, atomic multi-line supplier invoices, three-way matching, AP proposals and freight-allocation proposals. Disposable PostgreSQL tests cover two-company isolation, transaction grouping, concurrent approval caps, receiving, invoice matching and rollback.
- Finance/procurement deterministic calculation libraries and synthetic tests, including balanced-journal validation, ETB money arithmetic, inventory costing, three-way-match calculations, freight allocation, AP ageing and reconciliation candidates.
- Finance/access-control and commercial-evidence migration files reconciled into source control; the production migration inventory is documented, but is not a complete fresh-database bootstrap.
- Enterprise product blueprint, procurement persistence design and production migration inventory documents.

### Partially built / not yet production-proven
- Persistent end-to-end fieldwork import and real evidence reconciliation.
- Procurement chain is implemented through AP and landed-cost proposals on stacked PRs #54–#57; source-document storage, supplier returns/credit notes, AP liability posting and automatic subledger journal generation remain unfinished. The manual general-ledger maker-checker workflow is added on the ERP integration branch but is not merged or production-proven.
- Founder B anti-splitting controls use Founder A-defined related-transaction groups and database-level concurrency tests on open PR #54; verify the final CI result and staging migration before release.
- Manual general-ledger draft, approval and posting controls are added on the ERP integration branch. Automated AP/AR/inventory journals, bank/payment reconciliation, trial balance/financial statements and full period-close controls remain unfinished.
- Regulatory monitoring and accounting-service workflow branches; these require consolidation/rebase into the current authenticated application and review before merge.
- Deployment and live production verification: GitHub CI passing is not proof that the latest code is deployed or that the live application works.
- Production security hardening and two-tenant RLS testing.
- Website, customer portal and supplier portal are not established as delivered products by this ERP repository.

### Not yet implemented — target capabilities
- Corporate website and content management.
- Complete sales, CRM, customer portal and e-commerce.
- Full inventory/warehouse execution and document storage.
- Manufacturing execution, BOM/routings, MRP, WIP, quality and maintenance.
- Hospitality POS and recipe costing.
- Fleet, transport and logistics operations.
- Agriculture and agribusiness operations.
- Construction/project controls and property management.
- Investment/venture portfolio management.
- HR/payroll and fixed-asset management.
- Production-grade integrations with banks, payment providers, tax/customs, logistics and external POS systems.
- Group consolidation and intercompany accounting, if/when multiple legal entities exist.
- Mobile application/native offline operation; responsive web is the initial delivery target.

## 10. Delivery sequence and release gates

### Phase 0 — integrity and release foundation
- Keep the main branch green and reconcile outstanding PRs without blind merges.
- Correct documentation drift between README and actual migration inventory.
- Resolve deployment quota and verify the current authenticated application on the real deployment.
- Test login, membership denial, RLS isolation and backup/restore.
- Preserve the existing fieldwork browser backup.

**Exit:** reproducible CI, live deployment on the intended commit, security checks and no unresolved critical authorization issue.

### Phase 1 — operational backbone
- Finish fieldwork import with source-to-destination count reconciliation.
- Complete supplier/product master data, procurement persistence and approval controls.
- Implement goods receipts, supplier bills, three-way matching and inventory movements.
- Generate proposed journals with idempotency, independent approval and controlled posting.
- Complete accounting reports and audit trail.

**Exit:** a test purchase is traceable from request through receipt, invoice, inventory, AP and authorized ledger posting; two-company isolation tests pass.

### Phase 2 — commercial operations and public presence
- Build the corporate website and approved content workflow.
- Add CRM, sales orders, delivery, invoices, receivables and customer statements.
- Add secure customer/supplier portals in stages.
- Add payment/bank integrations only with provider approval and reconciliation tests.

**Exit:** an order-to-cash workflow reconciles from order through delivery, invoice, collection and ledger.

### Phase 3 — regulatory and managed services
- Consolidate regulatory monitoring into the authenticated product.
- Establish official-source provenance, reviewer queues and effective-dated configuration.
- Build accounting-service engagements, monthly close, client evidence and reviewer workflows.
- Obtain qualified review of legal, tax and professional-service scope.

**Exit:** no unreviewed rule activation or unsupported filing claim; service access and client isolation tested.

### Phase 4 — manufacturing and industry modules
- Manufacturing core: BOM, routings, production orders, material issue, WIP, output and costing.
- Quality and batch traceability.
- Hospitality, transport, agriculture and construction modules according to real operating priorities.
- Integrate each module with shared procurement, inventory, projects and finance.

**Exit:** each selected business workflow is tested end-to-end with auditable operational and financial consequences.

### Phase 5 — group intelligence and scale
- Divisional and consolidated dashboards.
- Investment/venture portfolio reporting.
- Forecasting, risk and capital-allocation analysis with source lineage.
- Multi-entity accounting only if Palma's legal structure expands.
- External productisation/SaaS only after Palma's internal workflows are stable and supportable.

**Exit:** measured reliability, security, recovery, support and unit economics justify expansion.

## 11. Operating rules for the roadmap

1. Build the shared core once; add sector-specific modules as bounded capabilities.
2. Do not build every industry module before validating Palma's first real operating workflows.
3. Do not confuse a feature design, code merge, migration file, applied migration, deployment and live verified operation.
4. Never fabricate suppliers, customers, prices, demand, regulatory conclusions or financial results.
5. Never apply production database migrations or execute financial actions without the required review and authorization.
6. Every phase must have acceptance tests and a rollback/recovery plan.
7. Keep the system usable for a small Ethiopian operator: simple screens, ETB-first workflows, low bandwidth, CSV/Excel interoperability and practical permissions.
8. Treat the website, ERP, integrations, data governance and security as one coordinated Palma technology programme, with distinct release gates.


## 12. Agribusiness and agricultural infrastructure strategy

Section 2.6 is expanded by the dedicated [Agribusiness & Agricultural Infrastructure Strategy](./agribusiness-agricultural-infrastructure-strategy.md). It defines equipment and irrigation distribution, agricultural inputs, grain storage and handling, milling and agro-processing, agricultural logistics, technology/data services, and a later-stage gate for direct production or capital-intensive investment.

This is an approved target capability, not a statement that Palma currently holds agricultural licences, owns farms or equipment, has supplier/customer contracts, or operates an agribusiness. The initial commercial model is asset-light distribution and systems integration, subject to market validation, licensing, budget and delegated-authority approvals.

The strategy also establishes evidence standards for conflicting crop-production estimates, FX and corridor risk controls, product traceability and safety, market-validation gates, and ERP requirements. It does not displace the master delivery sequence or authorise immediate capital expenditure.
