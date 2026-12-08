# Palma Trade OS

Evidence-led operating system for Palma Tech Solutions, Trading & Ventures PLC (proposed; not yet represented as incorporated).

## Current operating scope
- Initial activity under evaluation: domestic trading and distribution in Addis Ababa.
- Capital discipline: no speculative inventory purchase. Demand, supplier economics, working-capital exposure and legal/licensing readiness must be documented first.
- Founder governance: preserve the approved 75% / 25% ownership and delegated purchasing limits in separate corporate governance records. This repository does not override the Memorandum of Association or signed resolutions.

## Evidence workflow
1. Define a narrow product/category hypothesis.
2. Interview retailers using anonymous retailer IDs; capture observed buying frequency, volume, current sourcing, stockouts, price and payment terms.
3. Obtain comparable written supplier quotations for the same product specification and delivery basis.
4. Calculate fully loaded unit economics and cash conversion.
5. Verify licences, tax treatment, supplier documentation and product-specific permits.
6. Present a documented go / revise / stop decision to the founders.
7. Only after approval, issue a purchase order within the approved budget and authority limits.

## Evidence integrity
- A target is not a completed interview.
- An informal price mention is not a supplier quotation.
- A quote is not an order or a guaranteed price.
- Interest is not a purchase commitment.
- Do not store retailer personal contacts, supplier bank details, national IDs, or confidential documents in this repository. Keep those in an access-controlled company workspace.
- Report anonymous IDs and aggregate evidence only to the portfolio dashboard.
- Never split related purchases to bypass approval thresholds.

## Initial fieldwork target
- Retailer interviews target: 20.
- Current completed interviews: Not measured.
- Verified recurring-demand retailers: Not measured.
- Comparable supplier quotations: Not measured.
- Inventory purchase authorization: No.

## Decision rule
No inventory purchase until retailer evidence, comparable supplier quotations, fully loaded contribution, cash requirement, tax/licensing checks and founder approval are all documented. A positive gross margin alone is insufficient.

## Repository map
- `docs/retailer-interview-guide.md`
- `docs/supplier-quotation-request.md`
- `docs/inventory-purchase-gate.md`
- `templates/retailer-evidence-register.csv`
- `templates/supplier-quote-comparison.csv`
- `templates/fieldwork-daily-log.csv`


## ERP foundation
- Finance control model: `docs/finance-control-model.md`
- ERP readiness audit: `docs/erp-readiness-audit-2026-12-08.md`
- Implementation roadmap: `docs/implementation-roadmap.md`
- Applied database migration scripts: `database/migrations/`


## Palma ERP application
The repository now contains a private Next.js 16 application using Supabase Auth SSR and the existing Palma-ERP-Production database.

- App setup: `docs/app-setup.md`
- Finance controls: `docs/finance-control-model.md`
- Live readiness audit: `docs/erp-readiness-audit-2026-12-08.md`
- Roadmap: `docs/implementation-roadmap.md`

The first UI modules cover overview, anonymous retailer interviews, suppliers/products/quotes, purchase requests, inventory movement visibility, sales/cash visibility and the chart of accounts. The app does not create purchase orders, receive stock, issue sales invoices or post journals yet; those workflows remain gated until line-level controls and user access are verified.
