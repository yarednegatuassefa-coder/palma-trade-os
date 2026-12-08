# Palma Corporate Website

Standalone public-facing Next.js application for PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. Deploy independently from the authenticated ERP by creating a separate Vercel project with Root Directory set to `corporate-site`.

## Implemented in this foundation
- Mobile-first corporate site with English/Amharic language switching, responsive layouts, metadata, Organization structured data, sitemap and robots policy.
- Dedicated channel information routes for customer portal, supplier portal, B2B ordering, division storefronts, investor/partner information and careers applications.
- Privacy preference UI; optional analytics consent defaults off. No analytics vendor is activated.
- Public enquiry API adapter remains disabled until HTTPS webhook environment variables are configured.
- Architecture specification for the CMS approval process, privacy, channel delivery, ERP API boundary and data classification.

## Important functional boundary
The six channel routes are UX/product foundations, not completed transaction systems. They do not yet authenticate users, accept applications, process orders or payments, store customer/supplier records, publish CMS content or call ERP APIs. These require a separately configured public-platform backend, identity provider, CMS storage, verified catalogue/vacancy data, payment/fulfilment providers and operational policies. No live product, vacancy, payment or account service is claimed.

## Security boundary
- No ERP service-role key, private ERP routes, customer records, supplier pricing, employee records or internal finance data are included.
- The public site does not connect directly to the ERP database.
- Future ERP integration must use allowlisted server-to-server APIs and least-privilege authorisation; never expose ERP credentials as `NEXT_PUBLIC` variables.
- Do not submit confidential, financial or identity information through the public enquiry form.

## Local development
Run `npm install`, then `npm run dev`; use `npm run build` for production verification.

## Deployment
Use the separate Vercel project `palma-corporate-website` with Root Directory `corporate-site`. The corporate domain and email infrastructure have not yet been purchased/configured. Set `NEXT_PUBLIC_SITE_URL` only after the production domain is confirmed.

## Before launch
Verify the company address, official phone/email, leadership biographies, approved corporate statements, legal details and Amharic copy. Publish only verified divisions, products, licences, subsidiaries, announcements and vacancies.
