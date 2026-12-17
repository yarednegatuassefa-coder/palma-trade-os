# PAES Review Policy — Palma Trade OS

## Review principle

Changes are reviewed according to their actual impact, not merely their file count or agent-generated risk label. The accountable human owner retains approval authority for consequential changes.

## High-risk change classes

Treat changes affecting any of the following as high risk:
- Authentication, identity, session handling, authorization, role/permission registries or tenant isolation.
- Financial calculations, accounting entries, purchasing limits, payment execution or inventory valuation.
- Production schema, migrations, destructive data operations, imports or retention.
- Personal, financial, clinical or other sensitive data.
- External integrations, public publication, production deployment or irreversible side effects.

## Required review record

For a high-risk change, the pull request or linked durable decision record must state:
1. affected workflows, tenants, data classes and trust boundaries;
2. threat/abuse cases and authorization checks;
3. migration, rollback and recovery implications, where applicable;
4. tests and exact verification results;
5. unresolved risks and compensating controls;
6. named human approver and explicit approval evidence.

## Agent boundaries

Agents may prepare changes, run authorized tests and summarize evidence. They may not self-approve a high-risk change, expand their own permissions, approve production migrations, or treat a passing CI run as human authorization.

## Review status

This policy defines required review behaviour. It does not constitute a completed security, privacy, legal or architecture review of the application.
