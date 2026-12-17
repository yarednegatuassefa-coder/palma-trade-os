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

## Advanced procurement migrations — pending controlled release

The following migrations are in source control and exercised only against disposable PostgreSQL in CI. They are **not recorded as applied to production**:

| Version | Migration |
|---|---|
| 20261211105000 | palma_supplier_master_v1 |
| 20261211110000 | palma_purchase_initiative_authority_v1 |
| 20261211115000 | palma_related_transaction_groups_v1 |
| 20261211120000 | palma_purchase_order_receiving_v1 |
| 20261211130000 | palma_supplier_invoice_three_way_match_v1 |
| 20261211135000 | palma_procurement_tenant_rls_v1 |
| 20261211140000 | palma_atomic_purchase_order_creation_v1 |
| 20261211145000 | palma_atomic_goods_receipt_creation_v1 |
| 20261211150000 | palma_atomic_supplier_invoice_creation_v1 |
| 20261211170000 | palma_configurable_purchase_authority_v1 |
| 20261211180000 | palma_ap_proposal_maker_checker_v1 | Independent approval/rejection evidence for matched AP proposals; no journal posting or payment execution |

Before production application, compare these migrations against the live schema and `supabase_migrations.schema_migrations`, validate the complete chronological sequence on a staging project reconstructed from the actual production baseline, inspect RLS and privileged functions, take and verify a backup, and approve a recovery plan. The feature flag must remain off until the migration release is complete.
