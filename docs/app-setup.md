# Palma ERP Application Setup

## Runtime
- Next.js 16.5.1
- React 19.3.1
- Supabase JavaScript 2.120.0
- Supabase SSR 0.12.7
- Vercel deployment target
- Supabase project: `qodqyexodksalsvfcxey`

## Required environment variables
Set in Vercel Production, Preview and Development:
- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

Only the Supabase publishable key belongs in browser-visible configuration. Never expose a Supabase secret/service-role key in `NEXT_PUBLIC_*` variables or browser code.

## Authentication and access bootstrap
The app uses email magic-link sign-in with `shouldCreateUser: false`. A user must first be invited/created in Supabase Auth by an administrator. Successful authentication alone does not grant company access.

After the actual Auth user UUIDs are known, Founder A membership can be inserted by a trusted database administrator:

```sql
INSERT INTO public.company_memberships (company_id, user_id, role, active)
SELECT c.id, '<FOUNDER_A_AUTH_USER_UUID>'::uuid, 'founder_a', true
FROM public.companies c
WHERE c.trading_name = 'Palma' AND c.country_code = 'ET';
```

Founder B:

```sql
INSERT INTO public.company_memberships (company_id, user_id, role, active)
SELECT c.id, '<FOUNDER_B_AUTH_USER_UUID>'::uuid, 'founder_b', true
FROM public.companies c
WHERE c.trading_name = 'Palma' AND c.country_code = 'ET';
```

Replace the placeholders only with verified IDs from Supabase Auth. Do not expose service-role credentials to the application. Membership changes must be performed by a trusted administrator and recorded in the governance register.

## Supabase Auth URL configuration
Add the Vercel production domain and preview domains to the Supabase Auth redirect allowlist, including the exact callback path `/auth/callback`. Keep local development redirect URLs restricted to localhost.

## Current application scope
- Login and session refresh
- Membership-gated workspace
- Overview metrics
- Anonymous retailer interview capture
- Supplier and product master records
- Supplier quotation capture
- Purchase request submission
- Read-only inventory, sales/cash and finance views

## Not yet enabled
- Founder approval UI for purchase requests
- Purchase order creation and item lines
- Goods receipt and stock valuation
- Sales order lines, fulfilment and invoice issuance
- Payment allocations and bank reconciliation
- Journal entry creation/posting and period-close UI
- User invitation and membership administration UI
- Multi-company workspace selector

## Go-live gates
1. Reconstruct the original database schema baseline in source control.
2. Verify Auth invitation and membership bootstrap with Founder A.
3. Verify Founder B access and the purchasing authority controls.
4. Complete RLS tests for each role and each module.
5. Complete purchase-order lines, goods receipt, sales and payment workflows.
6. Test backups, recovery and audit-log completeness.
7. Verify live mobile and desktop workflows before entering real business data.
