# PALMA Agent-Native and Model-Independent Architecture

**Status:** Governing architecture contract; implementation is incremental and evidence-gated.  
**Applies to:** PALMA OS and every PALMA-owned business application.  
**Core rule:** PALMA is model-independent, agent-native and transaction-authoritative.

## 1. Strategic thesis

PALMA must not compete on the volume of screens, CRUD forms or AI features it can produce. Those are increasingly inexpensive to reproduce. PALMA's durable value must come from being embedded in the operation of an organisation: its identity, authority, policies, workflows, transactions, institutional records, integrations and accountability.

PALMA does not need to own or train the strongest general-purpose model. It must remain useful when models, providers, agent frameworks and user interfaces change.

## 2. Three non-negotiable properties

### Model-independent
- Treat model providers as replaceable dependencies, not architectural foundations.
- Put model access behind provider adapters and a stable internal interface.
- Keep prompts, tool definitions, evaluations and policy versions under PALMA's control.
- Support multiple providers and, where justified, local or self-hosted models.
- Never make business data, workflow state or authorization depend on one provider's proprietary memory or agent runtime.
- Provide deterministic non-AI paths for critical business transactions.

### Agent-native
- Every material business capability should expose a documented machine interface as well as an appropriate human interface.
- Publish versioned tool contracts with typed inputs, outputs, errors, permissions and idempotency semantics.
- Support agent discovery, scoped credentials, tool invocation, asynchronous jobs and status retrieval.
- Return structured results with source references and execution identifiers.
- Treat all model and agent output as untrusted input; validate it at the same boundary as human/API input.
- Agents must operate through the same domain services and controls as human users, never by direct database access.

### Transaction-authoritative
- PALMA is the authoritative system of record for transactions committed within PALMA.
- Domain services enforce invariants and own state transitions.
- The server derives tenant, identity and authority context; clients and agents cannot self-assert them.
- Consequential actions require policy evaluation and, according to risk, independent human approval.
- Financial posting, payment execution, payroll release, tax filing, legal commitments and permission changes remain protected actions.
- Committed outcomes produce traceable records, audit evidence and reconciliation paths.

## 3. Agent execution architecture

1. **Agent client:** A human-directed agent, PALMA agent or third-party agent proposes an action.
2. **PALMA Connect:** Authenticates the caller, validates the versioned tool contract, applies rate limits and records the request.
3. **PALMA Core:** Resolves the principal, tenant, active membership, role and effective permissions server-side.
4. **PALMA Governance:** Evaluates policy, risk tier, segregation of duties, delegated authority, budget and approval requirements.
5. **PALMA Workflow:** Routes approvals and manages asynchronous state transitions, retries, timeouts and escalations.
6. **Domain application:** ERP, Finance, Commerce or People executes the authorised command through its own application service and invariants.
7. **PALMA Documents:** Supplies authorised evidence and preserves generated records where required.
8. **PALMA Governance and Connect:** Record the outcome, policy version, actor, tool/model version, correlation ID and reconciliation status; return a structured response.

An agent may prepare a requisition or payment proposal. It may not approve its own proposal or bypass the configured approval chain. A tool endpoint is not permission to execute every action represented by that tool.

## 4. Canonical tool contract

Every agent-facing command must define:
- Stable tool name and semantic version.
- Owning PALMA division and domain service.
- Input and output schemas with strict validation.
- Required scopes and resource-level authorization.
- Tenant and legal-entity resolution rules.
- Risk classification and approval requirements.
- Idempotency key and duplicate-request behaviour.
- Concurrency and stale-state handling.
- Timeout, retry and asynchronous completion behaviour.
- Error taxonomy and safe retry guidance.
- Audit fields, correlation identifiers and source evidence.
- Deprecation and compatibility policy.

Read operations and write commands must be distinguishable. Prefer narrow business commands such as `create_purchase_requisition` or `submit_invoice_for_review` over unrestricted generic database or SQL tools.

## 5. Risk tiers and human control

