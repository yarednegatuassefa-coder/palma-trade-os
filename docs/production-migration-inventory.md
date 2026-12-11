# Production migration inventory

This inventory records migration files already applied to the Palma-ERP-Production Supabase project. It is a source-control reconciliation record, not permission to reapply migrations.

| Version | Migration |
|---|---|
| 20261208125612 | palma_finance_core_v1 |
| 20261208125704 | palma_access_approval_hardening_v1 |
| 20261208125732 | palma_approval_policy_performance_v1 |
| 20261208125911 | palma_purchase_authority_controls_v1 |
| 20261208130539 | palma_retailer_evidence_integrity_v1 |
| 20261208130824 | palma_purchase_authority_addis_month_v1 |
| 20261208140928 | palma_commercial_control_tower_shared_evidence_v1 |
| 20261208141213 | palma_zone_score_hard_gate_withholding_v1 |
| 20261208172857 | palma_fieldwork_import_idempotency_v1 |

## Important limitations

- The first six migration files were historically stored under `database/migrations/`; they are being reconciled into `supabase/migrations/`.
- The two commercial evidence migrations and the finance/access-control migrations have already been applied to production. Do not run them again against production.
- The fieldwork idempotency migration is also already recorded in production.
- The original pre-migration schema baseline (the pre-existing tables, policies, functions and triggers) is not yet reconstructed as a reproducible baseline. This inventory is therefore not a complete fresh-project bootstrap.
- Before using a fresh Supabase project, reconstruct and validate that baseline in a disposable environment. Do not infer that an empty database can be provisioned by applying only these nine migrations.


## New procurement and warehouse migrations — pending controlled release

The following files were added after the last recorded production migration. They are covered by disposable PostgreSQL integration tests in CI, but are **not recorded as applied to production**:

| Version | Migration | Purpose |
|---|---|---|
| 20261211105000 | palma_supplier_master_v1 | Company-scoped operational supplier master |
| 20261211110000 | palma_purchase_initiative_authority_v1 | Initiative budgets and delegated purchasing enforcement |
| 20261211115000 | palma_related_transaction_groups_v1 | Founder A-controlled related-transaction grouping for ETB 2,000 / ETB 10,000 delegated limits |
| 20261211120000 | palma_purchase_order_receiving_v1 | PO lines, goods receipts, over-receipt protection and accepted-stock ledger posting |
| 20261211130000 | palma_supplier_invoice_three_way_match_v1 | Supplier bills, immutable match evidence and AP/landed-cost proposals |
| 20261211135000 | palma_procurement_tenant_rls_v1 | Tenant-scoped procurement header access |
| 20261211140000 | palma_atomic_purchase_order_creation_v1 | Atomic, server-authorised PO header and line creation |
| 20261211145000 | palma_atomic_goods_receipt_creation_v1 | Atomic, server-authorised goods receipt draft creation |
| 20261211150000 | palma_atomic_supplier_invoice_creation_v1 | Atomic multi-line supplier invoice intake |
| 20261211160000 | palma_journal_maker_checker_v1 | Non-overlapping periods, atomic manual journals and independent approval/posting controls |

Before release, compare every migration against the actual production schema and `supabase_migrations.schema_migrations` history. Validate in a staging project created from a reconstructed baseline, review policies/functions/triggers, take a verified backup, and prepare rollback/recovery steps. Do not blindly apply these files to production or to a database whose migration history is unknown.

| 20261211180000 | palma_ap_proposal_maker_checker_v1 | Independent approval/rejection evidence for matched AP proposals; no journal posting or payment execution |
| 20261211190000 | palma_agent_governance_v1 | Company-scoped agent registry, service-role telemetry ingestion, append-only events and evidence-backed behavioural drift alerts |
