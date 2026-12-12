# PALMA production schema snapshot

Captured from the live PALMA production database using read-only catalog queries on 2026-12-12. These files contain schema metadata only; no business rows, credentials, auth records or live sequence values are included.

This is an evidence snapshot, not a migration or fresh-project bootstrap. Review definitions, grants, Supabase-managed dependencies and role assumptions before using it to reconstruct a disposable PostgreSQL 17 environment.

Files are grouped by catalog concern: tables/columns, constraints, indexes, RLS policies, routines/triggers, types/extensions, object ownership/ACLs, default privileges, and environment dependencies. `environment-dependencies.json` records selected Supabase role attributes and managed-schema dependencies; it is not a platform bootstrap.
