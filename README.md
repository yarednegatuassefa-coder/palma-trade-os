# Palma Trade Control Tower

Authenticated, shared commercial fieldwork workspace for Palma's Addis Ababa validation.

## Source of truth
- Supabase Postgres is the only operational record store. Browser localStorage is not used for business records.
- Supabase Auth magic-link sign-in is invite-only; public self-registration is disabled.
- Every company record is protected by Row Level Security and active company membership.
- Founder A alone can write distribution-zone reviews. Database constraints withhold weighted scores until every hard gate passes and all five score dimensions are supplied.
- Evidence records connect to company, zone and product IDs. Delivery quotes connect origin and destination zones.

## First-category hypothesis
Laundry detergent powder and dishwashing liquid. Validation hypothesis only, not proof of demand or authorization to buy stock.

## Fieldwork modules
Retailer demand, supplier verification, delivery quotations, geographic evidence, SKU landed economics, Founder A zone review.

## Setup
Set:
- NEXT_PUBLIC_SUPABASE_URL
- NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY

Then run `npm install`, `npm run dev`.

The project uses Supabase Auth OTP for existing users only (`shouldCreateUser: false`). Founder A must provision company memberships in `company_memberships`; no user can self-assign a company role. The initial Founder A membership is provisioned directly in the production database; user-specific membership bootstrap is not part of the reusable migration.

## Data integrity
- A/B/C/D evidence grades; OSM/OpenInfraMap data is not proof of commercial demand or operational service capacity.
- Retailer observed purchases are separate from stated interest.
- Supplier checks and quotes must be physically/currently verified.
- No simulated GPS, IoT, carrier tracking, sensors or 3D shipment status.
- No inventory purchase authorization is created by this app. Existing Founder B limits and Founder A approval controls remain unchanged.
- Do not enter private personal contact data, IDs or bank details in free-text fields.
