# Supplier invoice, three-way match and proposal boundary

## Workflow

1. A staff member creates a supplier invoice draft linked to one company-scoped supplier and purchase order.
2. Invoice lines use the company product catalogue and integer milli-quantities / ETB minor-unit prices.
3. Submission freezes invoice identity and requires line subtotal to equal the header subtotal.
4. Finance or Founder A runs an idempotent three-way match.
5. The match compares supplier identity, PO state, product identity, accepted goods-receipt quantity and PO unit price.
6. Any mismatch creates an immutable exception run. No AP or inventory valuation proposal is created.
7. A clean match creates:
   - an immutable **accounts-payable proposal** for the invoice gross amount and due date;
   - an immutable **inventory valuation proposal** allocating invoice freight across matched invoice lines by base value, using a deterministic largest-remainder allocation.

## Matching rules

- Currency is ETB; amounts are integer santim.
- Quantities are integer milli-units.
- Invoice quantity may not exceed posted accepted quantity. Rejected units are not billable.
- Invoice unit price must exactly match the approved PO line price in this first release; no tolerance or variance approval is implied.
- Each invoice product must map to exactly one PO line. Missing or ambiguous products are exceptions.
- The PO must be part-received or received.
- Supplier invoice numbers are unique per supplier and company.
- Matching uses a company-scoped idempotency key and serializes concurrent attempts for the invoice.
- Match runs and line results are immutable.

## What this does not do

- It does not create an actual posted AP liability or supplier payment.
- It does not approve the payable or inventory valuation.
- It does not post a journal or mutate inventory movement history.
- It does not upload or store invoice files; the source reference and optional SHA-256 are provenance metadata only.
- It does not calculate VAT compliance, withholding, foreign exchange or tax recoverability.
- It does not support one invoice spanning multiple POs, credit notes, partial invoice allocations across multiple PO lines, or price tolerance workflows.

## Next required stage

Create an auditable AP subledger and payment-evidence workflow; create proposed inventory valuation adjustments; then add maker-checker journal approval, authorised posting, reversals and subledger-to-GL reconciliation. No production posting or payment is enabled.


## Accounts-payable decision control

- A matched AP proposal remains pending until a different Founder A or Finance member approves or rejects it.
- The proposal preparer cannot decide their own proposal.
- The decision requires a reason and is recorded once in an immutable, company-scoped decision table.
- Client-side direct inserts, updates and deletes are not granted; a database function verifies the authenticated member, role, proposal state and successful match before recording a decision.
- Approval is not a posted AP liability, journal entry or supplier payment. Those remain separate controlled workflows.
