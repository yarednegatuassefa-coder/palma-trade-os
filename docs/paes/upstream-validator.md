# PAES Validator Provenance

The validator in `scripts/paes/validate.mjs` is vendored from the central Home governance repository.

- **Upstream repository:** `yarednegatuassefa-coder/home`
- **Upstream commit:** `cc08a962a7dd6e77156cbd163d88ab4417e811dd`
- **Upstream path:** `scripts/paes/validate.mjs`
- **Upstream Git blob SHA:** `c23d1897942ce6bfc7bbd77520a14a2411d46503`
- **Home standard:** PAES-002, version 1.0.0

The CI workflow executes the vendored copy. It does not fetch from Home at runtime because Home repository visibility and cross-repository access must not be assumed.

When updating the validator:
1. Fetch the source from a specific reviewed Home commit.
2. Compare the upstream file and local vendored file.
3. Update this provenance record with the new commit and Git blob SHA.
4. Review validator changes and run its tests in Home before adopting the update here.
5. Verify the Palma profile check and the full Palma CI suite.

Do not silently drift the vendored validator from the recorded upstream source.
