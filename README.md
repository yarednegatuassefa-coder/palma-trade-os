# Palma Enterprise Operating System

🌐 **Live demo:** //palma-erp.vercel.app

Diversified-company operating platform for **PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.** The current commercial pilot validates an initial Addis Ababa distribution hypothesis; it does not define Palma's full business scope. See [the Palma Group Operating System master scope](docs/palma-group-operating-system-blueprint.md) for the corporate website, shared ERP core, nine business divisions (including manufacturing), digital channels, controls and phased roadmap.

The wider portfolio's industry-specific country benchmarks are defined in the [Portfolio Country Benchmark Policy](docs/portfolio-country-benchmark-policy.md). This policy sets strategic learning references; it does not imply common ownership or create a holding company.

## Initial commercial validation hypothesis

Laundry detergent powder and dishwashing liquid. This is a validation hypothesis, not a purchase approval or a claim of proven demand.

## Current pilot workflow

1. Retailer interviews: observed/evidenced purchases are separated from stated interest.
2. Supplier verification: physical checks, comparable written quotations, MOQ and lead time.
3. Transport quotations: actual origins, destinations, vehicle/load and handling.
4. SKU economics: landed cost and contribution per saleable unit.
5. Distribution-zone review: evidence gaps and Founder A decision.

## Data limitations

- Commercial fieldwork uses the authenticated company database. Legacy browser records remain a local recovery source until explicitly imported. Export/import JSON supports transfer; each register supports CSV export.
- Procurement and accounting workspaces use authenticated tenant-scoped database reads. Sensitive personal, banking or identity data should not be entered into free-text evidence fields.
- No GPS, IoT, carrier API, live shipment status, warehouse sensor or 3D container telemetry is connected.
- Zone diagram is a discovery index, not a surveyed map or verified customer/supplier location.
- Empty registers are intentional. No retailers, suppliers, prices, routes, sales or demand have been fabricated.
- Founder review is recorded manually. No weighted score or purchase approval is automated. Existing delegated purchasing limits remain in force.

## Run

```bash
npm install
npm run dev
```

## Authenticated workspace foundation

The application has a Supabase SSR authentication boundary:
- Email magic-link sign-in and PKCE callback exchange.
- Server-side session refresh through Next.js middleware.
- Protected application routes; unauthenticated requests are redirected to `/login`.
- Company membership is checked on the server before company data is displayed.
- Company and commercial-evidence reads use the user's Supabase session and existing PostgreSQL RLS policies. No service-role key is used in the browser or application routes.
- Accounts without an active company membership are denied company workspace access.

### Required deployment configuration

Set these Vercel environment variables for the deployment environments:
- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (preferred; available for production, preview and development in the connected Vercel project)
- `NEXT_PUBLIC_SUPABASE_ANON_KEY` (legacy fallback)

In Supabase Auth, add the production application URL and the `/auth/callback` URL to the allowed redirect URLs. Configure the email provider and templates before inviting users.

### Current boundary

The authenticated homepage, procurement, accounting and commercial fieldwork routes use the signed-in Supabase session. Commercial fieldwork displays database records and offers a validated import preview for the current browser backup. The browser backup is never automatically rewritten or deleted.

Do not provision additional founder or staff memberships until the intended account identities and roles have been confirmed by the company.

## Database-backed commercial fieldwork

The commercial pilot at `/pilot` uses the signed-in Supabase session for company-scoped reads and writes. PostgreSQL RLS remains the enforcement boundary; the browser never receives a service-role key.

### Legacy browser-data migration

- Supports the original `palma-ops-v1` localStorage array and exported `{ category, rows }` JSON backups.
- Validates IDs, duplicate IDs, record kinds, ISO dates, text fields and non-negative numeric values before import.
- Requires explicit zone mapping when a source label cannot be matched to a company zone. Transport quotes require both origin and destination mapping.
- Maps retailer demand, supplier verification, transport quotations and SKU cost models into the existing `commercial_evidence_records` record types.
- Retains founder zone decisions as `geospatial_observation` evidence with `record_purpose=founder_zone_decision_log`; this is a historical evidence log, not an activated operational approval.
- Preserves the full source row in JSONB metadata, including source ID and import batch ID. SKU cost components are also normalized into their matching ETB columns.
- Uses a generated `fieldwork_row_id` and company-scoped unique index for repeatable imports. Re-imports skip rows already stored.
- Does not delete or overwrite the browser backup. A validated JSON restore adds records to a preview instead of replacing current records.

