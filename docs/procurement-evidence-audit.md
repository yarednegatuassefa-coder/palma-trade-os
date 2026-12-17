# Supplier quotation evidence audit

**Status:** Deterministic, read-only analysis of the quotations currently loaded by the authenticated Procurement workspace. It is not a supplier verification, commercial recommendation or purchase approval.

## What it checks

- Supplier reference exists in the currently loaded company-scoped supplier register.
- Supplier remains in the known `prospect` state.
- Product appears in the currently loaded active product catalogue.
- Quote is marked verified by an authorized human.
- Validity date is present, a real calendar date and not earlier than the Addis Ababa as-of date.
- Source reference is recorded.
- MOQ is a positive numeric quantity.
- Lead time is a positive whole number of days.
- Currency is ETB.
- Quoted unit cost is positive and delivery cost is non-negative.

## Interpretation

- **Blocker:** invalid or expired quote data, unsupported currency, invalid cost, or supplier reference missing from the loaded register. Do not rely on the affected quote for a purchase decision until a human resolves the evidence.
- **Review:** unverified quote, prospect supplier, missing source reference, missing MOQ/lead time/validity, or product absent from the loaded active catalogue. An authorized reviewer must inspect the source.
- **No gaps found:** only means that the audited fields are present and pass these deterministic checks. It does not prove supplier identity, quotation authenticity, price competitiveness, demand, product compliance, tax treatment or purchase suitability.

## Data and authority boundaries

- The function is pure and deterministic. It does not call a model, provider, API or database.
- The UI supplies only the records already loaded through the signed-in Supabase session and existing company RLS.
- The audit does not persist results, alter supplier/quote status, rank suppliers, calculate a landed cost, recommend a purchase, approve a request, create a PO or authorize spending.
- It does not see records excluded by the current UI query. Its scope is the currently loaded quotation list.
- Tests use synthetic fixtures only.

## Verification

Run `npm run test:procurement`, `npm run typecheck`, `npm run lint` and `npm run build`. The full `npm test` suite also includes the procurement audit tests.


## CI evidence
The audit module, UI typecheck, synthetic procurement test suite, lint and production build passed on PR #79 commit \`0b88317fc30a6b61513771686ecdb3cd452c075\`. Disposable PostgreSQL finance integration and production-baseline reconstruction jobs also passed. This verifies code/build contracts only; it does not verify any real supplier, quotation or purchase decision.

## Quoted unit-price dispersion

The Procurement workspace also displays a descriptive ETB unit-price range by product. It uses only the newest current quotation per supplier, where the quote has a valid, non-expired validity date, ETB currency and a positive unit price. It excludes expired, undated, non-ETB and malformed-price records.

- Multiple quotes from one supplier are reduced to that supplier's newest current quote.
- Unverified quotes remain visible but are counted separately; they are not treated as verified evidence.
- A range is shown only when at least two distinct suppliers have eligible current quotes.
- The spread is arithmetic description only. It does not rank suppliers, adjust for differing MOQ, delivery terms, quality, payment terms or tax, recommend a purchase, or authorize spend.
- Results are limited to the quotation rows already loaded by the authenticated company-scoped workspace.

