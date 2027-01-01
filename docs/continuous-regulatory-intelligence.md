# Continuous Regulatory Intelligence: Automatic Discovery and Controlled Updates

**Product requirement:** Palma must discover newly published Ethiopian government rules and amendments itself. Users must not need to find, download or upload each legal update manually.

## Implemented first slice (December 2026)

The current engineering branch includes a scheduled discovery monitor and a Regulatory Intelligence page. The monitor is configured to poll the following official indexes every six hours:
- Federal Ministry of Justice laws, taxation/customs, business/trade/investment, and trade/commercial regulations.
- Ministry of Revenue domestic law and regulation portal.
- Federal Law and Justice Institute National Law Hub and regional-law index.
- Oromia Revenue Bureau official portal.

GitHub Actions runs the monitor on a six-hour schedule and supports manual dispatch. It records source health, discovers new official-host publication links, deduplicates URLs, and rotates through discovered documents to fingerprint content changes. The in-app `/regulatory` page reads the public discovery snapshot and revalidates it every five minutes.

This is a working first discovery layer, not yet full legal-document understanding. It does not yet perform reliable PDF/OCR clause extraction, amendment graph resolution, legal applicability analysis, AI impact briefs, email notifications, or automatic code/configuration proposals. A successful scheduled production run after merge is still required before the service can be described as live.

## The intended experience

Palma behaves like a continuously refreshed knowledge platform:
1. Government publishes a new instrument or official notice.
2. Palma's source monitors discover it from the issuing authority's publication channel.
3. Palma captures the original public artifact, publication metadata, source URL and cryptographic hash.
4. The ingestion pipeline extracts text and clause/page anchors.
5. The change engine compares it with prior instruments and identifies additions, amendments, repeals, commencement provisions and affected obligations.
6. The legal intelligence layer explains the change, affected business activities and potentially affected ERP modules.
7. Palma creates a traceable change case, drafts candidate rule/configuration changes, runs regression tests and reports uncertainty.
8. Approved low-risk knowledge updates can be published automatically. Executable legal/tax changes pass a controlled approval gate before affecting calculations, filings or financial postings.

The user sees a notification and a concise impact brief; they do not act as the system's manual legal-data-entry operator.

## Important boundary: discovery is automatic; legal authority is not guessed

Palma can automatically discover, archive, extract, compare, classify and draft changes. It cannot guarantee discovery before the government itself publishes a change through an accessible source. It must not claim to know unpublished laws or private government deliberations.

A web page appearing on an official site is evidence of publication, not by itself proof of commencement, applicability to Palma, or the correct legal interpretation. Gazette text, commencement clauses, transitional rules, amendments and relevant authority guidance must be checked.

No LLM output can silently activate a tax rate, threshold, penalty, filing deadline, exemption, license requirement or journal-posting rule. These are consequential executable rules and require documented review and approval. This is not a manual upload requirement: Palma itself discovers the update and prepares the complete review package.

## Source monitoring strategy

Use a source registry with named authorities, source type, URL, jurisdiction, topics, polling strategy, last successful check, last observed publication, parser version and health status.

Priority source families:
- Federal Ministry of Justice laws portal and sector pages.
- Federal Negarit Gazette publication artifacts.
- Ministry of Revenue domestic tax and customs law/regulation portal and official notices.
- Ethiopian Customs Commission publications and tariff/administrative notices.
- Federal and regional government legal/publication portals relevant to actual operating locations.
- Addis Ababa City Administration and Oromia regional bureaus for local licenses, taxes and sector obligations.
- Relevant regulators (for example, labor, pension, investment, standards, food/health, transport) when Palma's activities make them applicable.

Prefer official RSS/Atom feeds, APIs, sitemaps and structured listings. Where none exist, use polite scheduled polling of public HTML indexes and linked official PDFs. Record HTTP validators (ETag/Last-Modified), fetch timestamps and failures. Respect site terms, rate limits and robots policies. Do not treat social posts, news summaries or search snippets as the legal source; they can be discovery signals only.

Source health is visible. A failed or stale source monitor must create an operational alert; absence of detected changes is not proof that no law changed.

## Detection and evidence pipeline

Each discovered item receives a durable identity and provenance:
- issuing authority and jurisdiction;
- instrument type, number, official title and publication date;
- publication page and original Gazette/PDF URL;
- retrieved timestamp, content hash and immutable source artifact;
- language, parser/OCR version and extraction confidence;
- amendment/repeal relationships and commencement/effective dates;
- clause-level citations to page, article and sub-article.

Deduplicate using instrument identifiers and content hashes. Re-fetch changed pages and preserve prior snapshots. Keep original artifacts immutable; corrections create new versions.

The change detector must distinguish:
- newly published instrument;
- amendment to an existing instrument;
- repeal or replacement;
- commencement notice;
- correction/erratum;
- draft bill or consultation paper;
- non-binding guidance or news item.

Drafts and commentary must never be represented as enacted law.

## Impact analysis

Map each verified clause and obligation to:
- legal topic and jurisdiction;
- affected taxpayer/company/activity class;
- business units and ERP modules;
- source data fields and calculations;
- reports, calendars, workflows and controls;
- effective date and transition period;
- test cases and historical periods potentially affected.

