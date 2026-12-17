# PALMA Search & Answer Intelligence — Product Specification

**Version:** 0.1  
**Status:** Draft for owner interview and prototype review  
**Lifecycle:** PAES-001  
**Product owner:** To be confirmed  
**Last updated:** 2026-12-14

## 1. Product thesis

Businesses need to know not merely whether their websites receive search traffic, but whether people with commercially meaningful intent encounter, understand, trust and select them across search, local discovery and AI answer systems.

PALMA Search & Answer Intelligence (PSAI) turns repeatable search/answer observations into a traceable competitive intelligence and optimization workflow:

**Define buyer → identify commercial prompts → measure baseline → capture answers and sources → analyze competitor/source patterns → prioritize interventions → execute ethical improvements → rerun controlled observations → connect to qualified outcomes.**

The product reports evidence and uncertainty. It does not claim access to hidden ranking weights or guarantee that a specific intervention caused a change.

## 2. Target users and jobs

### Primary ICP hypothesis (not approved)
Small and mid-sized businesses and agencies serving businesses whose acquisition depends on search, recommendations, directories, local discovery or category comparisons.

Potential verticals: restaurants/hospitality, healthcare providers (with stricter factual, privacy and professional-claims controls), ecommerce, professional/local services and B2B suppliers.

### User roles
- **Workspace owner:** controls organization, properties, integrations, access and (future) billing.
- **Strategy lead:** defines ICP, market, prompt portfolio and objectives.
- **Analyst:** runs/records observations, extracts sources and validates evidence.
- **Operator:** manages optimization opportunities and experiments.
- **Client viewer (future):** sees approved reports and outcomes only.

### Jobs-to-be-done
1. Discover what high-intent buyers actually ask in a defined market.
2. Establish how often and how prominently a brand is mentioned, cited, recommended or omitted.
3. Identify competitors that repeatedly win the same buyer-intent moments.
4. Trace recommendation patterns to URLs, publishers, directories and entity associations.
5. Prioritize opportunities by commercial value, evidence strength, effort, cost and policy/reputation risk.
6. Run controlled interventions and measure subsequent changes.
7. Connect exposure to qualified leads and revenue without overstating attribution.

## 3. Scope

### MVP — baseline and intelligence workflow
- Organization/workspace and tracked property registry (manual entry initially).
- ICP profile: buyer roles, needs, geography, use case, budget/quality posture, buying triggers, disqualifiers and language.
- Prompt portfolio: query, intent, funnel stage, geography, language, platform, target persona, priority and rationale.
- Repeatable observation runs with platform/model, date/time, locale, prompt, run conditions and capture method.
- Answer capture: raw answer, normalized answer, brand mentions, recommendations, competitor names, rank/order, sentiment/stance, claims, follow-up questions and caveats.
- Citation/source extraction: exact URL, canonical URL when validated, domain, title, publisher, cited passage/context, source type and capture provenance.
- Manual capture/import first; provider adapters later.
- Competitor and source coverage analysis with transparent denominators.
- Opportunity register with evidence, rationale, expected impact range, confidence, effort, cost, policy risk and status.
- Optimization experiment register with hypothesis, baseline, intervention, dates, comparison set, confounders and outcome.
- Dashboard showing data completeness, sample size, platform/locale coverage, observed share of voice and recommendation rate with caveats.
- Exportable evidence-backed reports.

### Later phases
- Google Search Console integration, including Search generative AI reporting where authorized and available.
- Bing Webmaster Tools and Microsoft Clarity integrations where supported by official APIs/permissions.
- GA4 and server-log ingestion for referral/conversion measurement.
- LLM/search provider API adapters and controlled browser capture where terms and authorization permit.
- Scheduled runs, alerts, cohort comparisons and historical trends.
- Local pack/Maps observation and business profile diagnostics.
- Entity graph, knowledge panel/entity reconciliation and structured source relationships.
- Publisher opportunity workflows, outreach/PR tracking and earned-media management.
- Client portal, agency workspaces, subscription billing and white-label reporting after commercial validation.

## 4. Non-goals and prohibited claims

