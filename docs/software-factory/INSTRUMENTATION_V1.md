# Software Factory Instrumentation v1

## Scope

This increment establishes a machine-checkable experiment record. It does not collect application telemetry, inspect customer activity, call an LLM, or connect a paid analytics provider.

## Record and validation

- Schema: `schemas/software-factory-experiment-v1.schema.json`
- Example: `docs/software-factory/experiment-record.example.json`
- Validator: `scripts/software-factory/validate-experiment-ledger.mjs`
- Tests: `scripts/software-factory/validate-experiment-ledger.test.mjs`

Run the test suite:

```sh
npm run test:software-factory
```

Validate a record:

```sh
node scripts/software-factory/validate-experiment-ledger.mjs path/to/record.json
```

The JSON Schema is the interchange contract. The dependency-free command-line validator enforces the v1 required sections, enumerated control values, commit provenance format, and cost-evidence rules. It is not a complete general-purpose JSON Schema implementation; consumers requiring full schema semantics should use a standards-compliant JSON Schema validator.

## Evidence rules

- Use `null` when a measurement or cost is unavailable. Do not substitute estimates for missing provider or invoice data.
- Actual cost must identify its amount, currency, provider, billing window, and evidence method.
- Preserve unsuccessful, inconclusive, and not-run experiments.
- Record the source and measurement window for every baseline.
- Keep commit SHA and pull-request references tied to the exact experiment.
- Use synthetic or public data for initial tests. Do not put patient data, customer transcripts, payment details, credentials, access tokens, or secrets in records or evidence links.

## Boundaries

This is a documentation and validation layer only. It grants no repository, database, production, deployment, financial, procurement, or legal authority. It does not change PALMA's human approval requirements.
