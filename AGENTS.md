# PALMA ERP / Operating System — Agent Entry Instructions

## Project authority and priorities

- Read `README.md` and the relevant project specifications before making changes. The Palma Group Operating System blueprint and the repository's current implementation are authoritative.
- PALMA ERP remains the immediate engineering priority. Preserve the distinction between implemented functionality, tested capability, planned modules and future PALMA OS architecture.
- Do not fabricate commercial evidence, supplier/retailer records, prices, transactions, approvals, financial data, integrations or operational status.
- Preserve authentication, tenant isolation, server-side authorization, database RLS, auditability and human approval boundaries. Never expose secrets or service-role credentials.
- Do not run production migrations, import real data, change purchasing authority, access production data, publish or deploy without explicit authorization.

## Shared portfolio guidance

Home is the portfolio coordination repository, not a source-code monorepo:
- [Home repository](https://github.com/yarednegatuassefa-coder/home)
- [Home agent instructions](https://github.com/yarednegatuassefa-coder/home/blob/main/AGENTS.md)
- [Shared skill catalog](https://github.com/yarednegatuassefa-coder/home/blob/main/skills/README.md)

For explicitly requested C++ video, procedural 3D or cinematic production, follow [the PALMA C++ 3D Styles integration guide](docs/cpp-3d-styles-integration.md). Read the upstream [630-style repository](https://github.com/petergpt/cpp-3d-styles), especially its `AGENTS.md` and `skills/code-to-video-cpp/SKILL.md`, plus the portfolio [C++ visual production standard](https://github.com/yarednegatuassefa-coder/home/blob/feat/portfolio-cpp-visual-engine-standard/standards/portfolio-code-driven-visual-production.md).

The 630-style library is for requested videos and moving scenes—not a default renderer for ERP screens, dashboards, icons, logos or routine web visuals. Keep rendering offline/build-time, use synthetic data, and never imply unfinished ERP/OS capabilities are live.

## Agent security

- Follow the Home Portfolio Agent Security Standard for any agent/tool execution that can reach company data or business operations.
- Reuse the existing server-side membership, grant snapshot and permission policy layers. Never trust model-supplied identity, company, grants or approvals.
- Bind consequential actions to canonical action digests, observed resource/policy versions, durable idempotency records, exact human approvals and trusted verification evidence. Reconcile uncertain outcomes before retrying.
- Helpers in `src/lib/agent-security/` are primitives, not authorization by themselves. They do not authorize production execution until integrated with trusted server handlers, durable storage, RLS, concurrency tests and domain-specific approvals.

## Portfolio Tech Credit
Apply the portfolio [Tech Credit Standard](https://github.com/yarednegatuassefa-coder/home/blob/main/standards/tech-credit.md) and maintain this project's [Tech Credit register](docs/tech-credit-register.md) for material deferrals. Never defer tenant isolation, authorization, auditability, procurement/inventory/accounting correctness, regulatory obligations or human approval boundaries. Defer optional advanced intelligence and speculative modules only when the cost of waiting is lower than the expected benefit of future model/tool capability.

## Scope and approvals

Use only guidance relevant to the task. Project-specific requirements take precedence over shared portfolio guidance. Skill availability does not authorize dependencies, paid services, external accounts, production access, data transfer, migrations, publication or deployment. Record verification evidence and unresolved risks in the project's existing durable records.


## Portfolio agentic engineering lifecycle
- Follow [PAES-001 — Portfolio Agentic Engineering Lifecycle](https://github.com/yarednegatuassefa-coder/home/blob/main/standards/agentic-engineering-lifecycle.md) for substantial new products, major features, redesigns and cross-cutting changes.
- Use the shared templates for project specifications, prototype acceptance, bounded engineering milestones and release readiness: [Home templates](https://github.com/yarednegatuassefa-coder/home/tree/main/templates).
- Preserve this repository's domain-specific instructions and production safeguards. PAES-001 supplements them; it does not authorize production access, migrations, merge or deployment.
