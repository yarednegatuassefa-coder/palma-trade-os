# Palma Enterprise Product Blueprint

**Purpose:** Product and engineering north star for Palma Trade OS. This document defines the target operating standard and delivery order. It is not a claim that the capabilities below are already implemented.

## Product ambition

Build a dependable, polished commerce and financial operating platform for Ethiopian SMEs and distribution businesses. Combine the operational depth of an ERP, the clarity and speed of a modern commerce platform, and the evidence discipline of an auditable financial system.

The product must be useful to Palma internally before it is sold as software. Start with managed bookkeeping, procurement, inventory and reconciliation workflows; generalize only after real workflows have been validated.

## Non-negotiable product principles

1. **Correctness before automation.** Deterministic, tested domain services own money, quantities, inventory valuation, tax calculations and ledger invariants. AI may extract, classify, explain and propose; it cannot become the accounting authority.
2. **Evidence before status.** Every consequential business state must trace to a source document, actor, timestamp, approval and immutable event history.
3. **Human authorization for consequential actions.** Payments, journal posting, credit, write-offs, tax submission, supplier onboarding and purchasing beyond delegated authority require server-side authorization.
4. **Tenant isolation by construction.** Every business record is scoped to a company/tenant. Cross-tenant access is denied by database policy and tested, not merely hidden in the interface.
5. **No fabricated business data.** Demo data is clearly labelled and isolated. Empty production registers remain empty.
6. **Progressive disclosure.** Show the next useful action first; keep advanced controls available without overwhelming routine operators.
7. **Low-bandwidth resilience.** Fast initial loads, compact assets, robust save feedback, recoverable drafts and deliberate offline behaviour. Never imply that unsynced work is safely stored in the cloud.
8. **Accessible and responsive.** Keyboard operation, semantic labels, contrast, focus visibility, readable tables, touch targets and usable layouts on mobile, tablet and desktop.
9. **Explain every exception.** Errors state what happened, what is affected, how to correct it and whether data was saved.
10. **No production mutation without controlled migration.** Database changes require reviewed migrations, backups/rollback plans, staging validation and explicit release approval.

## Target product areas

### 1. Executive workspace
- Company selector and role-aware navigation.
- Today's cash, sales, purchases, receivables, payables, inventory alerts and close status.
- KPI definitions, data freshness and drill-through to source records.
- Action queue for approvals, exceptions and overdue tasks.
- Clear distinction between actuals, estimates, forecasts and AI-generated suggestions.

### 2. Commerce and procurement
- Supplier directory with verification status and controlled onboarding.
- Product catalogue, units of measure, SKU/barcode, tax classification and reorder policy.
- Purchase requests, budgets, purchase orders, goods-received notes, supplier invoices, credit notes and returns.
- Three-way matching with line-level quantity, price, tax and delivery variance handling.
- Supplier terms, due dates, partial receipts, partial bills and partial payments.
- Approval limits enforced on the server, including aggregation of related transactions and anti-splitting controls.

### 3. Inventory and warehouse
- Multi-location stock ledger, transfers, reservations and stock counts.
- Batch/lot, expiry and serial tracking where relevant.
- Immutable movement history and negative-stock prevention.
- Moving weighted-average costing initially, subject to accountant-approved policy.
- Landed-cost allocation, damaged/expired stock, returns and write-offs with evidence and approvals.
- Reorder recommendations that show inputs and assumptions; never auto-purchase.

### 4. Sales and receivables
- Quotations, sales orders, delivery notes, invoices, credit notes, receipts and customer balances.
- Price lists, discounts and approval thresholds.
- Payment allocation, partial settlement and overdue ageing.
- Customer statements and exportable documents.
- Sales channel and order-source reconciliation.

### 5. Accounting and financial control
- Chart of accounts, accounting periods, journals, sub-ledgers and trial balance.
- Accounts payable/receivable, cashbook, bank and payment-provider reconciliation.
- Journal proposals generated from validated source events with idempotency.
- Maker-checker controls and independent preparer, approver and poster identities.
- Posted entries immutable; corrections by linked reversals/adjustments.
- Period locks, audit trail, source links and reproducible calculation versions.
- Financial statements: profit and loss, balance sheet, cash flow, trial balance and general ledger detail.

