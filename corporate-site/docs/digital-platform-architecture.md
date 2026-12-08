# Palma public platform architecture and delivery plan

## System boundary
The corporate site is a standalone Next.js application in `corporate-site/`. Its backend is the separate Supabase project **Palma-Public-Platform** (`mloqgekrmkvvykimrewp`) in `eu-central-1`. It is not the Palma ERP Supabase project. The public app has only the Supabase publishable key and project URL. No service-role key or ERP credential is included in application configuration.

The ERP database is not directly reachable from the public application. Any future ERP integration must use a server-to-server adapter with an explicit operation allowlist, request validation, organisation and record authorisation, idempotency for commands, rate limiting, audit events and data minimisation.

## Implemented database foundation
- Portal profile linked to Supabase Auth user.
- Customer, supplier, partner and investor organisation records with pending/approved/rejected/suspended lifecycle.
- Organisation memberships with owner/admin/member/viewer roles and active/pending/suspended status.
- CMS permissions and article revisions.
- CMS workflow: draft -> review -> approved -> published; author cannot approve their own article; only approved revisions can be published.
- Public vacancy catalogue and private career application records.
- Private enquiry intake table.
- Private document storage bucket.
- RLS enabled on all public tables. Public access is limited to published CMS articles and vacancies. Profile reads/updates are self-scoped. Organisation visibility is membership-scoped. Sensitive applications, enquiries, membership writes and private records have no anon/authenticated table grants or client write policies.
- SECURITY DEFINER functions have fixed search_path and explicit role checks. Execute is revoked from anon and granted only to authenticated where required.

## Authentication
The website uses Supabase SSR cookies and email one-time sign-in links. Public self-registration is disabled in the sign-in request (`shouldCreateUser: false`); accounts must be provisioned/invited. The sign-in flow requires company SMTP delivery and a configured Supabase Auth redirect allowlist. The site cannot complete email sign-in until those are configured and tested.

## CMS governance
Content lifecycle is draft -> review -> approved -> published -> archived. Authors, reviewers and publishers are separate permissions. Authors cannot approve their own content. Revisions are recorded with the acting user and change note. Public pages must render published content only. High-impact legal, financial, product, vacancy and investment statements require evidence and human approval before publication.

## Privacy and analytics
Optional analytics are off by default; no analytics provider is activated. Do not send personal data, customer/supplier/candidate identifiers, order details or free-text enquiries to analytics. Consent must precede any optional tracking. Retention, privacy notice and legal basis must be approved before activation.

## Channel roadmap
1. Customer: verified customer identity, organisation membership, approved order/invoice views and support requests.
2. Supplier: legal entity verification, qualification documents, purchase orders, goods-received discrepancies and invoice status.
3. B2B: customer-specific catalogues/pricing, quotes, order capture, fulfilment status and reconciliation.
4. Storefronts: division catalogue, stock/pricing authority, checkout, payment provider, tax and returns.
5. Investor/partner: approved public disclosures, enquiry intake and tightly controlled document rooms.
6. Careers: published vacancies, applications, CV uploads, retention policy and recruitment workflow.

Each channel remains read-only or non-transactional until its underlying workflow is fully authorised, tested and operated.

## Launch blockers
- Purchase/confirm the corporate domain.
- Create company email and configure SMTP sender identity.
- Add the final Vercel URL/domain to Supabase Auth redirect allowlist and set the canonical site URL.
- Provision authorised staff accounts and assign CMS roles after verifying the designated people.
- Implement server-side intake with anti-abuse/rate limits, secure file upload and operational ownership.
- Implement and test narrowly scoped ERP API integration; never connect the browser to the ERP database.
- Configure actual CMS editorial UI, verified company content, vacancies and product catalogue.
- Vercel deployment quota must permit a new deployment before public verification.

## Not yet operational
This is an architecture and backend foundation, not a completed business portal suite. Customer/supplier onboarding, candidate applications, B2B order creation, e-commerce payments, investor document rooms, CMS user interface, analytics and ERP transaction APIs are not yet live. No public account can access business records until an organisation membership and explicit permissions are provisioned.
