# PALMA Core v6 — Procurement execution integration review

**Status:** Design gate for integrating open PR #54 into PALMA Core v4–v5. This document does not merge PR #54, apply migrations or activate production features.

## Decision

Do not reimplement purchase-order lines, goods receiving, supplier invoices or three-way matching in a second set of tables. PR #54 already contains a substantial candidate execution vertical:

- supplier master and purchasing authority envelopes;
- related-transaction groups and delegated purchasing limits;
- purchase-order lines and goods receipts;
- accepted-stock inventory movement posting;
- supplier invoice intake, three-way match evidence, AP proposals and freight valuation proposals.

The next phase is to reconcile that existing work with the new PALMA Core authority contract. The domain records and financial evidence should remain the systems of record; Core supplies authenticated identity, explicit permissions, transaction serialization and command receipts.

## Blocking integration findings

### 1. Supplier identity is split across two registries

The existing schema has `public.counterparties` with `kind='supplier'`, and `public.supplier_quotes.supplier_id` references `counterparties(id)`.

PR #54 adds `public.suppliers`, then adds a composite foreign key from `purchase_orders(supplier_id, company_id)` to `suppliers(id, company_id)`. It does not remove the existing `purchase_orders.supplier_id -> counterparties.id` foreign key. The PR #54 UI's supplier-master form inserts only into `suppliers`, while its PO form selects from `suppliers`. A newly created supplier therefore does not satisfy the old counterparties foreign key unless a second matching counterparty row is also created.

The quote UI still reads/writes `counterparties` and `supplier_quotes`, so quote evidence is not canonically linked to the new supplier master used by POs and AP.

**Required resolution:** designate `public.suppliers` as the canonical supplier registry; migrate/map legacy supplier counterparties and quote references; replace the old purchase-order supplier FK with the company-scoped supplier FK; update supplier-quote references and all UI queries. Do not dual-write independent supplier records.

### 2. Procurement commands do not yet use PALMA Core permissions

PR #54's `create_purchase_order_with_lines`, `create_goods_receipt_with_lines`, `create_supplier_invoice_with_lines` and `match_supplier_invoice` functions bind the actor to `auth.uid()` and apply membership/role checks, but they do not consult the Core permission registry.

The PO approval UI also performs a direct status update. The current Core contract requires explicit namespaced grants, deny precedence, exact company scope, a policy-version lock for protected state changes, and immutable idempotency/command evidence.

**Required resolution:** add explicit permissions for PO creation/approval, receipt creation/posting, supplier invoice creation/submission and matching. Wrap each state-changing operation in a narrow authenticated command that checks `auth.uid()`, active membership, company scope and current grants inside the same transaction. The permission/revocation path and protected command must contend on the same company policy-version row. Remove direct browser status mutations.

### 3. Purchase-request approval needs to remain the authoritative gate

The Core command now requires a distinct active Founder A with an explicit `procurement.request.approve` grant to approve or reject a submitted request. The PO command must preserve this invariant and must not create an order from a draft, submitted or rejected request.

PR #54 adds initiative-envelope and commitment-group fields, but the current request is still a header with purpose and estimate rather than persisted requested product lines. PO lines are checked against the approved request's total estimate, not against approved request-line quantities/products.

**Required resolution:** either add immutable, company-scoped request lines before submission, or explicitly treat the approved request as a monetary ceiling with a documented scope description. Do not imply line-level request-to-order traceability until it exists. PO lines must never exceed the approved request's total ceiling.

### 4. Supplier activation is not verification

The PR #54 supplier-master trigger creates new supplier records with status `active` while its message describes them as pending review. PO creation requires status `active`. There is no separate verified identity/tax evidence state in the supplier master contract.

**Required resolution:** separate operational status from verification status. New suppliers should be non-verified; PO creation must require the defined verification gate or an explicitly approved exception. Preserve who verified the supplier, when, and what evidence was reviewed.

### 5. PO approval needs actor attribution and independent authority

The existing purchase-order header has `approved_by` and `approved_at`, but no reliable `created_by` field in the captured baseline. A direct status update plus a role/amount trigger does not prove maker/checker separation.

**Required resolution:** add immutable `created_by` attribution to the PO header and route approval through a dedicated Core command. Add `procurement.purchase_order.approve`; preserve the Founder B ETB 2,000 per-related-commitment and ETB 10,000 monthly controls as additional domain invariants, not substitutes for explicit permission grants.

### 6. Receiving and AP must preserve evidence boundaries

The PR #54 receiving design posts accepted quantities into the existing inventory-movement ledger and updates PO receipt state. The supplier-invoice design records immutable three-way-match results and creates pending AP and inventory-valuation proposals. It explicitly does not post journals or move money; preserve that boundary.

**Required resolution:** require an explicit receipt-post permission and atomic inventory movement/idempotency controls; require explicit invoice submission and matching permissions; preserve immutable match runs and exceptions; do not turn AP or freight proposals into ledger entries or payments without separate Finance commands and approvals.

## Canonical permission catalogue prepared

The Core catalogue and proposal seed now define these future procurement capabilities, all with `catalog_only_no_role_grants` status:

- `procurement.purchase_order.approve`
- `procurement.goods_receipt.create` and `procurement.goods_receipt.post`
- `procurement.supplier.create` and `procurement.supplier.verify`
- `procurement.supplier_invoice.create`, `procurement.supplier_invoice.submit` and `procurement.supplier_invoice.match`
- `procurement.purchase_authority.manage`
- `procurement.commitment_group.manage`

These identifiers are catalogue definitions only. No role grants are created, no command is wired to them yet, and no feature is activated by this change. Each permission must be implemented through a database-authoritative command and invariant tests before use.

## Target command sequence

1. **Request:** draft with governed scope and estimate; add request lines before submission if line-level traceability is required.
2. **Submit:** original requester submits; no purchase commitment is created.
3. **Approve/reject request:** independent Founder A with explicit grant.
4. **Create PO draft:** active verified supplier, approved request, company-scoped PO lines, quote/evidence references, authority envelope and related-commitment group; totals recomputed server-side.
5. **Approve PO:** independent authorized approver; explicit permission, maker/checker, Founder B delegated limits and monthly/group aggregate locks all enforced atomically.
6. **Receive goods:** warehouse actor creates receipt draft with accepted/rejected quantities and reasons.
7. **Post receipt:** authorized actor posts accepted stock exactly once to the inventory-movement ledger; receipt evidence and PO received state update atomically.
8. **Record supplier invoice:** invoice and lines captured as supplier-side records, not confused with the existing customer invoice table.
9. **Three-way match:** compare supplier, PO line, accepted receipt quantity, unit price and invoice evidence; mismatches produce immutable exceptions.
10. **Finance proposal:** clean match creates pending AP/freight valuation proposals only. Separate Finance authorization later handles journals and payments.

## Release and ownership boundary

- PR #54 remains open and is not merged by this review.
- Its migrations are not production-applied.
- PR #65's Core permission registry and procurement request commands are proposal-only.
- Do not activate the PR #54 UI until the matching schema and Core wrappers exist in the same release.
- Keep Cloud L and other external businesses separate from PALMA legal-entity records, supplier/customer data and permission scope.
- Complete a faithful disposable PostgreSQL replay and Supabase compatibility review before any controlled production migration.
