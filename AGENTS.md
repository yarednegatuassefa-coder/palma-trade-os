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
## Measurable portfolio compliance
- Home is the authoritative source for PAES standards, schemas and validator: https://github.com/yarednegatuassefa-coder/home
- Keep application source, tests, migrations and deployment configuration in this repository. Do not copy application source into Home.
- Maintain `.palma/paes.json` as this repository's machine-readable compliance declaration.
- The `PAES compliance profile` CI job runs the vendored validator in `scripts/paes/validate.mjs`. Its immutable Home source commit and Git blob SHA are recorded in `docs/paes/upstream-validator.md`; review any update as a supply-chain and governance change.
- A passing profile validator proves only declared structure and artifact presence. It does not prove document quality, security/privacy review completion, test execution, human approval or release readiness.
- For high-risk changes, follow `docs/paes/review-policy.md` and record change-specific review evidence. Never infer production authorization from CI or PR merge.
