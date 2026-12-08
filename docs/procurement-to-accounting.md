# Palma procurement-to-accounting workflow

**Status:** Deterministic domain layer and synthetic acceptance tests. Not connected to live Supabase writes; not a production posting workflow.

## Workflow and controls

1. **Purchase order:** only an approved ETB purchase order may be received.
2. **Goods received note:** accepted and rejected quantities are distinct. Cumulative receipt cannot exceed ordered quantity. Only accepted stock is valued.
3. **Supplier invoice:** retain supplier, invoice number, PO reference, line quantities/prices, subtotal, tax, freight and gross. Original invoice remains evidence; OCR is draft extraction only.
4. **Three-way match:** compare PO, accepted GRN and supplier invoice at line level. Supplier mismatch, excess billed quantity, price variance beyond explicit tolerance and arithmetic mismatch become exceptions. Clean match remains pending human approval.
5. **Inventory valuation:** accepted quantities at PO unit cost; inbound freight allocated by accepted line value using largest-remainder distribution. Allocations sum exactly to freight in integer santim. This is a proposed policy requiring accountant approval.
6. **Accounts payable:** outstanding = invoice gross less approved credit notes and posted payments. Draft credits and unposted payments do not reduce liability.
7. **Proposed journal:** generated only after clean match, valuation and explicit approved tax treatment. Recoverable tax is separated only when approved. Nonrecoverable tax currently blocks journal proposal until a separate approved valuation includes it; the engine will not silently capitalize it.
8. **Authorized posting:** preparer, approver and poster must be distinct; approval must be approved; accounting period must be open. Current code returns authorization readiness only. A transactional, server-side posting function remains required.

## Arithmetic

- ETB only in this initial workflow.
- Money is integer santim (100 santim = ETB 1).
- Quantity is integer milli-units (1,000 = one unit).
- No floating-point monetary arithmetic.
- No tax rates embedded; tax treatment requires evidence and approved effective-dated configuration.
- A calculated proposal never marks stock received, invoice paid, match approved or journal posted.

## Persistence and release work still required

Reuse existing company, counterparties, products, purchase_orders, inventory_movements, invoices, approval_requests, audit_events, accounting_periods, chart_of_accounts, journal_entries and journal_lines as the base. Existing schema lacks sufficient line-level PO/GRN/AP provenance. A reviewed migration is needed for PO lines, GRNs and GRN lines, supplier invoice lines, match records, supplier payments/credit notes, valuation snapshots and journal source idempotency. Enforce company-scoped foreign keys, RLS, supplier invoice uniqueness and immutable source references.

Do not apply schema changes to Palma-ERP-Production from this PR. The live project currently has empty procurement, inventory, invoice and journal registers. This is code-only pending migration, RLS, role model, transactional posting function and restore/rollback review.

## Synthetic tests

The procurement test suite covers PO approval, over-receipt, product identity, three-way matching, price tolerance, freight allocation, AP arithmetic, journal proposal and independent posting authorization.
