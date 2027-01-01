# PALMA-FIN-001 — Journal posting integrity pilot

## Purpose

Establish a reproducible, synthetic-data benchmark task around the existing PostgreSQL journal-posting boundary. The pilot targets database-enforced invariants, not a new production posting implementation.

## Pinned starting point

- Base commit: `624ef63ff37e2ed087c6e8290687da3f7b3b6ec0`
- Task manifest: `docs/software-factory/palma-fin-001-task.json`
- Agent-visible scope: `tests/postgres/finance-invariants.sql` only
- Environment: Node 22 tooling and disposable PostgreSQL 17 CI service
- Data: synthetic company, users, accounts, journals and periods
- Network: disabled for the benchmark task
- Production migrations, application code, CI permissions and deployed databases are out of scope.

## Acceptance invariants

The disposable PostgreSQL integration suite must establish:

1. An unbalanced journal cannot transition to `posted`.
2. A balanced journal can transition from `draft` to `posted`.
3. A posted journal cannot be posted again.
4. A posted journal header cannot be mutated.
5. Posted journal lines cannot be mutated.
6. The caller cannot spoof `posted_by` with another user's identity.
7. A journal dated in a closed accounting period cannot be posted.

The suite uses the existing finance-core migration and fixture. It does not create a new production schema or modify live financial records.

## Pilot stages and evidence

| Stage | Status | Evidence required |
|---|---|---|
| Business task definition | Prepared | Validated task manifest |
| Research | Not run | Separate architecture/risk report |
| Implementation | Reference test patch prepared | PR diff limited to declared scope |
| Independent QA | Pending CI | Disposable PostgreSQL job passes on the candidate commit |
| Evidence challenge | Pending | Reviewer verifies the SQL assertions actually fail when the corresponding guard is removed or bypassed |
| Historical replay | Pending | Pinned prior regression cases executed against base and candidate |
| Self-improvement comparison | Not run | Proposal compared with an unchanged baseline and identical evaluator |
| Promotion | Not authorized | Human merge and release approval |

## Important benchmark limitation

This PR prepares the task contract and strengthens the visible database integration suite. It does **not** establish a valid agent benchmark score: a separate evaluator, hidden acceptance suite, isolated agent runner, independent reviewer execution and base-versus-reference replay have not yet been demonstrated.

Do not report agent success, benchmark validity, reduced supervision, runtime/cost improvement or factory completion until those measurements exist. A green repository CI run is evidence that the repository checks passed; it is not proof that the complete software factory operated.

## Safety boundary

No production posting, production database mutation, migration, deployment, merge, agent credential or financial approval authority is granted by this pilot. AI workers may inspect and propose changes only. Human reviewers retain merge and release authority.