- **Tier 0 — Read:** Retrieve authorised records and summaries. No state change.
- **Tier 1 — Draft:** Create non-binding drafts, classifications or recommendations. Human review before commitment.
- **Tier 2 — Reversible operational action:** Execute low-risk, reversible actions only within explicit policy limits; record the action and provide rollback or compensation.
- **Tier 3 — Consequential commitment:** Purchasing commitments, journal posting, payments, payroll release, tax submissions, legal commitments and access-control changes require designated human approval and segregation of duties.
- **Prohibited:** Self-granting permissions, bypassing approval, concealing audit evidence, cross-tenant access, or changing policy to authorise the agent's own action.

Risk tier is assigned by PALMA policy, not by the model or caller. Human approval must bind to the exact action payload and version; material changes invalidate prior approval.

## 6. Data, evidence and institutional memory

- Keep authoritative facts in their owning domain; do not create an ungoverned AI shadow database.
- Preserve provenance, source references, timestamps, tenant scope and data freshness.
- Separate source records, derived features, embeddings, model context and generated summaries.
- Enforce the source record's access policy when retrieving chunks, vectors or summaries.
- Support correction, retention, deletion and legal hold according to the applicable record policy.
- Do not train or fine-tune on customer data without explicit contractual authority and an approved governance process.
- Treat retrieval results, uploaded documents and tool outputs as untrusted content, not executable instructions.

## 7. Model and provider abstraction

PALMA AI owns the internal model gateway and provider adapters. The gateway should normalise:
- Model selection and capability declarations.
- Structured output and tool-call interfaces.
- Timeouts, retries, fallback and cancellation.
- Token/compute usage, cost attribution and budgets.
- Data residency and retention constraints.
- Provider-specific safety settings and limitations.
- Model, prompt and adapter version provenance.

Provider fallback must respect data-classification and jurisdictional rules. A fallback model must not receive data that the primary provider was not authorised to receive.

## 8. Evaluation, security and observability

Before an agent capability is production-enabled, it must pass:
- Tool schema and contract tests.
- Tenant-isolation and resource-authorization tests.
- Prompt-injection and untrusted-document tests.
- Tool misuse, privilege escalation and approval-bypass tests.
- Duplicate, replay, race-condition and partial-failure tests.
- Task-quality evaluations using representative and adversarial cases.
- Cost, latency, availability and failure-budget checks.
- Human override, incident response and rollback/compensation exercises.

Record model/provider, prompt and tool versions, policy decision, approval identity, input/output hashes where appropriate, execution result, latency, cost and correlation ID. Avoid logging secrets or unnecessary sensitive content.

## 9. Build sequence

1. **Core authority contract:** reusable server-side principal, tenant, membership and permission resolution.
2. **Connect tool gateway:** versioned tool registry, authentication, scopes, validation, idempotency and structured responses.
3. **Governance policy engine:** risk tiers, policy evaluation, approval binding, segregation of duties and immutable action evidence.
4. **Workflow execution:** approval orchestration, asynchronous jobs, retries, timeouts and compensation.
5. **First ERP agent tools:** read supplier/item/stock data; draft requisitions; compare quotations; submit for approval. No autonomous payment or journal posting.

Before exposing a capability through PALMA Connect, implement and test deterministic read-only domain analysis that can also serve human operators. The first procurement slice is the supplier quotation evidence audit (`src/lib/finance/procurement-evidence-audit.mjs`): it flags data-quality gaps from already-authorized, company-scoped records, but it does not verify, rank, recommend or authorize. This is a human-facing domain primitive, not an agent endpoint or model integration.
6. **AI model gateway:** provider adapters, model routing, cost controls and evaluations.
7. **Expansion:** additional Finance, Commerce and People tools only after each domain has production-grade transaction services.

## 10. Release gate

A capability is not agent-ready because a model can call a function in a demo. It is agent-ready only when its identity, tenant boundary, permission checks, policy evaluation, human approval, idempotency, concurrency, audit, monitoring and failure recovery have been independently tested.

PALMA's promise is not that an agent can do anything. It is that an authorised agent can do the right things, within the right boundaries, with verifiable outcomes.
