# PALMA Core v6 — Procurement execution integration

**Status:** Active engineering gate. Procurement v2 remains disabled by default. This document records the current source-control state; it is not production authorization.

## Current verified repository state (18 December 2026)

- The current-mainline supplier-to-pay implementation from PR #93 is present on `main`: supplier master, purchase-order lines, goods receiving, three-way invoice matching, AP proposals and freight valuation proposals.
- The effective-dated Founder B purchasing policy from PR #94 is present on `main`. Launch limits remain ETB 2,000 per order, ETB 2,000 per related commitment and ETB 10,000 per Ethiopia-local calendar month; changes are prospective and require Founder A activation.
- Procurement v2, receiving and payables routes are gated by `NEXT_PUBLIC_PALMA_PROCUREMENT_V2_ENABLED`. Keep the flag absent/off until this document's command and data-integrity gates are complete.
- The PALMA Core permission registry and transaction-authoritative purchase-request command work from PR #65 exists under `supabase/proposals`, not production migrations. Its SQL must not be applied to production or treated as active authorization.
- The older PR #54 procurement branch is superseded by the current-mainline rebuild. Do not merge or revive its stacked branch.
- The nine historical production migrations and eleven original advanced procurement migrations are inventoried in `docs/production-migration-inventory.md`. The live production baseline remains a separate release gate.

## Confirmed implementation gaps

### 1. One supplier identity across the company

The current procurement UI still loads quotation suppliers from `counterparties` and operational suppliers from `suppliers`. Purchase orders and AP use the operational supplier master; quote records still use counterparty IDs. The UI exposes separate prospect and operational supplier creation paths.

Required implementation:
1. Define `suppliers` as the canonical operational supplier identity.
2. Add a company-scoped, immutable mapping from legacy supplier counterparties to canonical supplier IDs. Do not assume UUIDs match.
3. Migrate existing quote references through that mapping and preserve quote provenance.
4. Change quote capture, quote display, evidence audit and price-dispersion projections to resolve the canonical supplier.
5. Make new supplier onboarding one workflow: pending identity review, evidence capture, authorized verification, then activation.
6. Keep a compatibility view or explicit mapping for legacy records; never silently duplicate suppliers or fabricate verification.

Acceptance tests: same-company mapping; cross-company rejection; duplicate TIN handling; legacy quote continuity; no orphan quote; pending suppliers cannot be used for POs; verified actor/evidence immutable; rollback leaves both registries unchanged.

#### Captured schema facts and migration constraints

The repository's captured pre-procurement production snapshot (docs/production-schema-snapshot) establishes the legacy shape:

- counterparties has id, company_id, kind, legal_name, trading_name, tin, contact fields, status, notes and created_at; it has no historical created_by column.
- purchase_orders.supplier_id has the legacy constraint purchase_orders_supplier_id_fkey to counterparties(id).
- supplier_quotes.supplier_id has supplier_quotes_supplier_id_fkey to counterparties(id); quote rows also carry company_id.
- expenses.supplier_id also references counterparties(id) and must not be broken as a side effect of procurement consolidation.
- The current 20261211105000_palma_supplier_master_v1.sql adds suppliers.created_by NOT NULL and purchase_orders_supplier_company_fk to (suppliers.id, suppliers.company_id), but does not remove the legacy PO foreign key or migrate quotation references.

Consequences for the implementation:

1. A new operational supplier UUID cannot be assumed to equal a legacy counterparty UUID. Use an explicit, immutable, company-scoped crosswalk with uniqueness in both directions; reject ambiguous or cross-company mappings.
2. Do not backfill historical created_by with a founder or another convenient user. That would falsify provenance. The migration must represent historical creator as unknown/legacy-imported and record the migration actor separately; live supplier creation must continue to require auth.uid().
3. Migrate PO and quote references transactionally through the crosswalk. Preserve the old counterparty records while other modules (expenses, invoices, sales and retailer interviews) still depend on them.
4. Remove the old PO/quote foreign keys only after every referenced legacy supplier has a valid same-company canonical mapping and the replacement constraints validate. Abort the migration on any orphan, duplicate or ambiguous mapping.
5. Keep supplier operational status separate from identity/tax verification. Legacy active status is not evidence of verification; do not silently mark legacy suppliers verified.
6. Add rollback and two-company PostgreSQL tests before the migration can be considered mergeable. This migration remains source-only until the disposable replay and Supabase compatibility review pass.

