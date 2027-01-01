# Palma Trade OS — Design Engineering Contract

Follow the portfolio [Design Engineering Standard](https://github.com/yarednegatuassefa-coder/home/blob/main/standards/portfolio-design-engineering.md) and [shared design skill](https://github.com/yarednegatuassefa-coder/home/blob/main/skills/portfolio-design-engineering/SKILL.md).

## Product direction
Design a serious, high-trust enterprise control tower: clear information hierarchy, compact but readable operational tables, predictable navigation, strong state visibility and restrained brand expression. Preserve the approved Palma green/white identity and official logo artwork exactly; never redraw, stretch, crop or recolor the mark without brand-owner approval.

## Critical workflows
- Procurement and supplier evidence.
- Goods receipt and invoice matching.
- Inventory valuation and accounts payable proposals.
- Accounting periods, journals, approval and reconciliation.
- Company membership, permissions and audit evidence.

## Non-negotiable interaction semantics
- Visually distinguish draft, proposed, pending approval, approved, posted, rejected, closed and reconciled states.
- A proposed journal is not a posted journal. AI recommendations must never resemble an authorized command.
- Destructive, financial and approval actions require explicit confirmation and the existing authorization model.
- Show currency precision, date/period, entity/company context and source evidence where relevant.
- Dense data tables must support keyboard navigation, visible focus, sorting/filtering clarity, empty/error states and safe narrow-screen behavior.

## Evaluation
Measure task completion time and error rate for procurement-to-approval, journal-state comprehension, reconciliation exceptions and keyboard-only task completion. Use synthetic fixtures for external agent/design review. A visual redesign does not authorize changes to accounting logic, permissions, RLS, production data or posting authority.

## Tool selection
- Use **affectUI** only if a genuine agent trace, tool-call or human-approval surface is being built; prefer existing components for ordinary ERP tables/forms.
- Use **Dimensional Drawing** to document high-value shared components (approval dialog, journal-state panel, dense table).
- Use **Impeccable** for independent critique and accessibility/responsive audit; **UI UX Pro Max** for targeted pattern research.
- Avoid GSAP in finance/procurement workflows unless motion communicates a state change that cannot be conveyed more clearly with static UI.
