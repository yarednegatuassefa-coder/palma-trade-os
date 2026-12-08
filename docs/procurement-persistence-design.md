# Procurement persistence and posting design

**Status:** Design based on a read-only inspection of Palma-ERP-Production on 2026-12-08. This document does not apply schema changes or authorize live financial posting.

## Verified current database

The production Supabase project is active and has 25 public tables and eight recorded migrations. The relevant existing tables are:

- `companies`, `company_memberships`, `counterparties`, `products`, `locations`
- `purchase_requests`, `purchase_orders`, `supplier_quotes`
- `inventory_movements`
- `invoices`, `sales_orders`, `cash_transactions`, `expenses`, `documents`
- `approval_requests`, `audit_events`
- `accounting_periods`, `chart_of_accounts`, `journal_entries`, `journal_lines`

There are currently no dedicated purchase-order line, goods-received note, supplier-bill, supplier-bill-line, three-way-match, supplier-payment-allocation or inventory-valuation-snapshot tables. The existing `invoices` table is sales-oriented: it has a `sales_order_id` and statuses such as `issued`, `part_paid`, `paid`, and `overdue`. It should not be overloaded to represent supplier AP bills.

The inspected operational registers for purchase orders, inventory movements, invoices, cash transactions, expenses, approvals, audit events, journal entries and journal lines were empty at inspection time. This is a snapshot, not a guarantee about later data.

## Critical posting-control gap

The current journal trigger enforces:
- draft-first journal creation;
- at least two journal lines;
- exact debit/credit equality and positive total;
- an open accounting period;
- immutability after a journal is posted.

However, the inspected `guard_journal_entry()` trigger does not require a linked approved authorization record or enforce separate preparer, approver and poster identities before changing a draft to `posted`. The existing journal-entry UPDATE RLS policy includes `founder_a` and `finance` members. Therefore, the trigger and RLS together do not yet prove that every posting received independent approval.

**Required control:** direct status transition to `posted` must be rejected unless a company-scoped approval request for that exact journal is approved, the approver differs from the preparer, and the authenticated poster differs from both. Posting must happen through one database transaction that validates the period, source event, accounts, lines and approval before changing status. No SECURITY DEFINER shortcut should be introduced merely to bypass RLS.

The existing journal-line trigger already locks the parent row and rejects changes unless the parent is a draft. Posted entries are already guarded against mutation. Preserve those protections.

## Procurement persistence model

Add separate, company-scoped records rather than putting arrays or unvalidated JSON blobs on the existing PO header.

### 1. Purchase order lines

`purchase_order_lines`
- company_id, purchase_order_id, line_number
- product_id, description_snapshot, unit
- ordered_quantity_milli, unit_price_etb
- tax_treatment_reference, line_subtotal_etb
- unique (company_id, purchase_order_id, line_number)
- composite foreign keys that prevent cross-company product/PO references

The current `purchase_orders` header retains approval, supplier, currency and commercial totals. The line total must reconcile to the header subtotal using deterministic decimal arithmetic.

### 2. Goods receipts

`goods_receipts`
- company_id, purchase_order_id, receipt_number, received_at
- status: draft, submitted, accepted, partially_rejected, void
- source_document_id, recorded_by, reviewed_by, reviewed_at

`goods_receipt_lines`
- company_id, goods_receipt_id, purchase_order_line_id, product_id
- received_quantity_milli, accepted_quantity_milli, rejected_quantity_milli
- rejection_reason, batch/expiry where applicable, location_id

Enforce accepted + rejected = received and cumulative accepted + rejected quantities not greater than the approved PO line quantity. Receipt records must not be editable after acceptance; corrections use a linked reversal or adjustment.

### 3. Supplier bills and AP

Use `supplier_bills` and `supplier_bill_lines`, not the sales `invoices` table.

Header fields:
- company_id, supplier_id, supplier_invoice_number, purchase_order_id
- invoice_date, due_date, currency, subtotal_etb, tax_etb, freight_etb, gross_etb
- evidence_document_id, evidence_hash, status, reviewed_by, reviewed_at
- unique supplier invoice identity within a company, with a reviewed duplicate policy

Line fields:
- company_id, supplier_bill_id, purchase_order_line_id, product_id
- billed_quantity_milli, unit_price_etb, line_subtotal_etb
- tax-treatment reference and source line evidence

Supplier credit notes and supplier payments must be distinct source records. Use allocation tables to link payments/credits to bills; do not infer that a cash transaction is an AP settlement without an explicit allocation and verified bank/payment evidence.

