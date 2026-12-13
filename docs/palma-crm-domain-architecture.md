# PALMA CRM — Domain Architecture v1

**Product:** PALMA CRM  
**Owning company:** PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.  
**Platform layer:** Business application  
**Delivery status:** Architecture foundation only; no production CRM schema or workflow is released.

## 1. Product mandate

PALMA CRM is the system of record for customer relationships and commercial pipeline intelligence. It manages the relationship from first identifiable prospect through account development, opportunity, customer engagement, service and retention.

CRM is a first-class PALMA OS business application. It is not a tab inside Commerce and is not a generic contact list. It owns customer relationship data and the lifecycle of sales engagement.

## 2. Bounded context and authoritative ownership

| Domain | Owns | Does not own |
|---|---|---|
| PALMA CRM | Customer accounts, contacts, leads, opportunities, activities, interaction timeline, segmentation, marketing consent, customer service cases and retention workflows | Authoritative prices, accepted orders, stock, invoices, receipts, credit balances or ledger entries |
| PALMA Commerce | Price lists, discounts, priced quotations, quote revisions, sales orders, channel transactions, fulfilment, delivery, returns and refunds | Lead qualification, relationship history, contact ownership, campaign consent or opportunity pipeline |
| PALMA ERP | Supplier master, procurement, inventory, delivery operations and operational execution | Customer opportunity pipeline or customer engagement history |
| PALMA Finance | Customer invoices, receivables, credit exposure, receipts, allocations, collections and accounting | Lead/opportunity values or unaccepted proposal values |
| PALMA Core / Governance | Identity, tenant context, permission policy, audit and shared control contracts | CRM-owned customer relationship records |

A company may be both a PALMA supplier and a PALMA customer. That does not justify silently merging the supplier and customer records. Any future cross-domain party-linking capability must use an explicit reviewed identity-resolution process with provenance and survivorship rules.

## 3. CRM capability map

### Customer 360°
- Organisation and individual customer accounts.
- Multiple contacts, roles, decision-makers and relationship links.
- Address and communication channels with source/provenance.
- Account ownership, territory, segment and lifecycle status.
- Unified interaction timeline across calls, meetings, messages, notes and tasks.
- Consent, communication preferences, lawful basis and suppression records.

### Lead and opportunity management
- Lead capture from manual entry, imports, web forms and authorized integrations.
- Deduplication candidates and human-reviewed merges; never auto-merge uncertain identities.
- Qualification criteria, source, owner, priority and disposition reason.
- Configurable opportunity pipelines and stage transition rules.
- Expected value, currency, probability, target close date and forecast category.
- Competitors, stakeholders, risks, next action and evidence.
- Closed-won/lost reason and immutable stage history.

### Sales engagement
- Tasks, calls, meetings, follow-ups and reminders.
- Email/WhatsApp/SMS interaction references through approved adapters.
- Proposal and quotation engagement records.
- Link to Commerce's authoritative priced quotation by stable ID and version.
- A CRM opportunity marked won is not itself an order or financial posting.

### Marketing and lifecycle
- Segmentation based on governed, explainable criteria.
- Campaigns, audience membership, delivery and attribution.
- Consent capture with purpose, channel, source, timestamp and policy/jurisdiction.
- Suppression, unsubscribe and preference enforcement before outbound communication.
- Retention, churn-risk signals and customer feedback.

### Customer service
- Cases, complaints, requests and service incidents.
- Priority, owner, queue, status, SLA clock and escalation.
- Related account, contact, opportunity, Commerce order or Finance invoice references.
- Resolution code, customer response and satisfaction feedback.
- Service history remains visible in the customer timeline without copying source transactions.

### CRM intelligence
- Pipeline coverage, stage conversion, win/loss, sales-cycle duration and forecast accuracy.
- Account engagement, retention and service-level indicators.
- Source-linked AI summaries and next-best-action recommendations.
- AI may draft and recommend; it cannot change consent, approve discounts, commit orders or alter customer records without an authorized human command.

## 4. Core data concepts

