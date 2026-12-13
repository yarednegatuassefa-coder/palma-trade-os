# PALMA CRM — Functional Foundation v1

**Status:** implementation foundation in review; not production released.  
**Owner:** PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.  
**Workspace:** `/crm`

## Delivered in this phase

- Authenticated, company-scoped CRM workspace.
- Customer account and contact lists.
- Server actions for account and contact creation. The requested company is revalidated against the signed-in principal on the server; actor identity is derived from `auth.uid()` inside database commands.
- Customer 360 data model proposal: accounts, contacts, multi-account contact relationships, duplicate-review candidates, command receipts and append-only audit events.
- Idempotent create-account, create-contact and link-contact RPC contracts. Reusing an idempotency key with a different payload is rejected.
- Explicit CRM permission catalogue entries for account/contact access and maintenance, duplicate review, leads, opportunities, activities, cases, consent, campaigns and customer merges. Every permission remains `catalog_only_no_role_grants`; no role receives automatic access.
- Database read policies require explicit grants and apply deny precedence. Command functions require an authenticated actor, active company membership, explicit permission, company policy-version serialization and an append-only audit event.

## Data ownership

| Capability | Authority |
|---|---|
| Customer accounts, contacts, relationship links, leads, opportunities, activities, consent and service cases | CRM |
| Priced quotations, quote revisions, accepted sales orders, fulfilment, returns and refunds | Commerce |
| Customer invoices, receivables, credit exposure, receipts and ledger postings | Finance |

CRM stores references to Commerce and Finance records; it does not create or mutate those records directly. A won opportunity is not an order. An issued quotation is not an invoice. No relationship identity is silently merged with ERP supplier records.

## Security contract

- Tenant scope is checked against the authenticated principal; client-supplied company IDs never confer access.
- Human actor identity is derived from `auth.uid()`; there is no caller-supplied actor UUID.
- Permission grants are explicit, company-scoped and revocable. Missing permission means deny.
- Explicit deny overrides allow.
- Account/contact creation and relationship linking use authenticated RPCs; browser table writes are not granted.
- Command receipts bind actor, company, command, idempotency key and payload hash.
- Audit records are append-only; sensitive customer merges, consent changes and campaign sends are elevated-risk permissions.
- No autonomous AI actions are enabled.

## Deliberately not delivered yet

- Production schema or migration.
- Opportunity pipeline workspace, stage-transition command with maker-checker approval and forecast engine. The current schema supports stage history, but does not yet expose a stage-change command.
- Activity/task timeline UI and communication-provider adapters.
- Duplicate candidate generation/review UI and human-reviewed merge command.
- Consent recording/withdrawal commands. The append-only evidence schema exists, but writes remain withheld until maker-checker and jurisdiction controls are implemented.
- Campaign orchestration, audience suppression evaluation and outbound-provider execution. Campaign definitions are not send authority.
- Commerce quote/order hand-off.
- Service cases, SLA queues, consent and marketing campaign execution.
- CRM runtime permission provisioning or registry-administrator bootstrap.

## Release gates

1. Reconcile the candidate schema against the incomplete production baseline; do not apply it to production.
2. Replay the candidate schema in disposable PostgreSQL 17 with Supabase auth/roles stubs and compare constraints, indexes, policies, grants and function definitions.
3. Test two-tenant isolation, explicit deny precedence, grant revocation races, idempotent concurrent requests, append-only audit, cross-company relationship rejection and rollback on audit failure.
4. Test lead qualification and opportunity creation, pipeline/stage integrity, owner membership validation, activity entity links, command idempotency and audit rollback.
5. Test service case state transitions, concurrent resolution, SLA event history and consent/audience tenant isolation.
6. Review privacy, retention, erasure, consent purpose/channel/jurisdiction and sensitive-field access.
7. Implement maker-checker-controlled stage transitions, duplicate review/merge, consent recording and Commerce hand-off as separate versioned commands; no direct cross-domain table writes.
8. Only after all gates pass: obtain explicit release approval, create a reviewed migration and deploy separately.

**Important:** this is a proposal and code foundation. The CRM workspace must not be described as production-ready until its database schema, permissions and end-to-end commands are released and verified.
