# Addis Ababa Commercial Geography & Distribution Decision System

## Objective

Convert verified retailer demand, supplier evidence, route quotations and infrastructure observations into defensible distribution-zone decisions. A map is a discovery and coordination interface; it is not the decision model.

**Current baseline:** no retailer coordinates, supplier/wholesale coordinates, route quotations or zone-level commercial economics have been verified in this module. No zone is currently approved and no inventory purchase is authorised by this document.

## Operating sequence

1. **Demand capture:** interview retailers using anonymous codes. Record product/SKU, observed or stated monthly quantity, buying frequency, current purchase price, current supplier type, evidence source, date and follow-up status. Separate actual purchases from stated interest.
2. **Supplier verification:** record trading identity checks, physical location, product/SKU, stock evidence, quote validity, MOQ, payment terms, lead time, tax and delivery terms. Obtain comparable written quotations.
3. **Geospatial context:** capture approximate coordinates and OSM/other map references. Preserve source timestamp and tags. OSM-only observations remain Grade C until field-verified.
4. **Transport validation:** obtain actual carrier/supplier delivery quotes for defined origin-destination pairs. Record vehicle type, load capacity, route, round-trip cost, tolls/handling, delivery time, quote validity and evidence.
5. **Zone economics:** calculate demand-weighted volume, net selling price, landed unit cost, contribution after distribution, working-capital requirement and sensitivity to fuel/transport/price changes.
6. **Decision:** compare zones using the same observation window and SKU basket. Founder A approves any purchase or commercial commitment under the existing authority policy.

## Data integrity and evidence grades

Use the established Palma grades consistently:

- **A — Verified:** physical field verification or current authoritative document; retain evidence reference and verifier.
- **B — Attributable:** specific, attributable recent statement or supplier/retailer confirmation; provisional pending corroboration.
- **C — Discovery:** OSM/OpenInfraMap, online directory, unverified map pin or general interest.
- **D — Assumption:** inferred coordinate, route estimate, untested price or unverified forecast.

A and B evidence can inform provisional commercial analysis; only A evidence should be treated as verified fact for critical supplier/site/access claims. C and D are not proof of demand or capacity.

Never convert a retailer's stated interest into recurring demand. Record observed transactions separately from statements. Deduplicate related outlets/owners where known without collecting unnecessary personal data.

## Core calculations

Use consistent units and the same period for every zone.

- **Demand-weighted monthly units** = sum of retailer monthly units, weighted by evidence confidence only when the weighting rule is documented. Always show raw A/B/C/D totals separately.
- **Supplier landed unit cost** = supplier net unit price + inbound freight allocation + handling + non-recoverable duties/taxes + insurance + other directly attributable costs. Do not include recoverable input VAT as cost; confirm tax treatment with the accountant.
- **Distribution cost per unit** = route and delivery cost allocated to the actual saleable units delivered, not theoretical vehicle capacity.
- **Contribution per unit** = net realised selling price − landed unit cost − variable outbound distribution cost − other variable selling costs.
- **Zone contribution** = sum of contribution per SKU × realistic saleable units, less zone-specific fixed operating costs.
- **Working-capital requirement** = inventory cash tied up + receivables + operating cash buffer − supplier credit − customer deposits, using actual terms.
- **Break-even units** = zone fixed costs ÷ weighted average contribution per unit, only where contribution is positive and the denominator is valid.

State the accounting basis and tax assumptions. Never mix VAT-inclusive and VAT-exclusive prices.

## Distribution-zone comparison

Create operational zones from actual retailer clusters and feasible delivery routes, not arbitrary administrative boundaries alone. Each zone must have:
- defined polygon or explicit list of retailer codes;
- observation window and sample size;
- verified demand by SKU and evidence grade;
- supplier options and quote validity;
- actual delivery quotations and route evidence;
- infrastructure constraints and verification status;
- delivered contribution and working-capital estimate;
- risks, missing evidence and accountable owner.

Score dimensions from 0–5 only when evidence supports the score. Proposed comparison weights (management can change before fieldwork, but must freeze them for a comparison cycle):

