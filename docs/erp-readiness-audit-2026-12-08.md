# Palma ERP Readiness Audit — 8 December 2026

## Connected environment
- Supabase project: `Palma-ERP-Production`
- Project ref: `qodqyexodksalsvfcxey`
- Region: `eu-central-1` (Frankfurt)
- Database: PostgreSQL 17
- Status at audit: `ACTIVE_HEALTHY`

## Existing operational schema
The initial database already contained 18 public tables: companies, company memberships, counterparties, products, locations, supplier quotes, retailer interviews, research signals, purchase requests, purchase orders, sales orders, invoices, cash transactions, expenses, inventory movements, documents, approval requests and audit events.

All 18 tables had RLS enabled. The original schema had no recorded migration history, no Auth users and no company memberships. It contained one proposed Palma company record, marked `pre_operational`, and no operational transactions.

## Work applied
Six migrations are now recorded:
1. `palma_finance_core_v1` — accounting periods, chart of accounts, journal entries and journal lines; immutable balanced posting controls; 24 starter chart accounts.
2. `palma_access_approval_hardening_v1` — least-privilege client grants and database guards that prevent requesters from self-approving.
3. `palma_approval_policy_performance_v1` — consolidated RLS update policies and indexes for finance foreign keys.
4. `palma_purchase_authority_controls_v1` — enforces authenticated purchase-order workflow, approved request linkage, Founder B transaction/monthly caps and immutable approved commercial terms.
5. `palma_retailer_evidence_integrity_v1` — adds structured A/B/C evidence grade, document-review and follow-up fields, plus unique anonymous retailer codes.
6. `palma_purchase_authority_addis_month_v1` — aligns Founder B's monthly cap calculations to the Africa/Addis_Ababa calendar and indexes the authority checks.

## Verification
- 24 chart-of-account rows seeded for the proposed Palma company.
- No accounting periods, journals or journal lines seeded.
- No Auth users or company memberships exist yet.
- Anonymous role has no table grants in the public schema.
- Authenticated role has no TRUNCATE table privilege.
- All 22 public business tables have RLS enabled after the finance migrations.
- Supabase security check returned no findings. Performance review reports only unused-index information expected in an empty pre-operational database.

## Production blockers
1. The initial 18-table schema predates migration tracking. Its full baseline must be reconstructed and committed before claiming reproducible environment creation.
2. No Founder A or Founder B Auth accounts exist. Do not create accounts using guessed email addresses. Bootstrap the first membership only after the actual Auth user IDs are known.
3. Purchase-order limits are now enforced in a database trigger: Founder B is capped at ETB 2,000 per order and ETB 10,000 monthly; a conservative ETB 2,000 per-supplier/month anti-splitting ceiling applies until line-item data can distinguish related product purchases. Founder A approval is required above these limits.
4. No goods-receipt line items, sales-order line items, payment allocations, or automated inventory valuation exist yet.
5. No application UI or production Vercel project is connected to this repository.
6. Tax configuration, fiscal year, opening balances and legal entity details require verified source documents and professional review.

## Data integrity
This environment is pre-operational. No retailer, supplier, employee, bank, shareholder payment, purchase or sales records were invented or inserted. The chart of accounts is configuration, not evidence of transactions.
