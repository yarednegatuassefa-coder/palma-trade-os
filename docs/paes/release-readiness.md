# PAES Release Readiness — Palma Trade OS

**Status:** Gate definition only; no release is certified by this document.

A release candidate is ready only when all applicable gates have evidence for the exact candidate commit.

## Mandatory gates

- [ ] Product scope and acceptance criteria are approved.
- [ ] Risk tier and affected data, tenants, permissions and external side effects are identified.
- [ ] Required CI checks have completed successfully.
- [ ] Security and privacy review findings are resolved or explicitly accepted by an authorized owner.
- [ ] Database changes have reviewed migration SQL, production-schema compatibility evidence, backup/restore and rollback plan.
- [ ] Tenant isolation and server-side authorization tests cover affected workflows.
- [ ] Operational monitoring, failure handling and recovery are documented.
- [ ] Human release approval is recorded.
- [ ] Deployed commit and post-deployment verification are reconciled.

## Prohibited inference

A green build, merged pull request, successful preview deployment or passing profile validator does not by itself authorize production migration, data import, financial operation, publication or deployment.

## Current adoption status

This file defines the release gate. It is not a completed release checklist and does not attest that any current release has passed these gates.