### 4. Three-way matching

Persist a match header and line-level results:
- company_id, purchase_order_id, goods_receipt_id(s), supplier_bill_id
- algorithm_version, price_tolerance_etb, status, exception_codes
- proposed_by, reviewed_by, reviewed_at, approved_by, approved_at
- per-line ordered, accepted, billed quantities; PO price, invoice price; arithmetic deltas

A clean match remains pending human approval. Variances become durable exceptions. Never overwrite the source PO, GRN or bill to make a match pass.

### 5. Inventory valuation

Continue to use `inventory_movements` as the quantity movement register, but add explicit source links to accepted GRN lines and immutable valuation snapshots. Do not treat a quantity movement as proof of the related supplier invoice or payment.

The first costing policy may be moving weighted average, subject to accountant approval. Record:
- opening quantity and carrying value;
- accepted receipt quantity and exact extended receipt value;
- directly attributable freight allocation method and result;
- closing quantity and carrying value;
- calculation version, source references and actor.

Use integer milli-units and ETB santim in application calculations. Existing database money columns use `numeric(...,2)`; convert at the boundary and reject amounts with more than two decimal places. Do not use floating point for authoritative amounts.

### 6. Journal provenance and idempotency

Extend journal provenance with:
- a unique company-scoped `source_event_key` for exactly-once posting;
- explicit source entity type and source UUID;
- calculation and posting-rule version;
- approved request reference;
- optional `reversal_of_entry_id` and reversal reason.

A unique key must prevent a retry or duplicate webhook from posting the same supplier bill twice. Corrections to posted entries use a new, linked reversing or adjusting entry; never edit a posted entry.

## Authorization and RLS

Every new table must have RLS enabled before it is exposed through the Data API. Policies must scope every operation through an active `company_memberships` row for `(select auth.uid())`, with role restrictions appropriate to the operation.

- Operations/procurement roles may prepare PO/GRN records within delegated scope.
- Founder A controls approvals outside Founder B's delegated purchasing authority.
- Finance may review source records and prepare journals but must not self-approve or bypass the posting function.
- Only an independently authorized poster may execute the posting transaction.
- Audit events are append-only for application users; normal users must not update or delete audit history.
- No `anon` access to procurement, supplier, accounting or evidence records.
- Do not authorize from user-editable JWT `user_metadata`.
- Avoid SECURITY DEFINER functions. If a narrowly scoped definer function is ever unavoidable, place it outside exposed schemas, pin its search_path, check auth.uid() in the body, restrict EXECUTE and run Supabase security advisors.

The current database's existing company-membership RLS pattern should be reused and tested against two separate company users and an unaffiliated user. A role check without company ownership is insufficient.

## Founder B purchasing authority review

The live purchase-order guard enforces ETB 2,000 per transaction and ETB 10,000 per month, but also imposes a supplier-month aggregate ceiling of ETB 2,000 as a conservative anti-splitting control. That extra supplier cap is stricter than the documented internal policy. The intended policy is ETB 2,000 per transaction and ETB 10,000 cumulatively per month, with related transactions aggregated and no splitting.

Before changing this trigger, define a stable related-transaction grouping key (purchase request / budget commitment / commercial purpose) and test concurrent approvals under transaction-level locking. Do not simply remove the supplier aggregation guard without replacing it with a reliable anti-splitting control. These limits are internal company controls, not statutory thresholds.

## Migration and release sequence

1. Build and review the schema in a disposable development database; do not run DDL against production during design.
2. Generate the migration with the Supabase CLI in the repository's linked local project, using `supabase migration new <descriptive-name>`; do not hand-invent a migration timestamp.
3. Add constraints, company-scoped composite foreign keys, indexes, RLS policies, grants and append-only protections in the migration.
4. Implement a transactional posting function with approval identity checks, period locking, exact balance validation, active account checks, source idempotency and audit insertion.
5. Add database tests for cross-company isolation, duplicate posting, concurrency, closed periods, unauthorized roles, self-approval, direct status updates and immutable posted entries.
6. Run Supabase security and performance advisors; inspect every finding.
7. Test rollback/restore and migration replay on the disposable database.
8. Only then request explicit approval for production migration. Do not seed real supplier, invoice, bank or tax data until the migration and authorization model are accepted.

## Release boundary

PR #9 and PR #10 add deterministic domain logic and synthetic tests only. They do not add this schema, RLS, database posting transaction, connected UI, real financial records or production deployment. The Vercel project is currently blocked by its daily deployment quota; GitHub merge status does not mean the live site has changed.
