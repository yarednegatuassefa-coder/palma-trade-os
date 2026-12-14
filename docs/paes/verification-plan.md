# PAES Verification Plan — Palma Trade OS

**Status:** CI inventory; individual runs are the execution evidence.

## Existing automated verification

The authoritative workflow is `.github/workflows/ci.yml`.

| Check | Command or mechanism | Evidence boundary |
|---|---|---|
| Lint | `npm run lint` | Static lint findings for the checked commit |
| Type checking | `npm run typecheck` | TypeScript diagnostics for the checked commit |
| Application tests | `npm test` | Configured unit/integration test suite |
| Application build | `npm run build` | Next.js production build |
| Corporate site build | `npm run build --prefix corporate-site` | Corporate-site production build |
| Finance invariants | Disposable PostgreSQL fixtures and SQL assertions | Finance ledger and immutability invariants |
| Governance invariants | Disposable PostgreSQL fixtures and SQL assertions | Append-only audit and inventory controls |
| Production-baseline reconstruction | PostgreSQL 17 replay and smoke checks | Reconstructed schema and two-tenant RLS assertions |
| Permission/procurement race tests | Dedicated shell scripts and concurrent PostgreSQL sessions | Selected concurrency, revocation and rollback invariants |
| PAES profile | Home-pinned validator | Profile structure, known IDs, artifact presence and exception validity |

## Required evidence discipline

- Report the exact commit SHA and workflow run URL.
- Distinguish skipped, queued, cancelled, failed and successful jobs.
- Never convert a workflow's existence into a claim that it passed.
- A passing unit test does not establish production readiness.
- Production database changes still require independent migration review, backup/rollback planning, staging validation and explicit release authorization.
- High-risk changes require a change-specific security, privacy, data migration and authorization review where applicable; the repository-wide profile check does not perform those reviews.
