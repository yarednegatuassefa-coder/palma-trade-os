# PSAI — Proposed Architecture and Evidence Model

**Status:** Draft architecture; no production schema or integrations approved.

## 1. Placement

Initial proposal: implement as a bounded intelligence module in the existing Palma Trade OS application, reusing authentication, server-derived company principal, navigation and design system. Keep domain code and tables isolated under a dedicated PSAI namespace. This is a proposal, not a decision that PSAI is ERP functionality.

If discovery confirms an independent SaaS product or separate commercial tenant model, reassess repository and deployment boundaries before schema work.

## 2. Bounded contexts

1. Workspace & properties: tracked brands, domains, locations, business categories, verification evidence.
2. Market & ICP: buyer profiles, markets, segments, positioning and evidence.
3. Prompt portfolio: exact prompts, intent, persona, locale, platform, priority, version and lifecycle.
4. Observation capture: run batches, individual attempts, raw answer, capture metadata, errors and provenance.
5. Entity extraction: brand/competitor mentions, recommendation stance, order, cited claims and reviewer corrections.
6. Source intelligence: citations, URLs, domains, publisher/source classification, cited context and source quality evidence.
7. Opportunity management: source/content/entity gaps, priority model, cost/effort/risk and approval status.
8. Experiment management: hypothesis, intervention, baseline cohort, treatment cohort, rerun and result.
9. Outcome attribution: sessions, enquiries, qualified leads and revenue evidence with explicit attribution model.
10. Reporting & governance: metric definitions, exports, access, audit, retention, integration health and cost.

## 3. Initial relational model (conceptual)

Every tenant-owned row carries company_id and is protected by RLS. Authorization derives from the signed-in principal and active membership, never from a client-supplied company ID alone.

Candidate tables:
- psai_properties
- psai_property_domains
- psai_property_locations
- psai_icp_profiles
- psai_icp_evidence
- psai_prompt_sets
- psai_prompts
- psai_prompt_versions
- psai_observation_batches
- psai_observations
- psai_observation_entities
- psai_observation_citations
- psai_sources
- psai_source_assessments
- psai_opportunities
- psai_experiments
- psai_experiment_observations
- psai_outcome_events
- psai_integrations
- psai_audit_events

This is a candidate model. Normalize after prototype and domain review. Avoid a generic entity-graph engine until real relationship requirements are demonstrated.

## 4. Evidence and provenance contract

Every observation should preserve:
- Workspace/company ID.
- Property and prompt/version IDs.
- Platform, provider and exposed model/product label.
- Timestamp and timezone.
- Locale, language, location and device/context when known.
- Account/personalization state when known; unknown is not assumed neutral.
- Capture method: manual, provider API, authorized browser capture, analytics import.
- Exact prompt and raw response (subject to retention and privacy rules).
- Extracted brands, recommendation stance/order, claims and follow-up questions.
- Exact citation URL, displayed title/snippet and source context.
- Parser/extractor version, reviewer and correction history.
- Run status, error and missing metadata.

Raw observations are immutable or versioned with append-only correction records. Derived classifications can be reprocessed without overwriting source evidence.

## 5. Provider adapters

Define provider-neutral interfaces only after v1 capture requirements are stable:
- AnswerCaptureProvider: prompt submission, answer retrieval, source metadata, limits and provider version.
- SearchPerformanceProvider: Search Console, Bing Webmaster and supported search reporting.
- WebAnalyticsProvider: GA4, server log export or privacy-approved analytics.
- LocalDiscoveryProvider: official business profile/local search data where accessible.
- PublisherResearchProvider: manually verified source data and approved APIs.

Each adapter declares authorization model, official endpoint/terms, scopes, cost, rate limits, geographic coverage, data retention, error semantics and evidence quality. API access is not assumed because a dashboard exists.

Google Search Console's Search Analytics API has a generative-AI scope for supported Search generative AI performance data, including clicks, impressions and CTR. It does not expose individual AI answers, all prompts, recommendation lists or Gemini-app activity. Treat it as one measurement input, not cross-platform AEO ground truth. See Google's December 2026 API announcement: https://developers.google.com/search/blog/2026/12/search-console-api-ai-platforms

## 6. Metrics

Do not create a single black-box AEO score. Provide independently defined measures: mention rate, recommendation rate, direct website citation rate, third-party brand corroboration, recommendation share of voice, top recommendation frequency, competitor overlap, citation/source recurrence and qualified AI-referred sessions/conversions.

Every metric includes numerator, denominator, valid sample count, timeframe, platform, locale, prompt cohort and caveat. Report observation-level and unique-prompt-level views.

## 7. Scoring and prioritization

Opportunity scores are decision aids, not facts. Store every input and source, formula/weight version, confidence, expected impact range, effort/cost assumptions, editorial/policy/legal/reputation risk and reviewer/decision history.

Hard policy/safety blockers override any score. Paid placement ROI must include cost, probability of editorial acceptance, expected qualified exposure, durability and risk; never assume a purchased link produces ranking gains.

## 8. Security and operations

- Reuse Palma's server-side principal and company authorization helpers.
- Enforce RLS on every PSAI table and test cross-company reads/writes.
- No service-role key in browser code.
- Limit raw response capture and redact personal/sensitive data.
- Require owner-approved integration scopes and explicit connection status.
- Rate-limit imports and provider calls; cap run budgets.
- No production external actions in the first milestone.
- Schema changes require reviewed migration, baseline reconciliation, staging test, backup/rollback and release authorization.

## 9. Initial implementation sequence

1. Discovery interview and specification approval.
2. Prototype review and workflow acceptance.
3. Domain model / RLS threat model and schema review.
4. Manual-only vertical slice: property → ICP → prompt set → observation batch → source extraction → evidence dashboard.
5. Opportunity and experiment workflow.
6. Search Console and analytics integrations after explicit account authorization.
7. Provider API capture and scheduling after terms, cost and quality review.
8. Client workspace and commercial packaging after pilot evidence.
