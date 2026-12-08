# Palma Financial Control Architecture

**Status:** Engineering foundation and design contract. Not an accounting-policy approval, tax opinion, or production-release declaration.

## Governing rule

AI may extract, classify, propose and explain. Deterministic, tested domain code calculates amounts and enforces accounting invariants. An authorized human approves consequential postings, payments, adjustments and commitments.

The general ledger is the financial authority. AI output is never itself a source document, bank confirmation, supplier invoice, tax determination or posted accounting entry.

## Current verified foundation

The connected `Palma-ERP-Production` Supabase project is active in `eu-central-1` (Frankfurt). The inspected database currently has 25 public tables, including:

- company and role membership;
- counterparties, products, locations and supplier quotations;
- purchase requests and purchase orders;
- inventory movements, sales orders, invoices, cash transactions and expenses;
- approval requests and audit events;
- accounting periods, chart of accounts, journal entries and journal lines;
- commercial evidence and distribution-zone reviews.

The database has eight recorded migrations. The 24-account chart of accounts is populated. The inspected operational registers (journals, journal lines, purchase orders, inventory movements, invoices, cash transactions, expenses, accounting periods, approvals and audit events) were empty at inspection time. Two product records, five commercial zones and one company record existed. Do not infer those product records represent actual stock or sales.

The connected Palma web repository currently contains a client-side Control Tower MVP that stores fieldwork data in browser local storage and supports JSON/CSV export. It is not yet a multi-user accounting application and is not connected to the Supabase finance tables.

## Financial sub-ledgers

### 1. Source documents and evidence

Every financial event must reference a source record where applicable: supplier invoice, purchase order, goods-received note, sales invoice, receipt, bank statement line, payment-provider settlement, tax document or approved adjustment.

Store document metadata, source hash, upload actor/time, counterparty, issue date, currency, gross/net/tax amounts and verification state. Keep original files in restricted storage. Do not treat OCR or an AI-extracted field as verified until a reviewer checks it against the source.

Required evidence states: `captured`, `extracted_unreviewed`, `reviewed`, `matched`, `approved`, `rejected`, `superseded`. Missing evidence remains missing; it is never interpreted as zero, paid, tax-exempt or approved.

### 2. Accounts payable and supplier credit

Build supplier bills and credit notes as distinct records, linked to suppliers, purchase orders and goods receipts. Capture invoice date, due date, payment terms, credit limit (if contractually documented), currency, net, tax, gross, amount paid, outstanding balance and dispute status.

Credit exposure is calculated from posted, unpaid liabilities and approved credit terms. Aging buckets are deterministic. AI may summarize supplier terms and flag anomalies, but cannot invent credit terms or authorize credit purchases.

### 3. Procurement and goods receipt

A purchase order must have itemized lines, quantity, unit, price, currency, tax treatment, delivery charges and approval evidence. A goods-received note records actual received, rejected and damaged quantities, batch/expiry where applicable, unit cost and source documents.

Three-way matching compares purchase order, goods receipt and supplier bill. Quantity/price/tax variances become exceptions; they are not silently overwritten or posted.

### 4. Inventory valuation

Use moving weighted-average cost as the initial proposed costing method, subject to accountant approval and applicable accounting policy. Record immutable quantity movements and cost layers/valuation snapshots. Inbound freight and directly attributable costs must be allocated by an explicit, versioned allocation method. Recoverable VAT is not inventory cost; non-recoverable taxes/duties may be included when supported by the approved accounting treatment.

Never allow negative inventory or silently backdate a receipt to repair a discrepancy. Returns, damage, write-offs, stock counts and valuation corrections require source evidence and authorized adjustment workflows.

### 5. General ledger

Journal entries are generated from validated source events using versioned posting rules. Every journal must:

- balance exactly in integer santim;
- use active accounts from the approved chart;
- fall within an open accounting period;
- include source module/reference and idempotency key;
- retain the calculation/posting-rule version;
- be immutable after posting, with corrections made by linked reversals/adjustments;
- record preparer, approver, poster and timestamps separately.

Draft calculation is not posting. Posting is a separately authorized transition enforced server-side and in the database. The current journal foundation needs end-to-end tests for balanced posting, period locks, duplicate source events, reversal and role authorization before production use.

### 6. Tax configuration

Do not hardcode a presumed Ethiopian VAT, withholding, excise, turnover or income-tax rate into application logic. Maintain versioned tax rules with jurisdiction, tax type, taxable base, rate, effective dates, exemptions, recoverability, rounding method, authority/source reference, reviewer and approval status.

The tax engine applies only an approved rule effective on the transaction date. Unsupported or ambiguous treatment blocks automated posting and routes to a qualified accountant. Tax configuration must be checked against current Ethiopian legislation, Ministry of Revenues guidance and Palma's actual registration/obligations before activation.

