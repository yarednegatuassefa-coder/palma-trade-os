# PALMA Optimization — Procurement and Inventory Replenishment v1

**Status:** Proposed first vertical slice; architecture/specification only.  
**Shared service owner:** PALMA Core (runtime contract and solver adapter).  
**Business owner:** PALMA ERP (procurement/inventory model and business invariants).  
**Decision support:** PALMA Intelligence (scenario comparison and explanation).  
**Initial solver:** Google OR-Tools CP-SAT, behind a replaceable adapter.

## 1. Objective

Produce an auditable, company-scoped replenishment recommendation for a defined planning horizon. The optimizer selects SKU/location replenishment quantities and order timing while respecting explicitly encoded supplier, stock, capacity, budget and purchasing-authority constraints.

The first release is read-only. It does not reserve inventory, create a purchase order, approve a supplier, alter a budget, or change commitments.

## 2. Input snapshot contract

A run must consume an immutable, validated snapshot containing:

- company_id, planning horizon, timezone and base currency.
- Snapshot creation time, source record versions and a canonical snapshot hash.
- SKU, unit-of-measure conversion, location, current on-hand, reserved, allocated and available stock.
- Open purchase orders, confirmed inbound quantities and expected arrival periods.
- Historical consumption and approved demand forecast by SKU/location/period, with forecast method/version and uncertainty assumptions.
- Safety-stock/service-level policy and permitted shortage/backorder policy.
- Supplier-SKU sourcing eligibility, lead time, order calendar, capacity, minimum order quantity, order multiple/pack size, fixed order cost and unit cost.
- Warehouse/location capacity and any shelf-life, expiry, storage or handling constraints that are in scope.
- Approved budget envelope, existing commitments and purchasing-authority envelope, including the relevant aggregation period and related-commitment grouping.
- Currency and FX snapshot/version where costs originate in more than one currency.

Reject or explicitly quarantine stale, contradictory, incomplete or dimensionally invalid inputs. Never substitute zero for missing commercial or operational facts without an explicit documented policy.

## 3. Decision variables and formulation

For SKU i, location l, supplier s, and period t:

- packs[i,l,s,t]: non-negative integer number of supplier order packs.
- order_qty[i,l,s,t] = pack_size[i,l,s] * packs[i,l,s,t].
- order_open[i,l,s,t]: Boolean indicating whether an order is opened.
- ending_stock[i,l,t]: non-negative integer stock after demand and receipts.
- shortage[i,l,t]: integer unmet demand, allowed only when the scenario's approved shortage policy explicitly permits it.

All physical quantities use a canonical integer base unit per SKU. All monetary values use integer minor units in a single declared optimization currency and a fixed FX snapshot. CP-SAT inputs must never use floating-point coefficients.

### Inventory balance

For each SKU/location/period:

ending_stock = prior_stock + confirmed_receipts + optimized_orders_arriving - forecast_demand + shortage

Optimized orders arrive only after the supplier-specific lead time and according to order calendars. Existing inbound supply must be counted exactly once. No negative inventory is permitted.

### Order constraints

- Order quantity is a whole number of pack-size multiples.
- If an order is opened, quantity must meet the supplier MOQ.
- If no order is opened, quantity is zero.
- Supplier-period capacity and approved sourcing eligibility are enforced.
- Supplier calendars and lead times determine feasible order/arrival periods.
- Orders cannot be assigned to unverified/ineligible suppliers.

### Stock and capacity constraints

- Ending stock must satisfy the applicable safety-stock or explicitly approved service-level policy.
- Location capacity, shelf-life, expiry and handling constraints are enforced when reliable inputs exist.
- Transfers between locations are out of scope for v1 unless transfer authority, lead time, cost and source/destination constraints are explicitly modelled.

### Financial and delegated-authority constraints

- Total proposed spend plus relevant existing commitments cannot exceed the applicable approved budget envelope.
- Related commitments are aggregated under the existing authority policy; no splitting across suppliers, orders, periods or model runs to evade a limit.
- Optimization does not enlarge a purchasing authority envelope or override an approval requirement.
- Multi-currency costs are converted using a fixed, versioned FX snapshot before solving; the run records the source and rounding rule.

## 4. Objective function

The objective is policy-configurable and versioned. A typical weighted minimization may include:

- Purchase cost in minor currency units.
- Fixed supplier/order opening costs.
- Inventory holding cost over the planning horizon.
- Explicit shortage penalties where approved shortage variables are enabled.
- Waste/expiry penalties where shelf-life data is reliable.
- Service-level deviation penalties only where policy explicitly permits soft targets.

