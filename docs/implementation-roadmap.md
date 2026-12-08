# Palma ERP — Implementation Roadmap

## Phase 0 — control foundation (partially implemented)
- [x] Proposed company workspace and pre-operational status
- [x] Company-scoped RLS on initial business tables
- [x] Least-privilege public table grants and default privileges for PostgreSQL-owned public objects
- [x] Founder A-only approval decision guards for approval requests and purchase requests
- [x] ETB chart of accounts and balanced, immutable journal foundation
- [ ] Reconstruct and commit the pre-existing 18-table schema baseline

## Phase 1 — identity and governance
- [ ] Founder A and Founder B Auth onboarding using their real email addresses
- [ ] Verified membership bootstrap with Founder A / Founder B roles
- [ ] Role-based application navigation and access tests
- [x] Enforce Founder B's ETB 2,000 transaction and ETB 10,000 monthly purchase authority in database triggers (with a conservative supplier-month anti-splitting proxy)
- [ ] Audit trail for every approval, order state change, stock adjustment and journal posting

## Phase 2 — trading operations
- [x] Retailer research capture with anonymous IDs and structured evidence grades A/B/C
- [ ] Full retailer CRM with controlled contact data and follow-up history
- [x] Supplier and product master capture plus comparable quote capture
- [ ] Supplier licence, TIN and product-compliance verification workflow
- [x] Purchase request submission
- [ ] Founder A approval UI → itemised purchase order → goods receipt
- [ ] Purchase-order line items and partial deliveries
- [ ] Stock ledger by SKU, location, batch and movement type
- [ ] Weighted-average cost and stock valuation
- [ ] Sales order → fulfilment → invoice → receipt
- [ ] Payment allocations and bank/cash/mobile-money reconciliation

## Phase 3 — finance and management
- [ ] Accounts receivable and payable ageing
- [ ] Automated journals from approved business events
- [ ] Trial balance, P&L, balance sheet and cash-flow reports
- [ ] Tax configuration after current-law and registration review
- [ ] Monthly close and locked accounting periods
- [ ] Unit economics, stock ageing, cash conversion and working-capital dashboard

## Phase 4 — group capabilities
- [ ] Multi-entity consolidation with strict subsidiary boundaries
- [ ] Intercompany transactions and eliminations
- [ ] Contract and document expiry management
- [ ] Risk, compliance and board/shareholder reporting
- [ ] Integrations only where there is a demonstrated business need

## Release rule
A module is not production-ready merely because tables exist. It must have role-specific UI, RLS tests, business-rule tests, audit evidence, backup/recovery checks and a verified live workflow. No real inventory purchase is authorised by the existence of the ERP.
