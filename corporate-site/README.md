# Palma Corporate Website

Standalone public-facing Next.js application for PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. Deploy independently from the authenticated ERP with Vercel Root Directory set to `corporate-site`.

## Platform
- Corporate website and six digital-channel foundations: customer, supplier, B2B ordering, division storefronts, investor/partner information and careers.
- English/Amharic public site, responsive layout, SEO metadata, structured data, sitemap and robots controls.
- Privacy preference controls; optional analytics default off and no analytics provider activated.
- Separate Supabase backend: `Palma-Public-Platform` (`mloqgekrmkvvykimrewp`), isolated from Palma ERP.
- Supabase Auth SSR email-link sign-in, invitation-only (self-registration disabled).
- RLS-protected portal profiles, organisation/membership model, CMS roles/revisions and approval workflow, vacancies, private applications and enquiry tables.
- Public site contains only the Supabase publishable key. Never add a service-role key, ERP credential or direct ERP database connection.

## Environment
Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` in local development. Vercel project environment variables have been configured for the separate corporate website project.

Email sign-in is not yet operational: company SMTP sender and Auth redirect allowlist require configuration. Public portal account creation is intentionally disabled.

## Important functional boundary
The six channel routes are UX/product foundations, not completed business transaction systems. Customer/supplier onboarding, careers applications, B2B orders, storefront checkout/payments, investor document rooms, live CMS editing, analytics provider and ERP API operations are not activated. Sensitive operational tables have no anon/authenticated write grants. See `docs/digital-platform-architecture.md`.

## Local development
Run `npm install`, then `npm run dev`; use `npm run build` for production verification.

## Deployment
Separate Vercel project: `palma-corporate-website`, Root Directory `corporate-site`. The corporate domain and company email have not yet been purchased/configured. Deployment is currently constrained by the Vercel deployment quota.

## Before launch
Verify legal name/address, official contact details, leadership, approved claims, Amharic translations, actual divisions/products, licences and vacancies. Configure SMTP and redirect URLs, provision authorised users, implement channel workflows and test access isolation.