### 7. Cash, bank and payment reconciliation

Import bank statements and payment-provider settlement reports using supported file formats first; direct bank APIs are optional, not assumed. Preserve original rows, source account, statement period, import hash, currency, value date, reference and amount.

Matching logic may propose candidates based on exact amount, currency, reference and date tolerance. It must not mark a transaction reconciled solely because an AI says it matches. Human confirmation or a separately approved deterministic policy must record the match, variance, evidence and reviewer.

Reconciliation must detect duplicate imports, missing transactions, fees, reversals, partial settlements, timing differences and unmatched deposits/withdrawals. Bank statement evidence is distinct from internal cashbook entries and payment-provider webhooks.

## AI boundary

Permitted:
- extract draft fields from supplier invoices and receipts;
- classify expenses against the approved chart as a suggestion;
- summarize supplier payment terms with source citations;
- explain why a bank match was suggested;
- identify unusual amounts, duplicate invoices and missing documents;
- draft month-end exception summaries and cash-flow scenarios.

Prohibited:
- invent or alter source evidence;
- calculate authoritative totals, tax, inventory cost or ledger balances in free-form model output;
- create or post journal entries without deterministic validation and authorization;
- approve payments, credit, refunds, write-offs or accounting adjustments;
- convert a low-confidence match into a reconciled status;
- use an AI answer as tax/legal advice or an authoritative record.

## Approval and segregation of duties

Enforce the existing founder authority policy server-side, not in the UI alone. Founder B's independent routine purchasing authority is capped at ETB 2,000 per transaction and ETB 10,000 cumulatively per month; related transactions are aggregated and cannot be split to evade limits. Exceeding either limit or acting outside approved budget/scope requires Founder A's prior written approval.

For financial operations, separate:
- preparer / data-entry user;
- reviewer / source-document verifier;
- approver / delegated authority;
- poster / authorized ledger operator;
- reconciler / bank statement reviewer.

Where the company has insufficient staff for full segregation, require compensating Founder A review and immutable audit evidence. No one should approve their own consequential transaction.

## Deterministic calculation contract

`src/lib/finance/ledger.mjs` contains initial pure functions for:
- balanced journal validation;
- moving weighted-average cost using integer santim and milli-unit quantities;
- effective-dated tax calculation requiring explicit approved configuration;
- supplier payable aging;
- bank-statement reconciliation candidate generation.

These functions do not connect to the database, create records, post journals or approve/reconcile transactions. The tax function deliberately embeds no Ethiopian rate.

## Release sequence

1. **Foundation:** unit tests for deterministic calculations; verify integer arithmetic, rounding, date boundaries and invalid inputs.
2. **Schema design:** itemized PO/GRN, supplier bills/credit notes, inventory valuation, tax configuration, bank statement imports and reconciliation records. Map to current tables before adding new ones.
3. **Database invariants:** balanced posting, idempotency, immutable posted journals, period close, approval authorization, tenant/company isolation and audit events.
4. **Source-document workflow:** restricted storage, upload, extraction draft, human verification and source hashes.
5. **Sub-ledgers:** procurement/AP/GRN and inventory costing; then sales/AR and cash allocation.
6. **Reconciliation:** bank/payment imports, candidate matching, exceptions and human confirmation.
7. **Reports:** trial balance, general ledger, P&L, balance sheet, cash flow, inventory valuation, AP aging and tax reports with drill-through to evidence.
8. **Pilot:** synthetic fixtures first, then explicitly authorized real records in a controlled environment after owner/accountant sign-off.

## Current limitations and non-claims

- No Ethiopian tax rates or filing rules are activated by this code.
- No live bank, payment-provider or government tax connector is connected.
- No supplier bills, goods-received notes, weighted-average inventory valuation, automated posting, bank reconciliation or financial statements have been deployed by this change.
- No production database schema was modified.
- The app's local-storage Control Tower is not an accounting ledger.
- No real financial records were created or imported.

## Acceptance tests before production

- journal lines balance exactly; malformed/zero-sided/dual-sided entries reject;
- duplicate source events cannot create duplicate postings;
- closed periods reject posting;
- posted journals cannot be edited or deleted; reversal is linked and balanced;
- tax rules require approval, authority reference and effective-date match;
- PO/GRN/bill mismatch produces an exception, not silent posting;
- weighted-average cost reconciles opening value + receipt value to closing value;
- negative stock and unsupported backdating are blocked;
- supplier aging reconciles to AP control account;
- bank import is idempotent and statement totals reconcile;
- candidate matching never marks a line reconciled without required confirmation;
- Founder B authority caps and monthly aggregation are enforced server-side;
- RLS, role authorization, audit trails and backup/restore are tested with separate founder accounts.
