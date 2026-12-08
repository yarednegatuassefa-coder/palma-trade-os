# Palma Trade Control Tower

Evidence-led operating dashboard for Palma's Addis Ababa distribution validation.

## First-category hypothesis
Laundry detergent powder and dishwashing liquid. This is a validation hypothesis, not a purchase approval or a claim of proven demand.

## Workflow
1. Retailer interviews: observed/evidenced purchases are separated from stated interest.
2. Supplier verification: physical checks, comparable written quotations, MOQ and lead time.
3. Transport quotations: actual origins, destinations, vehicle/load and handling.
4. SKU economics: landed cost and contribution per saleable unit.
5. Distribution-zone review: evidence gaps and Founder A decision.

## Data limitations
- Commercial fieldwork now reads and writes through the authenticated company database. Legacy browser records remain as a local recovery source until explicitly imported. Export/import JSON supports transfer; each register supports CSV export.
- Procurement and accounting workspaces use authenticated tenant-scoped database reads. Sensitive personal, banking or identity data should not be entered into free-text evidence fields.
- No GPS, IoT, carrier API, live shipment status, warehouse sensor or 3D container telemetry is connected.
- Zone diagram is a discovery index, not a surveyed map or verified customer/supplier location.
- Empty registers are intentional. No retailers, suppliers, prices, routes, sales or demand have been fabricated.
- Founder review is recorded manually. No weighted score or purchase approval is automated. Existing delegated purchasing limits remain in force.

## Run
npm install
npm run dev


## Authenticated workspace foundation

The application now has a Supabase SSR authentication boundary:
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

The authenticated homepage, procurement, accounting and commercial fieldwork routes use the signed-in Supabase session. Commercial fieldwork displays existing database records and offers a validated import preview for the current browser backup. The browser backup is never automatically rewritten or deleted. Actual import remains blocked until the reviewed idempotency migration is applied.

Do not provision additional founder or staff memberships until the intended account identities and roles have been confirmed by the company.


## Database-backed commercial fieldwork

The commercial pilot at `/pilot` now uses the signed-in Supabase session for company-scoped reads and writes. PostgreSQL RLS remains the enforcement boundary; the browser never receives a service-role key.

### Legacy browser-data migration

- Supports the original `palma-ops-v1` localStorage array and exported `{ category, rows }` JSON backups.
- Validates IDs, duplicate IDs, record kinds, ISO dates, text fields and non-negative numeric values before import.
- Requires explicit zone mapping when a source label cannot be matched to a company zone. Transport quotes require both origin and destination mapping.
- Maps retailer demand, supplier verification, transport quotations and SKU cost models into the existing `commercial_evidence_records` record types.
- Retains founder zone decisions as `geospatial_observation` evidence with `record_purpose=founder_zone_decision_log`; this is a historical evidence log, not an activated operational approval.
- Preserves the full source row in JSONB metadata, including source ID and import batch ID. SKU cost components are also normalized into their matching ETB columns.
- Uses a generated `fieldwork_row_id` and company-scoped unique index for repeatable imports. Re-imports skip rows already stored.
- Does not delete or overwrite the browser backup. A validated JSON restore adds records to a preview instead of replacing current records.

### Migration gate

The migration `20261208170000_palma_fieldwork_import_idempotency_v1.sql` adds the generated source-row identity and unique index. It is included for review only and has not been applied to the production database. The new database-backed page reports the missing migration instead of pretending writes succeeded.

### Known boundary

The import only reads the current browser's localStorage when an authorised user opens the pilot in that browser. It cannot retrieve localStorage from another device, browser profile or computer. Export the original backup there and restore it in the authenticated Palma workspace. Invalid records remain in the original backup and are not silently discarded.


Import sequencing: review and apply the idempotency migration before enabling fieldwork imports in production. The migration is not part of the production database migration history yet.


## Authenticated procurement and accounting modules

- `/procurement` reads tenant-scoped purchase requests, supplier prospects, supplier quotations and purchase-order headers.
- Users with database-authorised roles can create draft purchase requests, submit their own requests for Founder A review, add supplier prospects and record supplier quotations as unverified evidence.
- The module does not approve requests, create purchase orders, mark suppliers verified, receive goods or approve invoices.
- `/accounting` reads the tenant-scoped chart of accounts, accounting periods, journal entries and journal lines. It is intentionally read-only.
- Journal creation, independent approval and posting are not exposed in this increment.

### Procurement schema gap

The production schema still lacks purchase-order lines, goods-receipt headers/lines, supplier-invoice headers/lines and three-way-match records. The purchase-order trigger also retains an obsolete supplier-month ETB 2,000 ceiling that conflicts with the approved ETB 10,000 monthly Founder B cap. These gaps must be corrected and tested before enabling PO approval, goods receipt, AP or procurement journal posting.
