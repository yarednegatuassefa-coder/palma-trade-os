# Palma public digital platform — implementation boundary

## Application boundary
- The corporate site is a standalone Next.js Vercel project rooted at `corporate-site/`.
- It must not import ERP server modules, connect directly to the ERP database, or contain ERP service-role credentials.
- Customer, supplier, candidate, investor and buyer data must live behind a dedicated public-platform backend with independent authentication and data access policies. Do not reuse broad ERP credentials in the browser.
- ERP integration must be a server-to-server adapter with a narrow allowlist of operations, short-lived credentials, request validation, rate limits, audit events and explicit mapping of only the fields a channel is authorised to see.

## Channel delivery sequence
1. Public information: corporate profile, approved news, verified catalogue and approved vacancies.
2. Identity and access: customer, supplier, candidate and partner authentication; MFA for privileged roles; verified organisation membership; role and record-level authorisation.
3. Transactions: supplier onboarding, B2B quotations/orders, customer order visibility, storefront cart/checkout and careers applications.
4. ERP integration: read-only scoped queries first; transactional commands only after idempotency, approvals, reconciliation and audit controls are implemented.

## Editorial CMS and publication approvals
- Content states: draft -> submitted -> review -> approved -> scheduled/published -> archived.
- Author, editor, approver and publisher are distinct permissions. A content author cannot approve and publish their own high-impact corporate, legal, financial, product, vacancy or investment content.
- Every revision records author, timestamp, change summary and source evidence. Approval records identify approver and approved revision hash.
- Public routes read only published revisions. Drafts and preview tokens are never indexed or exposed through public APIs.
- Rollback republishes a previously approved revision; it does not erase the audit trail.

## Data classification
- Public: approved corporate facts, public products, published vacancies and public announcements.
- Restricted: supplier applications, customer account data, candidate data, negotiated pricing, investor correspondence and partner documents.
- Confidential: ERP ledger, bank data, payroll, employee files, supplier bank details, internal approvals and management reports.
- Restricted/confidential data must never be included in public HTML, static generation, client bundles, public search indexes or analytics events.

## Analytics and privacy
- Optional analytics are disabled by default and must not load before consent.
- Do not send names, email addresses, account identifiers, order contents, candidate data, supplier data or free-text enquiry contents to analytics.
- Provide reject/accept controls and persist the preference. Analytics provider, retention period, legal basis and privacy notice must be approved before activation.

## Performance, language and SEO
- Mobile-first layout, responsive images, minimal client JavaScript, compressed assets and server-rendered public content.
- English and Amharic content must be reviewed by a fluent human before publication.
- Public pages use canonical metadata, sitemap and structured data. Account and private portal paths are excluded from indexing.

## Current implementation state
The channel routes are UX foundations and explain the intended functions. They do not yet authenticate users, accept applications, process orders/payments, store customer/supplier records, publish CMS content or call ERP APIs. Those capabilities require a configured backend, identity provider, verified company data, payment/fulfilment providers and operational policies. No transaction is represented as active until end-to-end tests pass.
