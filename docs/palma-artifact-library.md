# Palma Artifact Library v1

## Purpose

The Artifact Library is an authenticated, company-scoped catalogue with a published-template catalogue and a separate company review queue for starter drafts. It borrows the discovery-and-reuse interaction pattern from public artifact galleries without adopting public sharing, creator feeds or cross-company discovery.

## v1 scope

- Authenticated server-rendered route: `/library`.
- Search and filter by title, description, artifact type and division.
- Preview purpose, prerequisites, inputs, outputs and full template text.
- Show the current approved version and last-updated date.
- Use the existing Palma green/white design system.
- The homepage links to the library.
- Seed four neutral evidence-capture / analysis templates for each existing company: supplier capability record, retailer demand interview, SKU landed-cost analysis and commercial pilot review. They are inserted as drafts in the review queue, not as approved or published templates.

The templates are blank working aids awaiting company review. They are not approved policies and do not establish legal requirements, supplier approval, accounting treatment, tax treatment, procurement authority, purchase approval or a product-quality standard. Their content explicitly distinguishes evidence from assumptions and decisions. The v1 UI lets members inspect the drafts but does not let anyone approve or publish them.

## Security model

- The server authenticates through the existing Supabase SSR client.
- Company IDs are derived from active `company_memberships` for the authenticated user.
- Every template row is tenant-owned through `company_id`.
- RLS requires an active membership in the same company.
- v1 exposes published company-visible templates to the catalogue and company-visible drafts to the separate internal review queue; all access requires active membership.
- Anonymous access is not granted.
- Client roles receive SELECT only; INSERT, UPDATE and DELETE are revoked.
- No public listing, public URL, cross-company search or service-role key is used.
- Template version rows are immutable; changes require a new version.

## Explicitly not in v1

- Creating, editing, publishing, reviewing or archiving templates in the UI.
- Creating personal copies or editing a copy.
- Executable code, imported apps, scripts or external integrations.
- Favourites, usage counts, ratings or popularity ranking.
- Uploading attachments or arbitrary files.
- Public sharing or cross-company discovery.

The next phase should add a separate artifact-instance table with immutable source-template/version provenance, private or company visibility, owner permissions and audit history. A copy must never mutate its source template.

## Migration and release status

Migration: `20261210100000_palma_artifact_library_v1.sql`.

The migration is source-controlled on the feature branch and has not been applied to production. It must first be tested against a disposable database that reproduces the current Palma schema and RLS baseline. The production migration inventory warns that the repository does not yet reconstruct a complete fresh-project baseline; do not attempt a fresh database bootstrap using this migration alone.

Do not claim the library is live until the migration is reviewed and applied to the intended Supabase project, CI passes, and Vercel confirms deployment.
