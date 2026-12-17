# Palma Pull Request Review Policy

## Critical blockers
- Cross-company/tenant data exposure, RLS bypass, service-role key in client code, unauthenticated access, or authorization based on client-supplied company/user identity.
- Fabricated suppliers, retailers, quotations, prices, demand, approvals, transactions, tax/legal conclusions or integration status.
- Financial arithmetic using floating-point values as an authoritative calculation; unbalanced journals; duplicate financial effects; direct edits to posted history.
- Purchase, payment, accounting, legal, tax, inventory or permission changes that bypass approved policy, segregation of duties or required human authorization.
- Production database/schema/data mutation without a reviewed migration, recovery plan and explicit approval.
- AI/model output treated as verified source evidence or permitted to approve, post, pay, commit, change legal rules or bypass policy.

## Mandatory review focus
- Preserve server-derived identity, company membership, role and PostgreSQL RLS.
- Preserve maker-checker and delegated purchasing authority; related transactions must not be split to bypass thresholds.
- Keep deterministic finance/procurement calculations separate from AI analysis and UI presentation.
- Treat supplier quotes and commercial records as unverified evidence until reviewed by an authorized human.
- Every read-only analytical result must disclose scope, source fields, date/window and missing evidence; never imply that a clean data-quality audit proves commercial validity.
- No production data or secrets in test fixtures, prompts, logs, screenshots or PR descriptions.

## Verification and reporting
- Report findings with severity, file/line, impact and reproducible evidence.
- Run relevant synthetic unit tests, typecheck, lint, architecture checks and production build.
- For migrations, RLS, finance, procurement authority or tenant isolation, require database-level tests and independent review.
- A green build is not proof of production readiness. AI review is advisory; a human owns merge and release decisions.

## Approval boundary
Do not auto-merge, deploy, run production migrations, import live commercial data, change authority limits, create purchase commitments or initiate payments.