### 6. Tax and regulatory intelligence
- Source registry for official federal, regional and sector authorities.
- Monitor official publications and preserve source URL, publication date, retrieval time, document hash and jurisdiction.
- Separate draft, enacted law, regulation, directive, official guidance and commentary.
- Compare document revisions and clauses; show exact source evidence and uncertainty.
- Map potential impact to versioned tax configurations and product workflows.
- No tax rule activation, legal conclusion or filing submission without qualified review and recorded approval.
- Clearly disclose monitoring coverage and source failures; no claim to detect unpublished rules.

### 7. Managed accounting service workspace
- Multi-client engagement isolation, onboarding checklist and service scope.
- Monthly close calendar, document requests, evidence inbox and exception queue.
- Preparer/reviewer/approver responsibilities, task ownership and service-level tracking.
- Client-facing reports and secure export.
- Explicit boundary between bookkeeping support, tax preparation, regulated accounting/audit work and official filing.

### 8. Intelligence and automation
- Deterministic alerts for due dates, low stock, unmatched statements, duplicate invoices and policy breaches.
- AI document extraction with field-level confidence and reviewer correction.
- AI-generated explanations and draft reports linked to source evidence.
- Agent actions limited by tenant, role, tool permission, action risk and approval policy.
- Full audit records for prompts/tool actions that affect business workflows; never expose one tenant's data to another.

## Interface quality standard

The interface is a core product capability, not decoration.

- Consistent design tokens for typography, spacing, surfaces, borders, states and motion.
- Stable shell: navigation, company context, global search, notifications, help and user menu.
- Every page has a clear title, purpose, primary action, contextual filters and visible data status.
- Tables support search, sort, filters, pagination, column alignment, totals, empty states and export where appropriate.
- Forms use explicit labels, sensible defaults, inline validation, keyboard support, draft preservation and confirmation for irreversible actions.
- Destructive and financial actions show a review step with amount, counterparty, source and consequence.
- Loading skeletons, no-results states, permission-denied states, stale-data warnings, network failures and retry paths are designed—not left to browser defaults.
- Responsive behaviour is tested at narrow mobile, tablet and desktop widths.
- Accessibility target: WCAG 2.2 AA where practicable; test keyboard navigation, focus, contrast and screen-reader semantics.
- Avoid gratuitous animation, oversized dashboards, fake charts and decorative controls without real actions.
- Use real data density appropriate to accounting and operations; provide detail views rather than forcing all information into cards.

## Architecture and data controls

- Keep pure domain logic independent from React and database clients.
- Use server-side application services for authorization and state transitions.
- Supabase/Postgres is the intended persistence layer; confirm actual schema, RLS, constraints, triggers and migrations before wiring UI.
- Tenant/company ID must be derived from authenticated membership, never trusted from a client-supplied field alone.
- Apply least-privilege RLS to every tenant-owned table; test both allowed and denied access across two tenants.
- Store documents in private buckets with signed, short-lived access and metadata/hash verification.
- Use append-only audit events for sensitive transitions.
- Use idempotency keys for imports, payment events, journal generation and external callbacks.
- Validate all money and quantity arithmetic with integer minor units/scaled quantities.
- Use migrations that are forward-only where safe, with documented recovery/rollback strategy.
- Keep secrets server-side; never expose service-role keys or provider credentials to browser code.
- Instrument errors, latency, failed jobs, data freshness and external integration health without logging sensitive payloads.

## Delivery sequence and release gates

### P0 — establish a safe foundation
1. Reconcile current repository branches/PRs and choose one canonical integration path.
2. Audit Supabase schema, migrations, RLS policies, triggers, indexes and storage configuration read-only.
3. Review existing financial and procurement domain logic with adversarial tests.
4. Define canonical tenant, user, role, approval and audit contracts.
5. Add migration and RLS tests before connecting production UI.
6. Resolve the Vercel deployment-rate blocker and establish a reliable preview/staging release path.

**Exit gate:** architecture and database behaviour are documented; no unresolved critical authorization flaw; CI is green; no production data mutation.

