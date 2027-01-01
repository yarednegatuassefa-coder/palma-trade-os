# Palma Accounting Service and Software Operating Model

## Product decision

Build one multi-client accounting operations platform with two commercial delivery modes:

1. **Managed accounting service first:** Palma's own operator team uses the platform to deliver monthly bookkeeping, reconciliations, tax workpapers and reporting to a small initial cohort of Ethiopian SMEs.
2. **Software for accounting firms second:** the same reviewed workflows, controls and tenant isolation become a subscription product for licensed accounting firms and in-house finance teams.

The service model is the validation channel, not a separate codebase. It exposes real document quality, exception rates, client onboarding costs, monthly close times, tax-rule gaps and willingness to pay before Palma scales software distribution.

## Operating boundary

Palma software is not itself a licensed accountant, auditor, tax agent or government filing portal. Where Ethiopian law requires a licensed professional or authorized representative, that person or firm must perform or supervise the regulated activity. Palma provides workflow, evidence management, calculations from approved rules, review controls and report generation.

No claim of autonomous filing is made. A filing package may become `authorized_for_external_submission`; it is not marked submitted until an approved external channel returns a receipt identifier and submission timestamp.

## Core multi-client model

Every operational record is scoped to a tenant/client:
- Client legal identity, entity type, jurisdiction and base currency.
- Engagement, service modules, scope, start/end dates and assigned team.
- Period close, tasks, evidence references, proposed journals, reconciliations, tax workpapers and reports.
- Role grants and client membership.
- Immutable event history for material changes and approvals.

The application must enforce tenant isolation server-side and at the database row level. Hiding another client's records in the UI is not access control. Public repositories must contain only synthetic fixtures and public legal materials, never customer identity documents, invoices, bank statements, payroll data or tax identifiers.

## First managed-service package

Start with a narrow, repeatable package for low-complexity businesses:
- Monthly transaction capture and categorisation.
- Sales/purchase ledger maintenance.
- Bank and supplier reconciliation.
- Expense evidence and exception reporting.
- Draft trial balance and management reports.
- Tax workpaper preparation only for tax types supported by verified, effective-dated rules.
- Filing calendar reminders and human-reviewed filing pack.

Do not promise payroll, customs, complex inventory, multi-branch consolidation, audit, statutory sign-off or direct eTax submission until each workflow and professional requirement is verified.

## Monthly operating cycle

1. **Engagement acceptance:** verify identity, business registration, scope, authorized contacts, data-processing terms, tax registrations and opening balances.
2. **Evidence intake:** client uploads or forwards source documents through an authenticated channel; each artifact receives tenant ID, source, uploader, timestamp, hash and document type.
3. **AI-assisted processing:** OCR and classification propose supplier, date, amount, currency, tax treatment and account. Low-confidence or conflicting fields become exceptions.
4. **Deterministic accounting:** approved source facts feed ledgers, reconciliation and valuation calculations. AI never writes directly to the ledger.
5. **Month-end review:** operator resolves exceptions; independent reviewer checks reconciliations, journals, tax workpapers and reports.
6. **Client confirmation:** obtain explanations or sign-off for missing evidence and unusual transactions.
7. **Authorization:** distinct authorized people approve journals and tax packages. Submission is a separate action with an external receipt.
8. **Delivery:** provide financial reports, reconciliations, tax schedules, outstanding-item list and evidence index.
9. **Close and archive:** lock the period, preserve audit events and carry unresolved items forward explicitly.

## Roles and segregation

- Client contributor: supplies evidence and responds to questions.
- Bookkeeping operator: captures and prepares work.
- Reviewer: independently reviews reconciliations, proposed journals and tax workpapers.
- Authorized approver: approves consequential accounting/tax actions.
- External submitter: authorized person who submits filings through an approved channel.
- Platform administrator: manages tenant access, never silently overrides financial approvals.

Preparation, approval and posting/submission identities must be distinct where the control policy requires. Break-glass actions need reason, elevated authorization and immutable audit events.

## Pricing and unit economics validation

Do not assume ten clients make the operator a millionaire. Validate price and labour per client. For each pilot client measure:
- monthly recurring fee collected;
- operator minutes per month;
- reviewer minutes per month;
- onboarding hours and document cleanup;
- exception rate and missing-evidence rate;
- gross margin after professional review and support;
- collection delay and churn.

Only scale a package when two consecutive monthly closes meet quality and margin thresholds. Pricing should be based on transaction volume, branches, payroll/inventory complexity, filing scope and service-level expectations—not simply a flat fee that underprices difficult clients.

## Platform roadmap

### Foundation in this PR
- Tenant-aware client engagement domain object.
- Monthly close task engine with evidence references.
- Maker-checker journal approval gate.
- Three-person tax preparation/review/authorization gate.
- Legal clause extraction, deterministic version comparison and module impact proposal.
- Strict structured-output contract for AI interpretation, with exact quotation checks.
- PDF text extraction using Poppler; scanned PDFs are flagged for OCR rather than silently treated as empty.

### Next implementation
- Supabase development-branch schema for tenants, memberships, clients, engagements, evidence, workpapers, task events, journal proposals, filing packages and audit log.
- Row-level security and server-side authorization tests.
- Secure client document intake, malware scanning, encrypted object storage and retention policies.
- OCR pipeline for scanned PDFs and image receipts, including Amharic validation.
- AI provider adapter using structured output; validate all model output against source excerpts.
- Review queue, proposed updates, notification and approval UI.
- Client portal, accounting firm workspace and monthly report delivery.

### Production gates
- No production schema migration without reviewed migration, tested rollback and explicit approval.
- No live client records in the public repository or test fixtures.
- No autonomous tax/legal activation.
- No direct ledger posting by an AI model.
- No filing marked submitted without a government/authorized-channel receipt.
- No tenant isolation claim until RLS and authorization tests pass.

## Regulatory intelligence pipeline state semantics

- `discovered`: official index link found.
- `retrieved`: official document bytes fetched and hashed.
- `extracted`: text extraction completed; scanned/image-only files are instead `ocr_required`.
- `compared`: clause changes detected against a prior version of the same document identity.
- `proposed`: module-impact proposal generated; not a legal conclusion.
- `needs_legal_review`: waiting for qualified review of source, legal status, commencement, jurisdiction and applicability.
- `approved`: authorized reviewer approved a versioned interpretation/rule.
- `active`: separately activated under controlled release; only then may the relevant deterministic engine use it.
- `rejected` or `superseded`: retained for audit, excluded from current rule evaluation.

A different URL for an amending instrument is not automatically assumed to amend a particular earlier law. Cross-document amendment relationships require explicit source evidence and review.
