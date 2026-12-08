# Procurement persistence and delegated-authority implementation design

**Status:** design proposal; not applied to any database.  
**Target:** the existing authenticated Palma ERP and current production schema.  
**Currency:** ETB for the initial operating company; retain currency columns for future expansion, but do not silently convert foreign-currency amounts.

## 1. Existing production facts verified read-only

The current production database contains:

- `purchase_requests`: request header, estimate, status, requester and approval fields.
- `purchase_orders`: order header with supplier, request, totals and approval identity.
- `counterparties`, `products`, `inventory_movements`, `invoices`, `accounting_periods`, `journal_entries` and `journal_lines`.
- A unique partial index permits at most one purchase order per non-null request.
- The current purchase-order authority trigger checks the ETB 2,000 per-order limit and ETB 10,000 monthly Founder B cap, but its older supplier-month proxy is not a valid substitute for related-transaction grouping.
- The production inventory does not yet include durable PO lines, goods receipts, supplier-invoice line matching or an immutable purchasing authority envelope.

This document does not assert that any proposed table exists.

## 2. Required transaction model

The workflow must distinguish a *business need* from its documents. A single procurement event may have multiple requisitions, purchase orders, deliveries and invoices, but it remains one related transaction for authority purposes.

### 2.1 Founder A-issued purchasing authority envelope

Introduce `purchase_authority_envelopes` as the durable approval record. A Founder A-authorised envelope contains:

- Company, unique reference, business purpose and scope.
- Requesting division/cost centre and optional project or production order.
- Supplier/category restrictions where applicable.
- ETB ceiling, effective dates and expiry.
- Issuer identity, approval timestamp and supporting written approval reference.
- Status: draft, active, exhausted, expired, revoked.
- Immutable audit history; revocation prevents new commitments but does not erase prior commitments.

Founder B must not be able to create or enlarge an envelope. Founder B's independent purchasing authority is exercised only by drawing against an active envelope with a ceiling no greater than ETB 2,000 for one related transaction. Founder A may separately approve a higher ceiling or out-of-scope transaction before commitment.

This is a stronger control than attempting to infer relatedness from supplier-month totals. It also prevents splitting a single envelope into multiple purchase requests or orders from increasing the available authority.

### 2.2 Link every document to the same event

Add a required `authority_envelope_id` to Founder B purchase requests and purchase orders. Multiple requests and multiple orders may reference the same envelope. The database must aggregate the full committed amount across all linked purchase orders, including cancelled orders, so cancellation cannot restore authority.

Do not rely on supplier, month, request ID, free-text purpose or a browser-generated group ID as the authority boundary.

The existing one-PO-per-request unique index can remain. Multiple requests may draw against one envelope, and each request may still produce at most one PO. A future partial-order workflow may relax this index only with a reviewed migration.

### 2.3 Monthly cap

For Founder B, aggregate all purchase commitments approved by that user in the relevant company and calendar month in the company's configured timezone. Enforce ETB 10,000 cumulatively, independent of supplier and envelope. Use a transaction-scoped advisory lock or a locked company/user/month authority counter so concurrent approvals cannot both pass against stale totals.

The monthly aggregate must include cancelled commitments and must never be reduced by deleting or editing historical records. A reversal or cancellation is a separate event, not erasure.

### 2.4 Founder A override

Any related transaction above ETB 2,000, any envelope exceeding that ceiling, or any purchase outside its approved scope requires Founder A's prior written approval. Record the approver, timestamp, exact approved amount, scope, rationale and durable evidence reference. Founder B cannot self-approve, edit the approval identity, or post-date approval.

A Founder A override does not bypass the monthly Founder B cap unless the company policy is explicitly amended by a separately authorised governance decision. Until then, the ETB 10,000 monthly cap remains a hard limit.

## 3. Procurement records to add

### Purchase order lines
`purchase_order_lines`: company, PO, line number, product/service, description, ordered quantity, unit, unit price, discount, tax amount, line total, requested delivery date. Snapshot commercial terms at approval. Prevent edits to approved lines except through a controlled amendment process.

### Goods receipt
`goods_receipts` and `goods_receipt_lines`: PO reference, warehouse/location, received date, receiver, delivery note reference, accepted/rejected/short/damaged quantities, batch/expiry where applicable, inspection status and evidence attachments. A receipt is append-only after posting; corrections use a reversal/adjustment record.

