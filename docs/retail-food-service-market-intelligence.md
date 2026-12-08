# Retail & Food-Service Market Intelligence

**Programme owner:** Palma Tech Solutions, Trading & Ventures P.L.C.  
**Workstream:** [Issue #36 — Retail & Food-Service Market Intelligence](https://github.com/yarednegatuassefa-coder/palma-trade-os/issues/36)  
**Parent programme:** [Issue #35 — Palma Group Operating System](https://github.com/yarednegatuassefa-coder/palma-trade-os/issues/35)  
**Initial market signal:** Carrefour–MIDROC/Queens Supermarket rollout in Ethiopia  
**Status:** Operating framework; not evidence that the research cadence, integrations or business pilots are already running.

## 1. Mandate

Build a repeatable, evidence-led view of Ethiopia's organised retail, independent grocery, wholesale/distribution and food-service markets. Convert verified market changes into separate, testable implications for:

- **Melat Supermarket:** independent retail performance and customer retention.
- **Palma PLC:** supplier/distributor enablement, procurement infrastructure and possible asset-light services.
- **Cloud L Restaurant:** restaurant unit economics, ingredient procurement and payment reconciliation.

The workstream is owned by Palma as a strategy/research activity. It does not establish a parent-subsidiary relationship, agency, partnership, customer relationship or shared ownership among the three businesses.

## 2. Decision principles

1. Separate observed facts, company announcements, media reports, estimates, analysis and unverified leads.
2. Record the event date separately from the publication and observation dates.
3. Verify store openings and supplier access; an announced target is not an operating location or contract.
4. Prefer primary sources; corroborate material claims with independent reporting.
5. Quantify economics before recommending a price response, distribution service or pilot.
6. Protect working capital. Sales volume without collection discipline and positive contribution is not success.
7. No automatic pooling of business data. Each data owner must authorise purpose, fields, users, retention and sharing.
8. No capex, inventory commitment, borrowing, exclusivity, retailer approach or paid service commitment is authorised by this document.
9. No AI or automation may approve purchases, change authority, execute payments or post accounting journals.
10. Preserve the legal and accounting separation of each entity unless formal ownership and agreements establish otherwise.

## 3. Market-signal register

Create one record per signal with these fields:

| Field | Required content |
|---|---|
| Signal ID | Stable identifier |
| Topic | Retail rollout, supplier terms, pricing, logistics, regulation, demand, etc. |
| Event date | When the event actually occurred or is expected to occur |
| Publication date | Date the source published the claim |
| Observed date | Date Palma recorded/checked it |
| Geography | City, region or national |
| Entity | Company, regulator, supplier or market participant |
| Claim | Concise factual statement |
| Classification | Verified fact / company announcement / media report / estimate / analysis / unverified lead |
| Source | Exact URL, publisher and source type |
| Corroboration | Independent supporting or conflicting sources |
| Confidence | High / medium / low, with reason |
| Open questions | What is not yet established |
| Melat implication | Separate impact assessment |
| Palma implication | Separate impact assessment |
| Cloud L implication | Separate impact assessment |
| Decision / owner | Specific next action and responsible person |
| Status | Monitor / verify / analyse / decision required / closed |
| Next review | Date for rechecking |

### Source hierarchy

1. Official company releases, regulator notices, legislation and direct documents from counterparties.
2. Reputable Ethiopian business and financial reporting.
3. Industry reports and development-agency publications, with their definitions and date limits recorded.
4. Interviews and supplier/customer observations, with consent and attribution rules.
5. Social posts, rumours and informal leads — discovery only, never treated as verified facts without corroboration.

## 4. Initial Carrefour–MIDROC case file

As at 8 December 2026, the source set available to this programme contains:

- Carrefour's 5 January 2026 announcement of a franchise and supply partnership with Queens Supermarket PLC, a MIDROC subsidiary.
- Ethiopian media reporting on 8 December 2026 that the first three Addis Ababa stores were scheduled to open on 9 December, with additional openings planned.
- Publicly reported ambitions for a network of up to 30 stores and regional expansion.

**Classification:** partnership = company-announced fact; opening schedule and expansion targets = reported plans until independently checked against actual operating stores.

**Do not infer:** that Carrefour owns Queens outright; that a particular local producer is approved; that Palma, Melat or Cloud L has a supplier/customer relationship; or that planned regional locations are already trading.

### Verification checklist

- [ ] Confirm each named store is open to customers; record address and verification date.
- [ ] Distinguish open, fit-out/construction, announced/planned and unverified locations.
- [ ] Record the source for each store-status claim.
- [ ] Check actual assortment and local/imported mix only from direct observation or reliable evidence.
- [ ] Obtain supplier requirements only from an official supplier channel or authorised counterparty.
- [ ] Record payment terms, deductions, rebates, listing charges and return rules only when evidenced.
- [ ] Revisit regional rollout claims on a scheduled basis.

Initial sources:
- [Carrefour official announcement](https://www.carrefour.com/en/news/2026/carrefour-enters-ethiopia)
- [Ethiopian Business Review — MIDROC Carrefour rollout](https://ethiopianbusinessreview.net/midroc-opens-first-carrefour-stores-in-addis-ababa-targets-30-outlets/)
- [Capital — reported Addis Ababa openings](https://capitalethiopia.com/2026/12/08/carrefour-to-open-six-stores-in-addis-ababa-offering-over-12000-products/)
- [USDA Ethiopia Exporter Guide 2026](https://www.fas.usda.gov/data/ethiopia-exporter-guide-annual) — use only after checking the current report, definitions and publication date.

## 5. Melat Supermarket scorecard

Use Melat-authorised POS, stock, purchasing and finance data. Do not assume Palma has access.

| KPI | Definition / calculation | Review |
|---|---|---|
| Net sales | Gross sales less discounts, returns and tax treatment as defined by accounting policy | Weekly |
| Gross margin % | (Net sales − cost of goods sold) / net sales | Weekly |
| Contribution by category | Net sales less product cost and directly attributable variable costs | Monthly |
| Average basket | Net sales / completed transactions | Weekly |
| Stock-out rate | SKU-location observations unavailable / total SKU-location observations sampled | Weekly |
| Inventory turns | Cost of goods sold / average inventory at cost for the period | Monthly |
| Days on hand | Average inventory at cost / period COGS × days in period | Monthly |
| Shrinkage % | Unexplained inventory loss at cost / relevant inventory or sales base, explicitly defined | Monthly |
| Expiry/write-off % | Expired or written-off inventory cost / inventory purchased or COGS, explicitly defined | Monthly |
| Supplier fill rate | Quantity received / quantity ordered, with substitutions separately recorded | Per delivery / monthly |
| Price index | Melat price / competitor basket price × 100, matched by SKU, pack size and date | Weekly/fortnightly |
| Cash reconciliation exceptions | Unresolved POS-to-cash/bank differences by value and age | Daily |

### Melat operating controls

- Define a stable 30–50 item competitor basket. Match brand, pack size, unit and tax basis; do not compare unlike products.
- Segment SKUs using ABC value and XYZ demand variability; review classifications periodically.
- Set reorder points from observed demand during lead time plus an approved safety stock.
- Track stock by location, batch and expiry where relevant.
- Score suppliers on price, quality, fill rate, lead time, claims resolution and payment terms.
- Do not match every competitor discount. Model contribution after discount and supplier support first.
- Review category profitability before expanding assortment or store footprint.

## 6. Palma supplier/distributor readiness scorecard

This scorecard defines capability requirements, not current implemented functionality.

| Capability | Minimum evidence / control |
|---|---|
| Supplier identity | Legal name, registration/tax evidence as applicable, verified contacts and due diligence status |
| Product identity | SKU, description, brand, GTIN/barcode where assigned, pack image/specification |
| Unit integrity | Base UOM, purchase UOM, selling UOM and tested conversion factors |
| Packaging | Units per case, case dimensions/weight where operationally required |
| Quality | Specifications, certificates, inspection records and expiry/renewal dates |
| Traceability | Batch/lot, manufacture/expiry dates and recall linkage where applicable |
| Commercial terms | Approved price list, currency, taxes, discounts, rebates, payment and delivery terms |
| Procurement | Approved requisition/PO, budget and delegated authority evidence |
| Receiving | Quantity/quality inspection, discrepancy and proof-of-delivery records |
| Matching | PO ↔ goods receipt ↔ supplier invoice; controlled exceptions |
| Inventory costing | Landed cost allocation and documented valuation method |
| Payables | Due dates, credit notes, deductions and ageing |
| Fulfilment | Delivery appointment, fill rate, OTIF and proof of delivery |
| Returns/claims | Reason codes, evidence, authorisation, credit note and disposition |
| Audit | Immutable event history, maker-checker and evidence retention |

### Palma commercial hypotheses to test

- Supplier-readiness assessment and product-data preparation for Ethiopian producers.
- Lightweight inventory/procurement/accounting services for independent distributors.
- Retailer-specific order and fulfilment workflows where a real counterparty requests them.
- Asset-light coordination of third-party logistics only when service levels, insurance, liability and economics are documented.

Do not build a named Carrefour integration or imply approved supplier status without a real counterparty, permission and technical specification.

## 7. Cloud L restaurant scorecard

Use Cloud L-authorised order, recipe, purchasing, inventory and payment-provider data. Do not assume Palma or Melat can access it.

| KPI | Definition / calculation | Review |
|---|---|---|
| Theoretical food cost | Recipe ingredient quantities × current approved ingredient costs for items sold | Weekly |
| Actual food cost | Opening inventory + purchases − closing inventory, adjusted for defined transfers/returns | Weekly |
| Food-cost variance | Actual food cost − theoretical food cost | Weekly |
| Food-cost % | Food cost / net food sales, using consistent tax and discount treatment | Weekly |
| Menu contribution | Net item revenue − ingredient cost − directly attributable variable costs | Monthly |
| Waste % | Recorded waste cost / relevant food purchases or food cost, explicitly defined | Weekly |
| Stock variance | Counted quantity/value − expected quantity/value | Weekly |
| Supplier price variance | Current unit price compared with prior approved comparable unit price | Per purchase / monthly |
| Order accuracy | Correct orders / completed orders sampled or measured | Weekly |
| Cancellation/refund rate | Cancelled/refunded orders / accepted orders, with reasons | Weekly |
| Settlement variance | Expected net settlement − actual settlement received | Per settlement |
| Settlement ageing | Unresolved expected settlement by age and payment provider | Daily |

### Cloud L operating controls

- Standardise recipe/BOM quantities and units before calculating theoretical food cost.
- Record substitutions, complimentary items, waste, staff meals and voids consistently.
- Reconcile order value, discounts, refunds, payment fees, settlement and bank receipt.
- Monitor ingredient price volatility and identify qualified alternative suppliers.
- Evaluate B2B food-service procurement only after the restaurant's own controls and unit economics are reliable.

## 8. Cross-case learning without data pooling

Monthly analysis may compare anonymised market-level patterns only when the relevant data owner has authorised the use. Examples:

- Common supplier price movements.
- Ingredient/product availability and lead-time changes.
- Delivery reliability and packaging/quality problems.
- Pack-size mismatches and traceability requirements.
- Potential supplier or procurement opportunities.

A consolidated procurement proposal must first document legal counterparties, purchase volumes, ownership of stock, pricing, tax treatment, credit exposure, authority approvals, allocation rules, returns and exit arrangements. No joint purchasing is implied by this framework.

## 9. Monthly market-intelligence report template

**Reporting period:**  
**Prepared on:**  
**Prepared by:**  

### Executive changes
- What changed this month?
- Which claims were newly verified?
- Which prior assumptions were invalidated?
- What requires a decision?

### Market developments
| Signal | Classification | Evidence/confidence | Commercial implication | Next verification |
|---|---|---|---|---|

### Melat — separate scorecard
- Sales/margin:
- Price basket:
- Stock availability/turns:
- Shrinkage/expiry:
- Supplier performance:
- Risks and proposed actions:

### Palma — separate opportunity register
- Supplier/distributor requirements:
- ERP capability: implemented / partial / planned / blocked:
- Potential service opportunity:
- Unit-economics assumptions:
- Working-capital and counterparty risks:

### Cloud L — separate scorecard
- Food cost and contribution:
- Waste and stock variance:
- Supplier price movements:
- Order/payment/settlement:
- Risks and proposed actions:

### Decisions
| Decision requested | Evidence | Cost/exposure | Downside | Approver | Deadline |
|---|---|---|---|---|---|

### Unresolved questions and next-month verification plan

## 10. Commercial decision memo template

**Proposal:**  
**Entity making the proposal:**  
**Counterparty and legal relationship:**  
**Problem evidenced:**  
**Proposed service/product:**  
**Customer evidence and source quality:**  
**Volume assumptions:**  
**Revenue and gross contribution:**  
**Working-capital requirement and cash-conversion cycle:**  
**Capex/opex and any recurring commitments:**  
**Payment terms, credit and bad-debt exposure:**  
**Tax, licensing, product-quality and regulatory dependencies:**  
**Operational owner and service levels:**  
**Data-sharing permissions and security controls:**  
**Downside/base/upside sensitivity:**  
**Exit conditions and loss limits:**  
**Required approvals:**  
**Decision:** approve further diligence / reject / defer / approve pilot under separately documented limits.

A market signal alone is not sufficient evidence to approve a pilot.

## 11. 90-day execution gates

### Days 1–30 — baseline and verification
- Establish and maintain the source-backed signal register.
- Verify the actual status of reported Carrefour/Queens openings after the announced dates.
- Obtain authorised Melat and Cloud L data or explicitly record that access is not available.
- Produce separate KPI baselines where data is supplied.
- Map Palma supplier-readiness requirements against current code and database evidence; distinguish implemented, partial, planned and blocked.

### Days 31–60 — controls and specifications
- Produce Melat supplier, stock and price-monitoring proposals.
- Produce Cloud L food-cost, waste and settlement-control proposals.
- Specify Palma supplier-readiness workflow and prioritised ERP gaps.
- Prepare supplier onboarding and product-data templates.

### Days 61–90 — commercial validation
- Identify a small evidence-backed sample of producers/distributors for desk research or voluntary interviews.
- Model asset-light supplier-services/distribution economics with explicit assumptions and sensitivity analysis.
- Submit a decision memo for any candidate pilot.
- Do not launch a pilot, incur capex or make external commitments without separate approval.

## 12. Reporting cadence

- **Weekly:** material market signals, with source and confidence.
- **Monthly:** separate Melat, Palma and Cloud L scorecards plus a Palma opportunity register.
- **Quarterly:** strategy review, decisions, risks, invalidated assumptions and next-quarter priorities.

This is an operating framework and reporting specification. Completion of this document does not mean the data feeds, scorecards, ERP workflows, business relationships or commercial pilots have been implemented.