### Migration status

The migration `20261208172857_palma_fieldwork_import_idempotency_v1.sql` is recorded in the production migration inventory as applied. The inventory is a source-control reconciliation record; it is not a complete fresh-project bootstrap. Do not reapply the migration to production. Before importing historical browser records, verify the live deployment and run the import preview and source-to-destination reconciliation.

### Known boundary

The importer can read localStorage only from the browser/device where the authorised user opens the pilot. It cannot retrieve localStorage from another device, browser profile or computer. Export the original backup there and restore it in the authenticated Palma workspace. Invalid records remain in the original backup and are not silently discarded.

## Supplier-call transcription roadmap

See [supplier-call transcription and quotation drafts](docs/supplier-call-transcription.md) and the [TinyASR adoption and evaluation plan](docs/tinyasr-adoption.md). A local JSONL WER/CER evaluation harness is available via `npm run test:tinyasr`; it scores reference/hypothesis pairs and does not run an ASR model. TinyASR inference, audio capture, provider calls, transcript persistence and procurement writes are not implemented or production-enabled.

## Procurement evidence audit

The Procurement workspace now includes a deterministic, read-only audit of the currently loaded supplier quotations. It flags missing or expired evidence, unverified quotes, prospect suppliers, missing MOQ/lead time/source references, unsupported currencies and invalid amounts. It does not verify suppliers, rank offers, recommend a purchase or authorize spending. The workspace also shows descriptive ETB unit-price dispersion using the newest current quote per supplier; expired, undated, non-ETB and invalid-price records are excluded, and unverified quotes remain visible. This is not a supplier ranking or purchase recommendation. See [Supplier quotation evidence audit](docs/procurement-evidence-audit.md).

## Authenticated procurement and accounting modules

- `/procurement` reads tenant-scoped purchase requests, supplier prospects, supplier quotations and purchase-order headers.
- Users with database-authorised roles can create draft purchase requests, submit their own requests for Founder A review, add supplier prospects and record supplier quotations as unverified evidence.
- The module does not approve requests, create purchase orders, mark suppliers verified, receive goods or approve invoices.
- `/accounting` reads the tenant-scoped chart of accounts, accounting periods, journal entries and journal lines. It is intentionally read-only.
- Journal creation, independent approval and posting are not exposed in this increment.

### Procurement schema gap

The production schema still lacks purchase-order lines, goods-receipt headers/lines, supplier-invoice headers/lines and three-way-match records. The purchase-order authority function still needs a durable related-transaction grouping model that prevents splitting across distinct requests while respecting the approved ETB 2,000 per related transaction and ETB 10,000 monthly Founder B limits. Do not enable PO approval, goods receipt, AP or procurement journal posting until the database-level policy and concurrency tests pass.

## Production migration inventory

See [the production migration inventory](docs/production-migration-inventory.md). The listed migrations have already been applied to the current production project; do not reapply them. The original pre-migration schema baseline still needs to be reconstructed and validated before this repository can provision a fresh Supabase project from zero.


## Advanced procurement release boundary

The advanced procurement workspace is available in source as `/procurement-v2`, `/receiving` and `/payables`, guarded by `NEXT_PUBLIC_PALMA_PROCUREMENT_V2_ENABLED=true`. The flag defaults to off. The existing `/procurement` route remains unchanged. The supplier master, effective-dated Founder B purchasing policies, purchase-order/receiving and supplier-invoice/AP migrations are tested in disposable PostgreSQL CI only; they are not applied to production. Founder A alone activates prospective policy versions; each approved Founder B order stores its policy ID and version. Matched AP proposals require a separate Founder A or Finance decision by someone other than the preparer; decisions are immutable evidence, not journal posting or payment. Do not enable the flag until a reconstructed staging database passes the migration and RLS/concurrency suite, production schema and migration history are reconciled, a verified backup/recovery plan exists, and the production migration window is explicitly approved.
