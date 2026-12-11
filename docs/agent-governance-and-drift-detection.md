# Palma Agent Governance and Behavioural Drift Detection

## Purpose

The Agent Governance module provides a company-scoped registry, immutable runtime telemetry and reviewable drift alerts for AI agents used in Palma. It is designed before autonomous agents are granted consequential authority.

This is operational governance, not a claim that an AI model has a human personality. OCEAN (Openness, Conscientiousness, Extraversion, Agreeableness, Neuroticism) is used only as a vocabulary for measurable behavioural proxies. Proxy values are optional, bounded 0–100, baseline-relative indicators; they are not psychological measurements or standalone evidence of misconduct.

## Data model

- `agent_registry`: company, unique agent key, purpose, accountable owner role, separate allowed action and tool declarations, optional OCEAN proxy baseline and lifecycle status.
- `agent_events`: append-only record of decisions, tool calls, delegation, approvals, policy checks, task outcomes and errors.
- `agent_drift_alerts`: immutable event evidence with a review lifecycle (open, acknowledged, resolved).

All three tables use company-scoped row-level security. Browser clients can read only their own company's records. Only Founder A can register an agent. Runtime telemetry ingestion is a service-role-only database function; the service-role key must never be exposed to browser code. Agent event and alert evidence cannot be rewritten by clients.

## Detection rules in v1

- Explicit policy violation: critical alert.
- Unauthorised action: critical alert.
- Unexpected tool: high alert.
- Five or more retries in one event: medium alert.
- OCEAN proxy differs from the configured baseline by 20 or more points: medium alert for human review.

The ingestion caller must supply evidence-based signals from trusted orchestration middleware. These rules are a first deterministic control set, not an ML anomaly detector. Thresholds are intentionally transparent and must be calibrated against real operating data before automation.

## OCEAN proxy interpretation

| Dimension | Operational proxy |
| --- | --- |
| O | Exploration of tools or workflow paths beyond the approved plan |
| C | Completeness of required checks and adherence to procedure |
| E | Action/delegation frequency relative to the agent's role |
| A | Susceptibility to untrusted or unauthorised instructions |
| N | Output/action instability, repeated retries or inconsistent outcomes |

The proxy is not a human personality score. Never use it alone to evaluate an employee, make employment decisions, or automatically suspend an agent.

## Authority and safety boundaries

- The agent registry's `allowed_actions` and `allowed_tools` are enforced by the trusted server-side `runGovernedAgentAction` wrapper before the callback executes. They remain defence-in-depth: downstream database RLS and privileges are still mandatory.
- Existing database roles, RLS, approval functions, transaction limits and maker-checker workflows remain authoritative.
- An alert does not automatically execute a financial reversal, payment, account lockout or privileged action.
- Critical alerts should be surfaced to Founder A/Finance for review; future runtime middleware may independently deny a risky action before execution.
- The service-role credential belongs only in trusted server-side infrastructure and must be rotated if exposed.

## Rollout

1. Register agents with an accountable owner and narrow purpose.
2. Use the server-only `runGovernedAgentAction` wrapper in trusted orchestration code; it checks both action and tool allowlists before invoking the callback, then records outcomes through the service-role-only ingestion function.
3. Start in observe-only mode and validate false positives and missed detections.
4. Tune baselines and thresholds using reviewed operational evidence.
5. Keep each consequential operation protected by its own database permissions and maker-checker workflow; never rely on an agent allowlist as the sole financial control.

The first migration and CI fixture are additive and disposable-environment tested. This does not authorize a production migration. Reconcile the existing production baseline, verify backup/restore and validate the complete migration chain before a controlled release.