- No promise to rank #1, force citations, control recommendations or guarantee leads/revenue.
- No claim that a citation or mention alone proves a recommendation or customer exposure.
- No fabricated competitor metrics, query volumes, conversion data, citations or success stories.
- No hidden-weight reverse engineering presented as fact. Correlation and observed association must be labelled.
- No automated purchase of links, undisclosed paid placements, fake reviews, fake identities, spam, mass-generated doorway pages or policy evasion.
- No scraping behind authentication, circumventing rate limits/CAPTCHAs, violating provider terms or using anti-detect methods to evade platform controls.
- No storing patient/customer sensitive data or secrets in prompts, raw answer captures, external LLMs or analytics without an approved legal/security basis.
- No automated publication, outreach, purchases or website changes in MVP.

## 5. Core workflows and requirements

### WF-01 — Create a tracked property
Owner registers brand name, canonical website, business category, service area, location(s), languages, official profiles, products/services and evidence-backed attributes. Verification status is explicit: unverified, owner-confirmed or externally verified.

### WF-02 — Define ICP and intent
Create ICP profiles with buyer role/segment, geography, language, need, trigger, desired outcome, budget/price sensitivity, quality positioning, evaluation criteria, objections, disqualifiers, evidence/source and confidence.

### WF-03 — Build prompt portfolio
Create prompts from customer language and buying journeys. Each prompt has a stable ID, exact text, intent class (informational, comparative, local, transactional, navigational), funnel stage, persona, locale, platform, commercial value rationale, priority and active status. Avoid artificially multiplying near-duplicate prompts.

### WF-04 — Capture repeatable observations
Each run records exact prompt, platform/provider, model or product label when exposed, timestamp, locale, personalization state if known, capture method, raw response, source URLs, errors and operator. Repeated runs are retained individually. Store sample count and missing/failed runs.

### WF-05 — Analyze recommendations and citations
Separate and count:
- Brand mention without recommendation.
- Brand recommendation.
- Brand recommendation with explicit rationale.
- Direct citation/link to the tracked property.
- Third-party citation that mentions the brand.
- Competitor recommendation.
- Competitor citation.
- No relevant brand/competitor result.

A single answer may contain multiple entities and citations. Mention, recommendation, citation and linked-site citation are distinct observations.

### WF-06 — Source and opportunity intelligence
Extract exact cited URLs and source context. Classify source type (publisher, directory, review/community, official source, marketplace, competitor site, social/video, other). Validate topical relevance, editorial standards, audience evidence where available, commercial fit, cost and risk. Do not assume that a site sells placements or that a paid insertion is beneficial.

### WF-07 — Prioritize interventions
Use a transparent configurable model across commercial intent, citation/recommendation recurrence, competitor coverage gap, source quality/relevance, evidence confidence, cost/effort and editorial/policy/reputation risk. Show component values, weights, source evidence and uncertainty. Hard-block deceptive, illegal, unsafe or policy-violating tactics regardless of score.

### WF-08 — Run optimization experiments
Each experiment states a falsifiable hypothesis, target prompts/cohort, baseline period, intervention, control/comparison where feasible, dates, expected effect, cost, owner, confounders and stop conditions. Rerun the original prompt set under comparable conditions. Do not attribute causality where design cannot support it.

### WF-09 — Report business outcomes
Where approved analytics are connected, attribute sessions, engaged visits, enquiries, qualified leads and revenue using explicit attribution windows and rules. Keep direct referral evidence separate from modeled/assisted attribution. Server logs may supplement analytics but must be privacy-minimized and access-controlled.

## 6. Measurement definitions

Every ratio shows numerator, denominator, observation window, platform, locale and sample count.

- **Mention rate:** observations with brand mentioned / valid observations.
- **Recommendation rate:** observations with brand recommended / valid observations.
- **Citation rate:** observations with at least one citation to the tracked property / valid observations.
- **Third-party corroboration rate:** observations with a third-party source that explicitly references the brand / valid observations.
- **Recommendation share of voice (rSOV):** brand recommendation occurrences / all brand and competitor recommendation occurrences in the defined cohort. Also report unique-answer share to prevent multi-mention inflation.
- **Top recommendation rate:** valid observations where brand is in the defined top position(s) / valid observations.
- **Competitor overlap:** prompts where both target and competitor are recommended / prompts with a valid observation.
- **Qualified conversion rate:** qualified conversions / eligible sessions or leads, with attribution rule explicit.
- **Source recurrence:** observations citing a source / valid observations in the cohort.