### 2. Core permissions must authorize the actual database transition

The Core registry proposal defines explicit permissions, but procurement v2's current UI still contains direct table writes for request creation/submission/approval and supplier status changes. The PO approval action also needs a single database-authoritative command. A client-side role check is not authorization.

Required implementation:
1. Reconstruct and validate the Core registry proposal sequence against the production baseline in disposable PostgreSQL.
2. Create narrow authenticated RPC commands for request create/submit/approve/reject, supplier verification, PO create/approve, receipt create/post, invoice create/submit/match and policy activation.
3. Derive the actor exclusively from `auth.uid()`; do not accept browser-supplied actor IDs, roles, grants or approval identities.
4. Check active membership, exact company/resource scope, explicit allow grants, deny precedence and grant validity inside the same transaction as the state change.
5. Serialize protected commands and permission revocations on the same company policy-version row.
6. Add immutable idempotency receipts and stable command identifiers.
7. Revoke direct browser INSERT/UPDATE paths for protected state transitions. Keep reads RLS-scoped.
8. Do not seed business-role permission grants automatically. Registry administrator bootstrap requires its separate two-person procedure.

Acceptance tests: spoofed actor/company rejection; missing grant denied; explicit deny overrides allow; expired/revoked grant denied; permission revocation races serialize; self-approval denied; replay returns the same resource; idempotency key with changed payload rejected; cross-tenant commands fail; no direct table mutation path remains.

### 3. Supplier verification and operational activation

A supplier's operational status and verification status must be distinct. A record can be pending review, verified, active, inactive or blocked; activation must not itself imply tax/identity verification.

Required implementation: immutable verification events containing reviewer, timestamp, evidence references, evidence type and decision; separate status transition; explicit permission and maker/checker for verification; PO creation checks active status and valid verification evidence (or a narrowly scoped, reasoned exception).

### 4. Request scope and PO maker/checker

Current purchase requests are monetary-ceiling records, not line-level requisitions. Until request lines exist, the interface and documentation must say so. PO creation must remain within the approved monetary ceiling and approved authority envelope/group. PO approval must require immutable `created_by`, a distinct approver, explicit `procurement.purchase_order.approve`, and the existing Founder B caps enforced atomically.

Required implementation: add immutable PO creator attribution; database command for approval; enforce request/initiative/group relationship and budget aggregates under locks; preserve cancellation commitments; add request-line model before claiming product-level requisition traceability.

### 5. Financial completion after three-way match

The current supplier-to-pay vertical creates match evidence and AP/freight proposals. It does not complete the financial lifecycle.

Remaining build:
- GRNI accrual and clearing;
- inventory cost layers and landed-cost allocation posting;
- AP liability journal proposal, independent approval and posting;
- supplier payment instruction, approval and execution boundary;
- bank statement import and reconciliation;
- tax/withholding configuration with evidence and effective dates;
- period close and full financial statements;
- source-document storage, retention and audit links.

All monetary calculations remain deterministic and use exact decimal/minor-unit arithmetic. AI may explain discrepancies but cannot calculate authoritative balances or post.

## Delivery order and merge gates

1. **Supplier identity consolidation** — schema migration, backfill mapping, UI/projection update, disposable PostgreSQL tests.
2. **Core permission registry release candidate** — baseline replay, proposal sequence tests, Supabase compatibility and security review.
3. **Procurement command integration** — all protected mutations through authenticated RPCs; direct writes revoked; concurrency/idempotency/tenant tests.
4. **Supplier verification + maker/checker** — immutable evidence and PO creator/approver separation.
5. **Procurement end-to-end staging** — request → PO → receipt → invoice → match → AP/freight proposal, including partial receipt and cumulative invoice tests.
6. **Finance completion** — GRNI, inventory valuation, AP journals, payment and reconciliation.
7. **Controlled production release** — live schema/migration-history reconciliation, verified backup and restore, approved migration window, feature flag only after release.

Each code PR must be independently reviewable, based on current `main`, have green required CI including PostgreSQL baseline reconstruction, and state its production/feature-flag boundary. Do not merge stacked branches out of order. Do not bypass failing checks or use production as a test environment.

## Explicit non-goals for this phase

- No AI procurement agent with write authority.
- No automatic supplier ranking or purchase recommendation.
- No automatic AP journal posting or supplier payment.
- No fabricated supplier/customer/business records.
- No production migration, feature-flag activation or deployment without the separate release approval.
