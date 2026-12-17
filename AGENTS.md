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

## Scope and approvals

Use only guidance relevant to the task. Project-specific requirements take precedence over shared portfolio guidance. Skill availability does not authorize dependencies, paid services, external accounts, production access, data transfer, migrations, publication or deployment. Record verification evidence and unresolved risks in the project's existing durable records.


## Search & Answer Intelligence (PSAI)
- For PSAI work, start with docs/search-answer-intelligence/README.md and read its product specification, discovery interview, architecture and prototype acceptance record.
- Treat the specification and architecture as drafts until the owner resolves the discovery questions and approves the prototype.
- The prototype at prototypes/search-answer-intelligence/index.html is isolated, client-only and uses synthetic illustrative data. It has no live provider, analytics, CRM or production database connections.
- Do not add production routes, database migrations, external provider calls, paid services, client workspaces or automated publishing until the product boundary, initial ICP, geography, pilot property, platform scope and budget are explicitly approved.
- Reuse server-derived Palma principal/company authorization and database RLS if the module is approved for this application. Never trust a client-supplied company ID or expose service-role credentials.
- Preserve observation provenance. Distinguish brand mentions, recommendations, owned-site citations, third-party corroboration, traffic and conversions. Never combine them into an unexplained visibility score.
- Treat platform recommendation mechanisms as opaque. Label correlation and inference; do not claim access to hidden ranking weights or guarantee rankings, citations, leads or revenue.
- No anti-detect identity evasion, fake reviews, undisclosed paid placements, spam, doorway-page generation, provider-term circumvention or automated public actions.
