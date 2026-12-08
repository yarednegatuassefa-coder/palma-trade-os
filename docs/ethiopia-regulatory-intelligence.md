# Palma Ethiopia Regulatory Intelligence and Compliance Engine

**Status:** Initial engineering foundation and source inventory. Not a complete legal register, tax opinion, compliance certification, or authorization to calculate or file statutory obligations.

## Objective

Build a versioned, evidence-backed regulatory control plane for Palma's Ethiopian operations. It must identify applicable obligations, preserve the law in force for a transaction or reporting period, explain the source and uncertainty, and route unresolved interpretation to a qualified reviewer.

The system is intended to support Palma's future trading, import/export, technology, hospitality, logistics, agribusiness, consultancy and investment activities. A broad corporate purpose does not itself authorize regulated activities; each activity must pass a licensing and permit applicability check.

## Non-negotiable controls

1. No hardcoded tax rates, thresholds, deadlines, exemptions or penalties.
2. No operational use of a rule unless its source, effective period, jurisdiction, applicability and interpretation have been reviewed and approved.
3. Keep the original instrument, Gazette issue, amendment chain, source URL, retrieval date and cryptographic hash.
4. Distinguish publication date, commencement/effective date, transition period and repeal date.
5. Preserve historical versions. Never rewrite a past rule to match today's law.
6. A missing or ambiguous rule produces a blocked/needs-review result, never a zero liability or assumed exemption.
7. AI can discover, extract, compare and draft change summaries. It cannot approve legal interpretation or activate a rule.
8. All calculations are deterministic, versioned and reproducible from source transaction + rule version + calculation version.
9. Only authorized humans may approve interpretations, statutory filings and payments.
10. Public repository data must contain only public legal sources and synthetic fixtures, never Palma's confidential taxpayer or commercial records.

## Legal source hierarchy

Preferred primary sources:
- Federal Ministry of Justice laws portal: https://justice.gov.et/en/laws/
- Ministry of Justice sector portals, including Taxation & Customs and Business, Trade & Investment.
- Ministry of Revenue domestic law and regulation portal: https://www.mor.gov.et/domestic-law-regulation
- Federal Negarit Gazette, including the exact issue and instrument text.
- Relevant federal and regional/city authorities for delegated matters and local licensing.

Secondary commentary may help discovery but cannot establish an active rule. Where sources conflict, the record remains blocked pending authoritative resolution.

## Initial source inventory (8 instruments)

The machine-readable seed is `data/regulatory/ethiopia-federal-register.json`. All records are deliberately `pending_validation`; none can be used to calculate a tax or declare compliance.

| Instrument | Initial subject coverage | State |
|---|---|---|
| VAT Regulation 570/2025 | VAT administration and registration | Pending validation |
| VAT Amendment Regulation 596/2026 | VAT registration amendments | Pending validation |
| Income Tax Amendment Regulation 597/2026 | Income tax regulation | Pending validation |
| Tax Administration Amendment Proclamation 1434/2026 | Tax procedure and administration | Pending validation |
| Customs Further Amendment Proclamation 1425/2026 | Customs and trade | Pending validation |
| Investment Incentives Regulation 586/2026 | Investment tax/customs incentives | Pending validation |
| Beneficial Ownership Regulation 592/2026 | Corporate disclosure | Pending validation |
| Agribusiness Company Proclamation 1433/2026 | Agribusiness scope and licensing | Pending validation |

This inventory is a starting point, not an exhaustive list. It does not yet cover the complete principal laws, all amendments/directives/circulars, regional laws, municipal requirements, labor, pension, social security, sector permits, or filing calendars.

## Data model required for production

Each instrument record should include:
- stable instrument ID, official title, instrument number/type, issuing authority;
- jurisdiction and territorial scope;
- Gazette number, publication date, commencement date and transitional provisions;
- status (draft, in force, amended, repealed, superseded);
- source URL(s), downloaded original, SHA-256, retrieval timestamp and language;
- amends/amended-by/repeals/repealed-by relationships;
- topics, business activity codes, taxpayer classes and applicability predicates;
- clause-level extracted text with page/article references;
- reviewer, legal/accounting qualification, approval timestamp and review notes.

