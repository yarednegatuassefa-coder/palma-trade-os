# Software Factory Instrumentation v1

## Scope

This increment establishes a machine-checkable experiment record and commit-linked CI provenance. It does not collect application telemetry, inspect customer activity, call an LLM, or connect a paid analytics provider.

## Record and validation

- Schema: `schemas/software-factory-experiment-v1.schema.json`
- Example template: `docs/software-factory/experiment-record.example.json`
- Validator: `scripts/software-factory/validate-experiment-ledger.mjs`
- Tests: `scripts/software-factory/validate-experiment-ledger.test.mjs`

Run the test suite:

```sh
npm run test:software-factory
```

Validate a completed record:

```sh
node scripts/software-factory/validate-experiment-ledger.mjs path/to/record.json
```

The example JSON is an unfilled template, not a valid completed record. Before validation, replace its null commit SHA with the exact 40-character commit SHA and fill all run-specific evidence. The dependency-free validator enforces the v1 required sections, enumerated control values, commit provenance, evidence requirements, budget/cost fields, and secret/PII rejection patterns. It rejects unknown fields. It is not a complete general-purpose JSON Schema implementation; consumers requiring full schema semantics should use a standards-compliant JSON Schema validator.

## Evidence and measurement rules

- Classify each baseline as `observed`, `derived`, or `unavailable`. An unavailable baseline must have a null value; do not fabricate one.
- Use null when cost or a budget ceiling is unavailable. Do not substitute estimates for missing provider or invoice data.
- Every actual cost must identify amount, currency, provider, model (or null if not applicable), billing window, and evidence method.
- A completed experiment outcome requires at least one evidence link. NOT RUN records may have none.
- Preserve unsuccessful, inconclusive, and not-run experiments.
- Record the source and measurement window for every baseline.
- Use synthetic or public data for initial tests. The validator rejects common credential formats, email addresses, and sensitive field names; this is a guardrail, not a substitute for data governance or human review.

## CI provenance

The `verify` job writes an allowlisted JSON record linking repository, commit SHA, ref, workflow, event, run ID, run attempt, and verify-job status. It uploads the artifact with 30-day retention. It does not capture environment variables wholesale, secret values, application payloads, or customer telemetry.

The verify-job status is not the overall workflow conclusion: PostgreSQL integration jobs remain separate checks. Vercel deployment status remains sourced from Vercel's commit-linked checks; this artifact does not assert that deployment occurred or succeeded. CI duration, queue time, PR lead time, review latency, escaped defects, rollback counts, and product outcomes remain unavailable until reliable source definitions and records are implemented.

## Boundaries

This is a documentation, validation, and CI-evidence layer only. It grants no repository, database, production, deployment, financial, procurement, or legal authority. It does not change PALMA's human approval requirements.
