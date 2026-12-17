# Procurement evidence audit — engineering task brief

**Task ID:** PALMA-PROC-EVIDENCE-AUDIT-001
**Project:** Palma ERP / Procurement
**Branch / base:** `feat/procurement-evidence-audit` / `main`
**Risk:** Medium
**Data class:** Internal business data; implementation tests use synthetic fixtures only.

## Requester's hypothesis
Procurement decisions are currently harder to review because the quotation register displays evidence fields but does not summarize missing, expired, unverified or internally inconsistent quotation evidence. A deterministic read-only audit can make gaps visible before a human evaluates a purchase request.

## Objective and affected users
Give authorized Palma procurement and founder reviewers a clear, evidence-based view of quotation completeness and verification gaps without changing supplier, quote, purchase-request or purchase-order records.

## Observable definition of done
- A pure deterministic audit accepts quotes, supplier and product references, and an explicit as-of date.
- It identifies missing supplier/product references, prospect suppliers, unverified quotes, expired or invalid validity dates, missing source references, missing/invalid MOQ or lead time, unsupported currency and invalid cost values.
- Results include stable issue codes, severity and counts; they never rank suppliers, recommend a purchase, verify a supplier or authorize spend.
- Procurement UI displays a read-only audit summary and bounded issue list.
- Synthetic tests cover clean, incomplete, expired, invalid, duplicate-like and boundary cases.
- Existing procurement and finance tests remain green.
- No database schema, RLS policy, production data, supplier status, purchase authority, or transaction state changes.

## Constraints
- Preserve Supabase authenticated session and RLS; the audit only receives data already returned to the authorized company-scoped procurement page.
- Use exact date handling and explicit ETB currency; do not introduce authoritative financial calculations or floating-point cost totals.
- The audit must be pure and deterministic, with no network, model, provider, persistence, side effects or hidden assumptions.
- Treat every quote as evidence, not a purchase commitment. Unverified and expired records remain unchanged.
- Keep output bounded to the current loaded quote set and a maximum of 100 displayed issues.

## Explicitly out of scope
- Supplier verification, supplier due diligence, quotation approval, purchase recommendation, supplier ranking, PO creation, goods receipt, invoice matching, AP posting, payments or accounting journals.
- AI provider/model integration, agent runtime, external data transfer, scheduled jobs or production database access.
- New migrations, RLS changes, production configuration or deployments.

## Risks and unknowns
- The current UI's quote dataset is bounded only by the existing query; the audit must not claim completeness beyond loaded rows.
- A supplier status of `prospect` is known to be created by the current UI; other status values must not be guessed.
- Source-reference fields are operator-entered evidence labels, not proof that a document has been authenticated.
- A clean audit means required fields are present, not that the quotation is authentic, commercially reasonable or legally compliant.

## Human decision gates
Only a designated human may verify a supplier or quote, approve a purchase request, authorize a PO, change purchasing limits, accept a financial/tax treatment, or approve any migration or production release.

## Rollback / recovery
Remove the audit import, UI panel, pure module, tests and task documentation. The existing quotation register and persisted records remain unchanged.


## Implementation report
- Added `src/lib/finance/procurement-evidence-audit.mjs` and synthetic tests.
- Added a read-only audit panel to the authenticated Procurement workspace. It uses only the already-loaded company-scoped suppliers, active products and quotation records.
- Added `source_document` to the existing quotation read projection so missing source references can be flagged.
- Added the audit tests to `npm run test:procurement`.
- No supplier, quotation, request, order, accounting, inventory, membership or production data was modified. No schema/RLS migration, model/provider, agent runtime, purchase recommendation, approval or deployment was added.
- Verification is pending CI on the feature branch.


## Verification report
- **Latest verified commit:** \`0b88317fc30a6b61513771686befdb3cd452c075\`, PR #79.
- **CI:** all three GitHub Actions jobs passed: \`verify\`, \`postgres-finance-integration\`, and \`postgres-production-baseline-reconstruction\`; Vercel preview comment check passed.
- **Verify job:** \`npm run lint\`, \`npm run typecheck\`, \`npm test\`, main application build, corporate-site dependency install and build all passed.
- **Database integration:** disposable PostgreSQL finance invariants and production-baseline reconstruction, two-tenant RLS, permission registry, procurement command, concurrency, rollback and approval serialization tests passed.
- **Not verified:** No real supplier quote was reviewed; no production database or store/business data was accessed; no owner procurement decision or store acceptance was performed.
- **Release status:** PR only, open and unmerged. No production migration or deployment.
