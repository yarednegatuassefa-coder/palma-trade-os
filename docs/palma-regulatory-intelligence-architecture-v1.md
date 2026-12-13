# PALMA Regulatory Intelligence — Architecture v1

**Owning domain:** PALMA Intelligence  
**Classification:** Dedicated capability, not an additional first-class domain  
**Status:** Component foundations exist; product not complete or production-ready

## Product mission

Monitor authoritative regulatory sources across jurisdictions, establish what changed, determine which legal entities and business processes may be affected, and convert verified requirements into traceable obligations with accountable owners and evidence.

## Functional divisions

1. Jurisdiction and source intelligence: jurisdiction hierarchy, regulator/source registry, official-source allowlists, source ownership, monitoring cadence and source health.
2. Regulatory monitoring: legislation, regulations, directives, tax and customs notices, licensing requirements, regulator announcements and sector rules.
3. Legal instrument registry: instrument identity, type, jurisdiction, publication/effective/expiry dates, amendment lineage, repeal and supersession.
4. Evidence and provenance: canonical source URL, retrieved snapshot, integrity hash, publication metadata, reviewer, review timestamp and interpretation version.
5. Regulatory change intelligence: detect new or amended instruments, compare versions, classify changes and preserve evidence.
6. Obligation intelligence: extract candidate obligations, identify applicability conditions, and map them to legal entities, processes, controls, accountable owners and deadlines.
7. Impact assessment: identify potentially affected PALMA domains, industry packs, products, transactions and operating locations.
8. Compliance calendar and licensing: filing dates, permits, renewals, certifications, recurring obligations and escalation.
9. Tax and trade intelligence: tax, customs, tariff, import/export and cross-border trade requirements.
10. Regulatory reporting and evidence: submission calendars, evidence packs, review status and audit-ready reporting.
11. Regulatory AI: source-grounded extraction, comparison, summaries and impact recommendations with citations and uncertainty disclosure.

## Domain relationships

- **PALMA Governance:** internal policies, control design, authorization, segregation of duties, compliance attestations and remediation oversight.
- **PALMA Documents:** controlled source documents, snapshots, records, retention and evidence storage.
- **PALMA Workflow:** assigned reviews, approvals, remediation tasks, escalations and deadlines.
- **PALMA Connect:** source adapters, APIs, webhooks and integration observability.
- **PALMA AI:** model and agent infrastructure; no legal authority or autonomous approval.
- **Business domains:** implement operational controls and authoritative transactions against approved obligations.

Regulatory Intelligence discovers, interprets and maps external legal requirements. Governance controls the organization's internal response. They are complementary, not interchangeable.

## Evidence and legal-safety requirements

- Prefer primary official sources; record source identity, jurisdiction, retrieval time and provenance.
- Never treat an unverified or pending record as an applicable legal rule.
- Preserve publication date separately from effective date and transaction/applicability date.
- Preserve amendment, repeal and supersession lineage; never silently overwrite prior instruments.
- Require qualified human review for legal interpretations and high-impact applicability decisions.
- Every obligation retains its source passage, instrument version, applicability rationale, reviewer and effective period.
- AI interpretations remain advisory until reviewed; AI cannot file statutory returns, change legal rules or attest compliance.
- Conflicting, unavailable or incomplete sources must be marked uncertain and routed for human review.

## Current implementation evidence

The repository contains:

- `src/lib/regulatory/registry.mjs`: regulatory-record validation and effective-date evaluation.
- `src/lib/regulatory/registry.test.mjs`: tests for HTTPS provenance, reviewer evidence, effective-date gating and blocking pending/unverified rules.
- `scripts/regulatory-monitor.mjs`: official-publication link extraction monitor.
- `scripts/regulatory-monitor.test.mjs`: tests for source-domain allowlists, deduplication, provenance and Amharic legal instrument titles.

These are component foundations, not a complete product. Multi-jurisdiction source operations, durable snapshots, amendment lineage, obligation extraction, impact workflows, compliance calendars, reviewer workbench and production monitoring remain outstanding.

## Delivery roadmap

1. Expand jurisdiction, regulator and authoritative-source registry with provenance and source-health controls.
2. Build durable legal-instrument records and immutable version/amendment lineage.
3. Implement scheduled source ingestion, diffing, deduplication and failure monitoring.
4. Add human review and interpretation workflow with evidence-bound approvals.
5. Build obligation extraction, applicability rules and legal-entity/process mapping.
6. Build impact assessment, compliance calendar, licensing and renewal workflows.
7. Integrate approved obligations into Governance, Workflow, Documents and affected business domains through versioned contracts.
8. Expand jurisdiction coverage only when authoritative sources, local legal review and maintenance ownership are established.

## Commercialization boundary

Regulatory Intelligence is independently roadmap-managed within PALMA Intelligence. It may later be commercialized as a standalone PALMA product while continuing to use shared PALMA platform services.