Weights and units must be normalized and documented. The system must expose the objective breakdown; it must not conceal a trade-off behind one opaque score. Legal, safety, budget, authority and other designated hard constraints are never converted to soft penalties.

## 5. Result contract

Every run returns:

- run_id, company_id, model_id, model_version.
- input_snapshot_hash, source version list, snapshot timestamp and planning horizon.
- Solver name/version, parameters, wall-clock limit and resource limits.
- Termination status: optimal, feasible, infeasible, unknown, model_invalid, cancelled or error.
- Objective value, best bound and optimality gap when provided by the solver.
- Recommended order quantities, suppliers and order/arrival periods when a feasible solution exists.
- Binding-constraint and infeasibility diagnostics where available.
- Assumptions, warnings, objective-component breakdown and scenario identifiers.
- Created timestamp and immutable run-evidence reference.

optimal means optimal for the encoded model and supplied snapshot, not guaranteed globally optimal business policy. feasible means a valid solution was found before proof of optimality. infeasible must be returned honestly; no hidden constraint relaxation or fallback heuristic may be represented as an optimal solution.

## 6. Execution boundary

The optimizer persists recommendation evidence only. When a user elects to proceed:

1. The UI submits a reference to the run and selected recommendation lines to the governed procurement command.
2. The command re-resolves the authenticated principal and company membership.
3. It reloads current supplier, inventory, budget, authority and commitment state.
4. It rejects stale snapshot versions or requires a fresh optimization run.
5. It recomputes quantities, prices, taxes and totals from authoritative domain records.
6. It checks explicit permissions, maker-checker, related-commitment aggregation and approval limits in the same transaction as the domain mutation.
7. It creates a draft requisition/PO only through the existing authorized command path and idempotency contract.

A solver result is never an approval token. A model cannot call privileged mutation RPCs or access service-role credentials.

## 7. Service API shape (conceptual)

- POST /optimization/runs — submit a typed model request; require an authenticated company principal and an allowed model capability.
- GET /optimization/runs/{run_id} — read a run only within its company scope and permission.
- POST /optimization/runs/{run_id}/cancel — request cancellation where the worker supports it.
- POST /procurement/replenishment-proposals — separate governed domain command referencing the optimization run; this endpoint revalidates all live invariants.

The solver worker receives a normalized snapshot, not arbitrary SQL access. It must run as an isolated worker/process rather than executing unbounded solver searches inside a latency-sensitive Next.js request handler. The runtime enforces per-tenant concurrency, CPU/memory/time limits, queue quotas, cancellation and safe failure isolation. The application submits durable jobs and polls/streams status through an authenticated run resource; worker retries must be idempotent and must never repeat a business mutation because the solver has no mutation capability.

## 8. Validation and test matrix

- Tiny deterministic instances compared with brute-force enumeration to validate objective and optimality.
- Known feasible and known infeasible cases.
- Feasible-but-not-proven-optimal time-limit case.
- Zero demand and already-sufficient stock.
- MOQ, pack-size and supplier-capacity boundaries.
- Supplier lead-time and order-calendar boundary cases.
- Warehouse capacity and expiry/shelf-life constraints.
- Budget and cumulative authority boundary cases, including related-commitment anti-splitting.
- Integer scaling, currency conversion, rounding and overflow rejection.
- Missing, stale, contradictory and version-mismatched input snapshots.
- Cross-company access denial and company-scope tampering.
- Duplicate run submission/idempotency and cancellation/retry behaviour.
- Stale recommendation cannot create a requisition or purchase order.
- Solver failure cannot mutate ERP or Finance records.

## 9. Delivery gates

Before a live vertical slice is claimed:

1. Select and pin a supported OR-Tools runtime/version and deployment packaging.
2. Build a typed, versioned replenishment model adapter and deterministic test fixtures.
3. Verify solver results against brute-force small cases and domain invariants.
4. Add tenant isolation, permission, resource-limit and audit tests.
5. Integrate recommendation acceptance with a governed procurement command; never bypass the Core permission/policy-version lock.
6. Demonstrate operational monitoring, reproducibility, timeout handling and safe failure.
7. Obtain explicit release approval before production migration or deployment.

## 10. Non-goals for v1

- No automatic PO creation, approval, payment or supplier commitment.
- No automatic forecast treated as fact; demand assumptions must be visible and versioned.
- No cross-tenant pooled optimization.
- No opaque AI-generated constraints or unreviewed objective weights.
- No promise of mathematical optimality when the solver returns only a feasible incumbent or reaches a time limit.
