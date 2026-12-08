# Palma Corporate Website

Standalone public-facing Next.js application for PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. Deploy independently from the authenticated ERP by creating a separate Vercel project with Root Directory set to `corporate-site`.

## Security boundary
- No Supabase client, ERP credentials, service-role key, private ERP routes, customer records, supplier pricing, employee records or internal finance data are included.
- The public site does not connect directly to the ERP database.
- Enquiry delivery remains disabled until server-side HTTPS webhook variables `PALMA_ENQUIRY_WEBHOOK_URL` and `PALMA_ENQUIRY_WEBHOOK_TOKEN` are configured. Never expose these as NEXT_PUBLIC variables.
- Do not submit confidential, financial or identity documents through this public form.

## Local development
Run `npm install`, then `npm run dev`; use `npm run build` for production verification.

## Deployment
Create a separate Vercel project linked to this repository and set Root Directory to `corporate-site`. Keep it separate from the Palma ERP Vercel project. Configure a dedicated public domain and `NEXT_PUBLIC_SITE_URL`.

## Before launch
Verify the company address, official phone/email, leadership biographies, approved vision and mission, publication workflow, legal details and Amharic copy. Publish only verified divisions, products, licences, subsidiaries, announcements and vacancies. Strategic scope is not a claim of active licensed operations.

## Quality gate
The pull-request CI also installs this package independently and runs its production Next.js build.
