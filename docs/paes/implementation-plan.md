# PAES Adoption — Palma Trade OS

**Status:** Adoption baseline; not a production release approval  
**Standard:** PAES-001 / PAES-002, version 1.0.0  
**Risk tier:** High

## Objective

Make portfolio engineering requirements measurable in this application repository while preserving Home as the central standards authority and keeping all application source code here.

## Adoption sequence

1. Declare project identity, owner and risk tier in `.palma/paes.json`.
2. Map existing discovery, product specification, verification and release records to PAES control IDs.
3. Add a CI job that downloads the Home validator from an immutable merged commit and validates this repository's profile.
4. Keep application-specific lint, typecheck, unit/integration tests and production build in the existing CI workflow.
5. Record verification evidence against the exact pull-request commit.
6. Introduce feature-level evidence records for high-risk changes before production migrations, authorization changes, financial state transitions or tenant-boundary changes.
7. Audit the first adoption manually, correct false positives and only then extend the same pattern to other application repositories.

## Scope boundaries

- No application source code is moved to Home.
- No production database, migration, data import, environment variable or deployment is changed by this adoption.
- No new external service or paid dependency is introduced.
- The validator is vendored from Home merge commit `cc08a962a7dd6e77156cbd163d88ab4417e811dd`; its upstream Git blob SHA and update procedure are recorded in `docs/paes/upstream-validator.md`. Do not change the vendored copy without reviewing the upstream validator change.
- A passing profile check means structural declarations and artifact references passed. It is not a product quality, security, privacy or release certification.

## Rollout gates

- CI can fetch the immutable validator and run it on pull requests.
- Missing required artifacts and invalid exceptions fail the check.
- Existing application CI remains intact.
- Human review confirms that profile declarations accurately describe the repository.
