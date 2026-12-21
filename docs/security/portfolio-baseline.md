# Security baseline — Palma Trade OS

This repository adopts the portfolio [Security & Resilience Standard](https://github.com/yarednegatuassefa-coder/home/blob/main/standards/portfolio-security-resilience.md). This file supplements, and does not replace, `AGENTS.md`, the architecture blueprint, finance/procurement specifications or database policies.

## Assets and trust boundaries
- Financial journals, procurement approvals, supplier/customer records, inventory valuations, regulatory evidence, identity credentials and audit history are high-impact assets.
- Preserve strict company/tenant isolation across auth, database roles, RLS, API handlers, jobs, exports, caches and storage.
- Development, test/staging and production must use separate credentials and data. Tests use synthetic fixtures.
- Keep Supabase service-role credentials server-only; never expose secrets in client bundles or logs.

## Critical controls
- Authorization is server-side and default-deny. A role label or hidden UI control is not sufficient.
- AI may prepare recommendations and draft evidence; deterministic domain logic validates amounts, tax, stock and journal balance. Human-authorized users approve consequential procurement and accounting actions.
- No AI or background agent may independently post journals, change approval limits, grant permissions, apply production migrations or deploy.
- Preserve immutable/auditable transitions for approvals, receipts, invoices, valuation, AP and journal posting.
- Enforce idempotency and concurrency controls on posting and import operations.
- Run authorization-negative tests, tenant-boundary tests and financial invariants for changes to privileged or money-moving paths.

## Release and recovery
- Review dependency and secret-scan findings; block release on exposed credentials, cross-tenant access, broken authorization or financial-integrity regressions.
- Production migrations, secret changes and deployments require explicit human approval and a rollback/recovery plan.
- Maintain encrypted backups and periodically prove restoration; record incident and recovery ownership.

## Status
Adoption is in progress. Do not treat this policy file or a green CI run as proof that every control is implemented. Track evidence, exceptions and residual risk in the project security status register.