Mention, citation, recommendation, traffic and conversion are different outcomes. Never combine them into one unlabeled "visibility score."

## 7. Data quality and experimental controls

- Preserve raw answer text and exact URLs with timestamp and capture provenance.
- Keep platform, model/product version, locale, device/context, personalization state and capture method where known.
- Normalize names and URLs without discarding originals.
- Deduplicate sources by canonical URL only when canonicalization is evidenced; retain redirects and original URL.
- Label missing metadata and failed runs.
- Do not pool different platforms, models, locales or materially different prompt cohorts without segmentation.
- Repeat observations over time; report uncertainty and sensitivity to small samples.
- Store manual coding and AI-assisted extraction separately, with reviewer status and correction history.
- Use synthetic data only in prototypes and demos.

## 8. Proposed architecture

- Next.js application within existing Palma Trade OS, initially behind existing authentication and company membership checks.
- Supabase/Postgres persistence with company-scoped RLS and server-derived identity.
- Domain services for prompt portfolios, observation runs, extraction, sources, opportunities, experiments and reporting.
- Provider adapters behind explicit interfaces; manual capture/import remains a first-class fallback.
- Scheduling and API integrations are later-phase capabilities and require provider terms, credentials, cost limits and operational ownership.
- No service-role key in browser code. No client-supplied company ID as authorization.
- No production schema changes until schema baseline, RLS design, migration, rollback and staging verification are reviewed.

## 9. Non-functional requirements

- Tenant/company isolation verified by negative tests.
- Role-based access and audit trail for imports, edits, exports and integrations.
- Privacy minimization, retention controls and deletion/export process.
- Low-bandwidth responsive UI; accessible keyboard and screen-reader semantics.
- Explicit freshness, provenance, coverage and error states.
- Cost ceilings and per-run budgets before automated provider calls.
- Idempotent ingestion and duplicate handling.
- Observability without logging secrets or sensitive customer data.
- Data export and recoverable backups.
- Provider-specific rate limits and terms respected.

## 10. MVP acceptance criteria

1. Owner can register a tracked property with verification state and evidence.
2. Strategy lead can define an ICP with assumptions and confidence.
3. Analyst can create, tag, filter and version a prompt set.
4. Analyst can create an observation batch and record each answer manually or through validated import.
5. Every answer stores source URLs, run context and provenance.
6. Brand mentions, recommendations, citations and competitors are represented separately.
7. Dashboard ratios reproduce from stored observations and display numerator/denominator/sample size.
8. Sources and opportunities link back to exact observations and cited context.
9. An experiment records baseline, intervention, target cohort and rerun results.
10. Reports distinguish observed evidence, derived metrics and inferred explanations.
11. Unauthorized company access is denied by server authorization and database RLS.
12. No external provider calls, production website modifications, paid placements or public publishing occur without explicit approval.

## 11. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Non-deterministic answers | Repeated observations, cohorts, uncertainty and version metadata |
| Platform UI/API changes | Adapter isolation, schema versioning, manual capture fallback |
| False causality | Controlled experiments where feasible; confounder disclosure |
| Bad or biased prompt set | ICP evidence, prompt review and periodic pruning |
| Spam/paid-placement temptation | Editorial quality and policy risk gates |
| Sensitive data leakage | Data minimization, synthetic test fixtures and provider review |
| Cost escalation | Manual MVP, budgets, sampling and explicit provider approval |
| Vanity metrics | Link to qualified leads and commercial outcomes |
| False claims about competitors | Source provenance, confidence labels and human review |

## 12. Open owner decisions

See discovery-interview.md. Do not finalize production architecture or integrations until the product boundary, first ICP, pilot property, geography and operating model are confirmed.
