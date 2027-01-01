# Initial Research Constraint and Baseline Protocol

**Status:** Architecture inspected; commercial baseline not measured. This is a protocol, not a claim of operational results.

## Architecture observed
- Next.js 15 / React 19 with Supabase SSR authentication and PostgreSQL RLS.
- Company-scoped commercial fieldwork, supplier quotation evidence, procurement and read-only accounting.
- Procurement v2 / receiving / payables remain feature-flagged and blocked by documented production-schema and release gates.
- Repository documentation says fieldwork registers are intentionally empty; no retailer, supplier, price, route, sale or demand evidence has been fabricated.

## First constraint hypothesis
Verified commercial evidence for the initial SKU pilot is the first constraint to test. Current target hypotheses are laundry detergent powder and dishwashing liquid. The question is whether retailer demand, supplier terms and transport costs can be verified well enough to calculate defensible landed cost and contribution per saleable unit.

This is a commercial evidence constraint, not a claim that the ERP is the bottleneck.

## Baseline experiment
**Experiment:** Establish an evidence-complete commercial packet for each pilot SKU.

**Primary metric:** Complete evidence-packet rate = pilot SKUs with all required current evidence / total pilot SKUs.

A packet requires dated retailer evidence distinguishing stated interest from observed purchases; comparable current supplier quotations with MOQ, lead time, currency and source; comparable transport quotations with actual origin, destination, load and handling assumptions; deterministic landed-cost and contribution calculation; and founder review.

**Baseline:** Not measured. Source documentation says registers are empty; no live commercial records were accessed.

## Research/evaluation loop
AI researches public market and supplier context, generates competing hypotheses and drafts checklists. Human operators gather primary evidence and approve outreach. Deterministic code validates required fields, quote freshness, units, ETB arithmetic and provenance. Evaluate using observed purchases, quote comparability, landed cost and contribution—not model confidence. Founder retains commercial authority.

## First next action
Run an owner-approved fieldwork baseline for the pilot SKUs and record evidence-packet completeness. Do not activate procurement v2 or apply production migrations as part of this experiment.

## Guardrails
Use authorized company records and approved aggregates only. Preserve tenant isolation, ETB precision, procurement controls and founder approval. Keep personal, banking and identity data out of external agents.