Each executable rule must additionally include:
- unique rule ID and version;
- source instrument and exact article/sub-article;
- effective-from/effective-to dates;
- jurisdiction, taxpayer class, activity, transaction type and exceptions;
- base, rate/threshold/formula only when verified from authoritative text;
- currency, rounding, aggregation, reporting period and due-date semantics;
- evidence requirements, required approvals and test vectors;
- legal reviewer and accounting reviewer where relevant.

## Engine architecture

- **Ingestion:** fetch official public laws; store immutable source files and hashes.
- **Extraction:** OCR/HTML parsing into draft clauses with page/article anchors.
- **Change detection:** compare new instruments against prior versions; identify affected rule IDs and modules.
- **Applicability:** deterministic predicates using company registration, activity, location, taxpayer class, transaction facts and effective date.
- **Calculation:** pure integer arithmetic; no LLM arithmetic; explicit rule version and testable rounding.
- **Workflow:** draft → source-checked → interpretation-reviewed → approved → active → superseded/repealed.
- **Calendar:** obligation instances generated from approved rules; owner, due date, evidence, filing status and payment reference.
- **Audit:** immutable record of source, reviewer, approvals, calculations, filing receipt and subsequent amendment/reversal.

## Domain coverage backlog

1. Tax: VAT, income tax, withholding, turnover tax, excise, customs duties, stamp duties, tax administration, penalties and filing/payment deadlines.
2. Corporate: PLC governance, commercial registration, beneficial ownership, annual returns, accounting/audit obligations and statutory records.
3. Trade: business licensing, activity codes, import/export registration, customs valuation/classification, permits, standards, consumer protection and competition.
4. Employment: labor contracts, working time, leave, termination, occupational safety, payroll withholding and pension.
5. Sectoral: food/hospitality permits, transport/logistics, agriculture, health/medical and technology/data obligations as applicable.
6. Territorial: federal, Oromia regional, Addis Ababa and other regional/city rules according to actual operating location.
7. Cross-border: foreign exchange, investment, trade agreements, sanctions/export controls and documentation where applicable.

## Rule status semantics

- `unverified`: source or interpretation not established; cannot drive a calculation.
- `pending_validation`: authoritative source located but applicability or interpretation not signed off; blocked.
- `verified`: source, effective period and interpretation reviewed and approved; may be evaluated only within its scope.
- `superseded`: replaced by a later instrument/rule; retained for historical transactions.
- `repealed`: no prospective use after repeal date; retained for historical transactions.

A verified instrument does not mean every clause in it is an approved executable rule. Clause-level review is mandatory.

## Current implementation in this branch

- `src/lib/regulatory/registry.mjs`: evidence validation and effective-date gating primitives.
- `src/lib/regulatory/registry.test.mjs`: tests for reviewer requirements, source requirements, effective dates, pending validation and repealed/superseded states.
- `data/regulatory/ethiopia-federal-register.json`: eight initial public-source records, all blocked pending validation.

The initial engine is deliberately small. It does not calculate tax, generate filings, decide licensing applicability, or connect to government systems.

## Next engineering stages

1. Expand the legal source inventory from federal and regional official portals; capture Gazette originals and amendment relationships.
2. Build clause-level legal-document ingestion and provenance.
3. Create a reviewed obligation/rule schema and approval workflow.
4. Add activity/taxpayer applicability and jurisdiction resolution.
5. Implement tax domains only after each rule has authoritative citations and accountant/legal approval.
6. Add corporate, labor, licensing, customs and sector-specific calendars.
7. Build regression fixtures for historical dates and amendment transitions.
8. Pilot with synthetic transactions; require Ethiopian tax practitioner and corporate counsel sign-off before activating any rule.
9. Only after security, RLS, audit and backup review, consider a production database migration.

## Release gate

No legal rule may be marked active merely because a web page exists or an AI extracted text. Each active rule must have a source artifact, exact provision, commencement/effective period, scope predicate, interpretation approval, independent test cases and a named accountable reviewer.