Initial conceptual entities (not a migration specification):

- `crm_accounts`: customer organisations and individual account profiles.
- `crm_contacts`: people linked to one or more customer accounts, with relationship roles.
- `crm_leads`: unqualified prospect records and qualification history.
- `crm_opportunities`: pipeline records with stage/version history and forecast attributes.
- `crm_activities`: calls, meetings, tasks, notes and interaction references.
- `crm_campaigns`: campaign definition, audience and attribution metadata.
- `crm_consent_records`: append-only consent, withdrawal and preference evidence.
- `crm_cases`: customer service cases, SLA and resolution history.
- `crm_relationship_links`: explicit relationships among accounts, contacts and opportunities.

All tenant-owned records require company scoping, server-derived identity, RLS, explicit grants, append-only audit for sensitive transitions and tested cross-tenant denial. Unique and deduplication constraints must be designed for real-world names, phone numbers and email addresses without assuming any single field is globally unique.

## 5. Integration contracts

CRM integrates through typed domain services and versioned events; it must not write directly into another module's tables.

| Producer | Contract / event | Consumer |
|---|---|---|
| CRM | `crm.lead.qualified.v1` | CRM opportunity workflow / authorized Connect adapters |
| CRM | `crm.opportunity.stage_changed.v1` | Analytics and Intelligence |
| CRM | `crm.opportunity.won.v1` | Authorized Commerce hand-off; does not create an order by itself |
| Commerce | `commerce.quote.issued.v1`, `commerce.order.confirmed.v1` | CRM timeline and account engagement |
| Finance | `finance.customer_invoice.issued.v1`, `finance.receipt.allocated.v1` | CRM customer timeline and account context |
| ERP / Connect | Delivery and service-status references | CRM customer timeline and case context |

Every event needs tenant scope, stable event ID, aggregate ID/version, occurred-at timestamp, schema version, source reference, idempotency handling and authorization context. Consumers must tolerate duplicate delivery and out-of-order events.

## 6. Security, privacy and governance

- Resolve company scope from the authenticated server-side principal; never trust a browser-provided company ID.
- Enforce RLS and server-side authorization. CRM UI visibility is not permission.
- Separate read, create, update, export, merge, campaign-send and case-close permissions.
- Treat bulk export, contact merge, marketing sends and consent changes as elevated-risk commands.
- Record consent purpose, channel, provenance, timestamp and withdrawal; enforce jurisdiction-specific rules before sending.
- Minimize personal data, define retention and deletion/erasure workflows, and preserve legally required audit evidence without retaining unnecessary personal details.
- Restrict sensitive notes and attachments; private files use PALMA Documents authorization.
- AI access is tenant-, user-, purpose- and risk-scoped. No model receives unrestricted customer data or action authority.

## 7. Delivery sequence

1. **CRM foundation:** bounded-context contract, permission catalogue, data dictionary, tenant and privacy model.
2. **Customer 360°:** account/contact commands, deduplication review, audit and timeline.
3. **Lead and opportunity:** capture, qualification, assignment, stages, pipeline and activity management.
4. **Commerce hand-off:** versioned quote links and explicit won-opportunity-to-order command; no automatic order creation.
5. **Service and retention:** cases, SLA queues, consent-aware communication preferences.
6. **Marketing automation:** campaign orchestration only after consent, suppression, provider and jurisdiction controls are verified.
7. **Intelligence and AI:** source-linked reporting and bounded recommendations after data quality and authorization gates pass.

## 8. Explicit non-goals and release gates

- No CRM database migration is authorized by this architecture document.
- No CRM permission grants are seeded by job title or membership role.
- No direct cross-module table writes or duplicate authoritative sales orders, invoices or ledger records.
- No external business (including Cloud L, LYRA or MMV Medical) is automatically a PALMA-owned CRM tenant or data asset.
- No customer messaging provider is enabled without credential, consent, legal and delivery/reconciliation review.
- No feature is described as implemented or production-ready until end-to-end functionality, tenant isolation, authorization, concurrency, privacy, backup/restore and intended deployment are verified.
