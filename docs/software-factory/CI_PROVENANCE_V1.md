# CI Provenance v1

The `verify` job writes `artifacts/software-factory/ci-provenance.json` and a GitHub Actions step summary after the application and corporate-site build steps have been attempted.

The record binds the checked-out commit SHA to the repository, ref, workflow, event, run ID, run attempt, and final `verify` job status. The JSON is uploaded as a GitHub Actions artifact with a 30-day retention period.

## Run locally

```sh
node --test scripts/software-factory/write-ci-provenance.test.mjs
```

The writer requires explicit GitHub Actions environment metadata. It does not read arbitrary environment variables into the artifact, and its output shape is an allowlist. Do not add tokens, secrets, customer identifiers, patient data, payment details, or application payloads.

## Limitations

- The status is the `verify` job status, not a claim that every workflow job passed.
- PostgreSQL integration jobs have their own check results and remain independently visible in the workflow run.
- Vercel deployment status remains sourced from Vercel's commit-linked deployment checks; this artifact does not assert that a deployment occurred or succeeded.
- GitHub artifact retention is 30 days. This is build evidence, not a permanent audit ledger.
