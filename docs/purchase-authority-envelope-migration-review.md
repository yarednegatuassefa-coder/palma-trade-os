# Purchase authority envelope migration review

**Migration:** `20261209090000_palma_purchase_authority_envelopes_v1.sql`  
**Status:** proposed code on a feature branch; not applied to any database.

## Intended control

The migration replaces the supplier-month ETB 2,000 proxy with a Founder A-issued, purpose-bound authority envelope. Each envelope records a company, purpose, scope, ETB ceiling, validity window, approval reference and evidence reference. Its commercial terms are immutable after issue; Founder A may revoke it, but cannot erase it.

Purchase requests and purchase orders carry the same envelope ID. Founder B's approved purchase orders aggregate against the envelope ceiling across suppliers and separate requests. Cancelled orders remain in the aggregate because the query does not exclude cancelled status. A transaction above ETB 2,000 requires a higher-ceiling envelope issued by Founder A. The separate ETB 10,000 monthly Founder B cap remains enforced using the Addis Ababa calendar month and a transaction advisory lock.

The migration does not change Founder B's monthly cap and does not allow Founder B to issue or amend envelopes.

## Review findings and required tests

Before merge, validate in a disposable Supabase/Postgres project:

1. Fresh application of the migration against the exact current schema.
2. Existing trigger replacement and all status transitions.
3. Founder A can issue an envelope; Founder B cannot issue, amend or revoke one.
4. Founder B cannot submit a request without an active envelope.
5. Envelope company, validity, currency, ceiling and evidence fields are enforced.
6. Separate requests, POs and suppliers sharing one envelope aggregate to the same ceiling.
7. Cancelled approved POs remain in envelope and monthly totals.
8. Concurrent approvals against one envelope serialize on the envelope row.
9. Concurrent monthly approvals serialize on the company/user/month advisory lock.
10. ETB 2,000 transaction and ETB 10,000 month boundaries, including one cent above.
11. Founder A can approve a higher-value order before commitment; Founder B cannot self-approve.
12. Revocation blocks new approvals but does not erase existing commitments.
13. Cross-company envelope references fail.
14. Finance/operations cannot approve POs merely because they can prepare them.
15. Existing historical POs with null envelope remain readable and immutable as before.\n16. Founder A's current DELETE policy cannot erase any submitted, approved, received or cancelled PO; only an unsubmitted draft can be deleted.

## Important implementation note

The existing one-PO-per-request unique index remains intact. The design supports multiple requests under one envelope; it does not require multiple POs per request.

## Release restrictions

- No production SQL has been run.
- Do not merge until the test matrix passes and a reviewer inspects the SQL.
- Do not apply to production without explicit production-migration approval and a verified restore point.
- UI write paths are not included in this migration and must not be advertised as operational.
