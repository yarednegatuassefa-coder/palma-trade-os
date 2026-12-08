# Palma Finance Control Model

## Scope and status
The first finance module is an ETB-only double-entry ledger foundation for the proposed Ethiopian domestic trading business. It is a technical control model, not a tax opinion or a statutory accounting policy. No opening balances, share-capital receipts, sales, purchases, VAT rates or tax liabilities have been fabricated.

## Chart of accounts
The database contains a starter 24-account chart for:
- Cash and bank
- Trade receivables
- Inventory and supplier advances
- Recoverable input tax (subject to invoice and legal verification)
- Trade payables
- Output tax and withholding tax payable (subject to current-law verification)
- Share capital and retained earnings
- Trading revenue, returns, cost of sales and inbound freight
- Delivery, premises, utilities, communications, bank charges, administration, inventory losses and income tax expense

The chart is configurable by Founder A / Finance. Account codes are unique per company. Tax accounts are placeholders; no rate or tax treatment is assumed.

## Posting rules
1. Entries are created as drafts.
2. A posting date must fall inside an open accounting period.
3. A posted entry must have at least two lines.
4. Total debit must equal total credit exactly.
5. Each line must contain either a positive debit or a positive credit, never both.
6. A journal line must use an account belonging to the same company.
7. Posted entries and their lines are immutable. Corrections require a separately documented reversing entry.
8. Closed periods cannot be reopened through the application.
9. Only Founder A or a Finance-role member may manage periods, accounts and journals.

## Operational accounting principles
- Capital is equity, not revenue. Record it only after evidence of payment/receipt and legal/accounting confirmation.
- Founder advances/loans must be recorded separately from share capital.
- VAT collected is a liability, not revenue. Recoverable input VAT is recognised only where legally eligible and supported.
- Do not hard-code tax rates. Current Ethiopian tax law and Palma's registration status must be checked before activation.
- Inventory cost must include eligible landed costs and exclude recoverable taxes where applicable. The initial costing policy proposed for approval is weighted-average cost; it is not yet activated.
- No tax invoice, VAT collection, trading or import activity before required registration, licence and product permits are confirmed.

## Monthly close checklist
- Reconcile bank statements, cash and mobile-money settlements.
- Match sales, invoices, receipts and outstanding receivables.
- Match supplier invoices, purchase orders, goods received and payments.
- Reconcile inventory movement and physical counts.
- Reconcile tax control accounts to source documents and filings.
- Review expenses, founder transactions, advances and loans.
- Review draft journals and post only after supporting evidence.
- Produce trial balance, income statement, balance sheet and cash-flow report.
- Review gross margin, contribution, stock ageing, cash conversion and tax deadlines.
- Lock the accounting period after review and retain a signed close pack.

## Important exclusions
This first finance module does not yet implement invoice-line automation, payment allocation, inventory costing automation, tax returns, bank-feed integration, payroll, statutory financial statements or purchase-order line items and goods-receipt automation. Purchase-order authority limits are implemented in a separate database migration. These are separate implementation gates.