### P1 — persistent operating core
1. Authentication and company membership.
2. Tenant-scoped persistence for suppliers, products, purchase orders, receipts and supplier bills.
3. Server-side procurement state machine and three-way matching.
4. Inventory movements and valuation snapshots.
5. Proposed journals and independent approval/posting controls.
6. Audit history and document evidence storage.

**Exit gate:** two-tenant isolation tests pass; end-to-end procurement scenario passes; duplicate submissions are idempotent; every state transition is auditable.

### P2 — complete financial operations
1. Sales, receivables and customer statements.
2. Cashbook, bank import and payment-provider settlement reconciliation.
3. Period close, trial balance and financial statements.
4. Exception management, reversals and locked periods.

**Exit gate:** reconciled sample period agrees from source documents through sub-ledgers to general ledger; accountant review completed.

### P3 — Ethiopian regulatory and service readiness
1. Official-source monitoring and provenance.
2. Human-reviewed tax rule registry with effective dates.
3. Accounting-service client onboarding and close workflows.
4. Qualified professional review of service scope and tax/accounting treatment.
5. Security, privacy, backup/restore and operational readiness checks.

**Exit gate:** documented authority coverage, approved rules, tested restore, service scope reviewed and no automated filing without authorization.

### P4 — product polish and scale
1. Complete responsive interface and accessibility audit.
2. Global search, saved filters, bulk operations and keyboard shortcuts.
3. Import/export templates and guided onboarding.
4. Performance budgets, monitoring, support tooling and release notes.
5. Customer usability testing and measured onboarding completion.

**Exit gate:** critical journeys pass on mobile/tablet/desktop; no dead controls; support and incident processes exist.

### P5 — controlled intelligence
1. AI-assisted document extraction with reviewer corrections.
2. Exception summaries and evidence-grounded explanations.
3. Read-only agents first; then low-risk reversible actions.
4. Human approval for all financial, legal, tax and supplier commitments.
5. Evaluation sets, red-team tests, audit and per-tenant tool permissions.

**Exit gate:** measurable accuracy and failure handling; agent cannot cross tenant boundaries or execute unauthorized consequential actions.

## Acceptance test catalogue

At minimum, maintain automated tests for:
- tenant A cannot read/write tenant B records or documents;
- unauthenticated users cannot access protected routes or APIs;
- a user cannot elevate their own role or approve their own transaction;
- Founder B's ETB 2,000 per-transaction and ETB 10,000 monthly delegated purchasing limits aggregate related transactions and block splitting;
- purchase order cannot be received before approval;
- cumulative accepted plus rejected receipt quantity cannot exceed order quantity;
- supplier invoice must match supplier and purchase order;
- price, quantity, tax and arithmetic variances create explicit exceptions;
- duplicate imports and webhook events do not duplicate financial records;
- inventory never becomes negative without an approved adjustment policy;
- journal debits equal credits and use active accounts in an open period;
- posted journals cannot be edited or deleted;
- reversals preserve original entries and audit links;
- tax rules require source, jurisdiction, effective period and reviewer approval;
- AI output cannot directly post, pay, approve, submit or activate a rule;
- stale/offline UI state never claims cloud synchronization;
- every primary control has a real action, accessible label and visible success/failure feedback.

## Current known baseline and constraints

- The existing Control Tower UI uses browser local storage and is not a connected multi-user ERP.
- The repository contains deterministic ledger and procurement calculation foundations; these functions calculate/propose but do not persist, approve or post.
- A connected Supabase project has an existing schema and migrations, but it must be audited before production wiring. Do not assume the browser app is connected to those tables.
- Vercel previously returned a deployment-rate-limit failure. Verify current deployment capacity before claiming a release.
- Ethiopian tax and regulatory rates must not be guessed or hardcoded.
- No real customer, supplier, bank, tax or financial records may be fabricated for demos or tests.

## Operating rule for future work

For every increment: inspect current state → define acceptance criteria → implement the smallest coherent slice → add tests → run lint/typecheck/tests/build → review security and failure states → open PR → verify checks and mergeability → merge only when safe → deploy only when deployment capacity and release gates permit → verify the live result. Report exact commit, PR, CI, merge and deployment status separately.