| Dimension | Weight | What is scored |
|---|---:|---|
| Verified repeat demand | 30% | Evidence of actual recurring purchases and realistic volume |
| Delivered contribution | 30% | Contribution after inbound and outbound logistics |
| Supplier resilience | 15% | Comparable alternatives, availability, lead time and terms |
| Transport/access reliability | 15% | Field-verified access and quoted service reliability |
| Working-capital exposure | 10% | Cash conversion, inventory days, credit and downside exposure |

Weighted score = sum(score × weight) / 5, expressed on a 0–100 scale. **Do not calculate or publish a zone score if a critical dimension has no evidence.** Show INSUFFICIENT EVIDENCE rather than substituting zero or inventing a score.

## Hard decision gates (override any score)

A zone cannot be recommended for a purchase if any of these apply:
- retailer demand is only general interest or unverified online data;
- no current, comparable supplier quote exists for the proposed SKU;
- delivered contribution is negative or not calculable;
- delivery access/cost is assumed rather than quoted or field-verified;
- licensing, tax, product compliance or cash funding is unresolved;
- stock, supplier identity or quote validity cannot be corroborated;
- working-capital requirement exceeds available approved funds;
- Founder A has not approved the purchase under Palma's existing delegation controls.

A high weighted score never overrides a failed hard gate.

## Privacy and publication

Use anonymous retailer/supplier codes and approximate coordinates in shared analysis. Keep names, phone numbers, exact sensitive site details, bank information and original commercial documents in a restricted company system. Do not publish customer-level routes or movement histories. Retain source references and access controls.

## Fieldwork sequence for Addis

1. Select a manageable pilot product hypothesis from the existing retailer interview and supplier RFQ work.
2. Record actual retailers interviewed; do not fabricate sample coverage.
3. Geocode only locations where collection is authorised; store approximate coordinates in portfolio reports.
4. Verify candidate wholesalers/suppliers and request comparable quotes.
5. Obtain delivery quotations for actual origin-destination pairs and realistic load sizes.
6. Build zone comparisons only after the same SKU, observation period and cost basis are available.
7. Present the evidence pack and unresolved risks to Founder A. No automatic purchase or supplier commitment is made by the system.

## Files

- ../templates/retailer-demand-observations.csv
- ../templates/supplier-location-register.csv
- ../templates/delivery-quote-register.csv
- ../templates/distribution-zone-scorecard.csv
- ../templates/commercial-decision-log.csv
- geospatial-intelligence.md

## Public-source candidate market nodes (discovery only)

These are fieldwork starting points, not verified Palma suppliers, customer accounts or demand clusters. Verify current market activity, product sections, operating arrangements and exact locations before recording Grade A/B evidence.

| Candidate node | Initial role to investigate | Qualification |
|---|---|---|
| Merkato / Addis Ketema | Broad wholesale and retail trade; product-specific trading sections | District-scale market, not a single supplier pin; identify the relevant tera and SKU category |
| Ehil/Yehil Berenda / Mesalemiya | Grain and cereal wholesale | Relevant only if the selected product hypothesis includes grains/cereals |
| Lafto Vegetable & Fruit Market Centre / Haile Garment | Fresh produce wholesale and redistribution | Relevant only for produce; verify current vendors, availability, seasonal supply and delivery terms |
| Shola Market / Megenagna | General neighborhood retail and market trade | Candidate retail observation area; actual shop-level demand must be sampled |
| Piassa / Arada | Historic central commercial area; potential fruit/retail trade observations | Historical references do not prove current wholesale concentration |

Public discovery references (accessed 8 Dec 2026):
- USDA FAS, Ethiopia Exporter Guide 2026: https://apps.fas.usda.gov/newgainapi/api/Report/DownloadReportByFileName?fileName=Exporter+Guide+Annual_Addis+Ababa_Ethiopia_ET2026-0006.pdf
- Ruit, Addis Ababa produce market overview: https://ruit.et/freshproduce/addis-ababa-produce-markets
- Addis Chamber, value-chain studies: https://addischamber.com/wp-content/uploads/2024/01/Value-Chain-Studies-on-Selected-Agricultural-High-Value-Products.pdf
- UN-Habitat, State of Addis Ababa: https://unhabitat.org/sites/default/files/2022/06/state_of_addis_ababa-compressed.pdf

These sources identify candidate nodes and market structure; they do not replace retailer interviews, supplier identity checks, current quotations or route validation. Do not use published market descriptions as evidence of a specific vendor's stock, price, credit terms or willingness to supply Palma.