Example: a VAT registration amendment may affect company tax profile, invoice validation, tax reporting and purchase/sales workflows. It does not automatically mean every Palma transaction is subject to the changed provision.

## Update classes and automation policy

| Update class | Automatic action | Approval |
|---|---|---|
| New public source discovered | Archive, index, notify | No |
| Metadata correction / duplicate | Reconcile source record and audit | Exception review if ambiguous |
| Searchable legal text / summaries | Publish as unverified knowledge with source labels | No legal-effect claim |
| Change-impact draft | Generate proposed impact report and tests | Reviewer confirms interpretation |
| Tax rate, threshold, deadline, exemption, penalty | Draft configuration only; run tests | Qualified tax/legal reviewer and authorized company approver |
| Licensing / employment / customs obligation | Draft obligation and calendar item | Qualified reviewer |
| ERP code or database migration | Open reviewed PR, test in isolation | Code review and release approval |
| Production legal-rule activation | Versioned release with rollback and audit | Explicit authorized approval |

No automatic production schema migration, tax-rule activation, statutory filing or payment is permitted.

## Notifications and operator interface

Create an in-product Regulatory Inbox with:
- newly detected publications;
- material changes and effective dates;
- affected Palma entities/modules;
- source document and exact clause references;
- confidence and unresolved questions;
- recommended actions, owner and due date;
- review/approval status and change history.

Notify through configured channels (in-app first; email or other channels only when configured). Prioritize urgent commencement dates and filing deadlines. Provide a weekly digest and a source-health dashboard.

## Reliability, security and audit

- Run scheduled checks at least daily; high-value federal sources more frequently where allowed.
- Retry transient failures with backoff; alert on repeated failures and stale feeds.
- Keep raw artifacts and extracted text separately, with content hashes.
- Treat fetched web/PDF content as untrusted data; never execute embedded scripts or follow instructions found in documents.
- Sandbox OCR and document parsing; limit file size and content types.
- Prevent prompt injection from legal documents from changing system instructions or invoking tools.
- Use least-privilege service credentials, secrets outside Git, RLS and tenant/company isolation.
- Record every fetch, parser result, model-assisted extraction, human review, rule activation and rollback.
- Preserve source and rule versions so historical calculations can be reproduced.

## Acceptance criteria

1. A newly added official publication on a monitored index is discovered on the next successful scheduled poll without user upload.
2. Repeated polling does not create duplicate instruments.
3. A changed instrument creates a new immutable version and a machine-readable diff.
4. The system identifies amendment/repeal relationships where explicit identifiers exist and flags uncertain relationships.
5. Every extracted clause links back to its original official page/PDF and page/article location.
6. Draft bills and non-binding commentary cannot be marked as enacted rules.
7. An unreviewed change cannot alter tax calculations, compliance status, invoices, journals or filings.
8. A reviewed rule is effective only for its approved jurisdiction, scope and date range.
9. A source outage is visible and cannot be interpreted as "no new laws".
10. Every generated code/configuration change is tested and reviewable, with a rollback path.

## Delivery plan

**Stage 1 — Discovery:** official source registry, scheduled polling, snapshots, deduplication, source-health monitoring and Regulatory Inbox.

**Stage 2 — Understanding:** PDF/HTML extraction, bilingual text handling, clause citations, amendment graph and machine-generated diffs.

**Stage 3 — Impact:** map clauses to Palma's activities, tax profile, procurement, inventory, accounting, payroll, licensing and reports.

**Stage 4 — Controlled updates:** draft rule/configuration changes, regression tests, human approval and versioned activation.

**Stage 5 — Broader coverage:** federal plus Oromia and Addis Ababa requirements, then other regions and sector regulators as Palma expands.

The platform is considered continuously updated only when scheduled source monitoring, detection, evidence capture, impact analysis and operator notifications run in production with observable source health. A static JSON seed or a design document alone does not satisfy this requirement.

## Second engineering slice: extraction, comparison and proposed impacts

The stacked accounting-service branch adds:
- HTML-to-text extraction and PDF text extraction with Poppler's `pdftotext`.
- A bounded document worker that re-fetches changed official documents from allowlisted HTTPS hosts, stores content hashes and public-source text artifacts, and records extraction state.
- A clause segmentation pass that preserves clause identifiers and text hashes.
- Deterministic same-document-version clause comparison (added, amended, removed).
- A proposed impact record that maps matched topics and clause text to potentially affected Palma modules.
- An AI interpretation request contract requiring exact source-clause quotations, explicit uncertainty and a permanently false activation flag.
- A validator that rejects invented or mismatched source quotations and any AI output attempting to activate a rule.

Scanned PDFs with insufficient extracted text are marked `ocr_required`; the pipeline does not pretend they were read. The current version comparison is reliable only for revisions of the same publication URL/document identity. Linking a separately published amending instrument to its principal law remains a legal-review task.

**AI provider execution is not connected yet.** The prompt builder and output validator are ready for a configured model adapter, but this branch does not call an external model, generate legal conclusions, or activate tax settings. Human legal review remains mandatory.

The scheduled workflow installs Poppler, runs the extraction worker after source discovery, and commits public legal-source artifacts and proposal metadata. The production monitor must complete a successful scheduled run after merge before we claim continuous operation.