### Supplier invoices
Use a dedicated `supplier_invoices` header and `supplier_invoice_lines`; do not overload the existing customer-facing `invoices` table. Store supplier invoice number, dates, currency, totals, source document hash/reference, duplicate-detection key, status and reviewer. A supplier invoice must be linked to the supplier and company and may reference one or more POs/receipts through an explicit allocation table.

### Three-way matching
`supplier_invoice_match_lines` links invoice lines to PO lines and goods-receipt lines. Match quantity, unit price, discounts, taxes and tolerances independently. Exceptions require a reason and authorised resolution. A match result is not a payment instruction.

### Inventory and AP events
A fully matched and authorised receipt/invoice creates a proposed inventory/AP event and proposed journal. Inventory movements must reference the receipt and source line. AP recognition must be idempotent against the supplier invoice. Payment execution remains a separate, separately authorised integration.

## 4. State transitions

- Request: draft → submitted → approved/rejected/withdrawn.
- Purchase order: draft → pending approval → approved → sent → partially received → received; cancellation is a separately audited terminal event.
- Goods receipt: draft → inspected → posted; posted receipts are immutable.
- Supplier invoice: draft → submitted → matched / exception → approved for posting → posted.
- Match: unmatched → matched / exception → resolved by authorised reviewer.

No UI-only transition is authoritative. Database functions/triggers enforce role, tenant, transition and amount rules.

## 5. Security and segregation of duties

- Enable RLS on every new table and scope every policy to active company membership.
- Enforce role permissions in database functions, not only React controls.
- Requester cannot approve own request where policy requires independent review.
- Founder B cannot issue or amend authority envelopes.
- Founder B cannot approve their own over-limit exception.
- PO approval, goods receipt confirmation, invoice approval and journal posting must have separate permission checks.
- Use composite company foreign keys to prevent cross-tenant references.
- Use immutable audit events for approvals, amendments, receipts, invoice matching and reversals.
- No service-role key in browser code.
- Never expose payment execution through an AI agent.

## 6. Required database test matrix before production migration

1. Founder B envelope ceiling ETB 2,000.00 succeeds.
2. ETB 2,000.01 fails without Founder A prior approval.
3. Two separate requests and POs linked to one envelope aggregate together.
4. Splitting one business need across several requests does not reset the envelope ceiling.
5. Two different suppliers do not reset the envelope ceiling.
6. Cancelled PO commitment remains in the authority history and cannot restore the cap.
7. Founder B monthly cumulative ETB 10,000.00 succeeds.
8. ETB 10,000.01 monthly aggregate fails.
9. Concurrent approvals cannot exceed either ceiling.
10. Founder A override records prior approval and exact scope; Founder B cannot fabricate it.
11. Out-of-scope spend fails even when amount is below ETB 2,000.
12. Inactive member and wrong-tenant references fail.
13. Requester/approver segregation is enforced.
14. Approved PO lines and posted receipts/invoices cannot be silently edited or deleted.
15. Duplicate supplier invoice number/document hash is flagged within the supplier/company boundary.
16. Partial receipts and partial invoices match only the corresponding quantities and values.
17. Mismatch tolerance requires an authorised exception resolution.
18. Journal is only proposed after successful match and approval; posting requires an independent authorised actor and open accounting period.

## 7. Migration and release gates

1. Reconstruct and validate the existing production baseline in a disposable Supabase project.
2. Implement schema and constraints in a new migration; run SQL lint/static checks and disposable-database tests.
3. Review the migration and RLS policy matrix.
4. Verify backup and restore before production change.
5. Obtain explicit production migration approval.
6. Apply once, verify catalog/schema and RLS with separate Founder A/Founder B/unauthorised test identities.
7. Only then expose PO line, receipt, invoice and match write workflows in the application.
8. Keep payment execution and automatic journal posting disabled until separately approved.

## 8. Known limitation

A database cannot infer human intent perfectly from arbitrary free text. The control therefore relies on a Founder A-issued, purpose-bound envelope for Founder B authority. If a genuine new business need is unrelated, it needs its own documented scope. Creating multiple envelopes to disguise one related need is a governance violation; exception review and audit evidence remain necessary. The application should surface potentially overlapping active envelopes for human review, but must not pretend a similarity heuristic proves fraud or relatedness.

## 9. Explicit non-actions

This design has not changed production schema, production records, approval limits, purchase orders, accounting entries, payments or legal settings. It is an implementation specification awaiting engineering, database tests and explicit production authorisation.
