"""Bounded, read-only PALMA replenishment optimizer."""
from __future__ import annotations
import hashlib, json, math, sys
from importlib.metadata import version as package_version
from typing import Any
from ortools.sat.python import cp_model

MODEL_ID = "procurement-inventory-replenishment"
MODEL_VERSION = 1
MAX_INPUT_BYTES = 1_000_000
MAX_HORIZON = 24
MAX_ITEMS = 100
MAX_SUPPLIERS_PER_ITEM = 20
MAX_SAFE_INTEGER = 1_000_000_000_000

class InputError(ValueError):
    pass

def _integer(value: Any, name: str, minimum: int = 0, maximum: int = MAX_SAFE_INTEGER) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise InputError(f"{name} must be an integer; floating-point values are not accepted")
    if value < minimum or value > maximum:
        raise InputError(f"{name} must be between {minimum} and {maximum}")
    return value

def _text(value: Any, name: str, maximum: int = 128) -> str:
    if not isinstance(value, str) or not value.strip() or len(value) > maximum:
        raise InputError(f"{name} must be a non-empty string of at most {maximum} characters")
    return value

def _keys(value: dict[str, Any], required: set[str], name: str) -> None:
    missing, unknown = required - value.keys(), value.keys() - required
    if missing or unknown:
        raise InputError(f"{name} has missing keys {sorted(missing)} or unknown keys {sorted(unknown)}")

def _canonical_hash(payload: dict[str, Any]) -> str:
    data = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
    return hashlib.sha256(data).hexdigest()

def validate_request(payload: Any) -> dict[str, Any]:
    if not isinstance(payload, dict):
        raise InputError("request must be a JSON object")
    required = {"schema_version","company_id","snapshot_version","planning_horizon_periods","budget_minor","existing_commitments_minor","purchasing_authority_remaining_minor","max_solver_seconds","warehouse_capacity_units_by_location_period","items"}
    _keys(payload, required, "request")
    _integer(payload["schema_version"], "schema_version", 1, 1)
    _text(payload["company_id"], "company_id")
    _text(payload["snapshot_version"], "snapshot_version", 256)
    horizon = _integer(payload["planning_horizon_periods"], "planning_horizon_periods", 1, MAX_HORIZON)
    budget = _integer(payload["budget_minor"], "budget_minor")
    commitments = _integer(payload["existing_commitments_minor"], "existing_commitments_minor")
    _integer(payload["purchasing_authority_remaining_minor"], "purchasing_authority_remaining_minor")
    _integer(payload["max_solver_seconds"], "max_solver_seconds", 1, 30)
    if commitments > budget:
        raise InputError("existing commitments exceed the approved budget")
    items = payload["items"]
    if not isinstance(items, list) or not 1 <= len(items) <= MAX_ITEMS:
        raise InputError(f"items must contain between 1 and {MAX_ITEMS} entries")
    seen = set()
    for ix, item in enumerate(items):
        name = f"items[{ix}]"
        if not isinstance(item, dict):
            raise InputError(f"{name} must be an object")
        _keys(item, {"sku_id","location_id","opening_stock_units","storage_capacity_units_per_stock_unit","demand_units","safety_stock_units","holding_cost_minor_per_unit_period","suppliers"}, name)
        sku, location = _text(item["sku_id"], f"{name}.sku_id"), _text(item["location_id"], f"{name}.location_id")
        if (sku, location) in seen:
            raise InputError(f"duplicate SKU/location pair: {sku}/{location}")
        seen.add((sku, location))
        _integer(item["opening_stock_units"], f"{name}.opening_stock_units", 0, 1_000_000)
        _integer(item["storage_capacity_units_per_stock_unit"], f"{name}.storage_capacity_units_per_stock_unit", 1, 1_000_000)
        _integer(item["holding_cost_minor_per_unit_period"], f"{name}.holding_cost_minor_per_unit_period", 0, 1_000)
        if not isinstance(item["suppliers"], list):
            raise InputError(f"{name}.suppliers must be an array")
        for field in ("demand_units", "safety_stock_units"):
            values = item[field]
            if not isinstance(values, list) or len(values) != horizon:
                raise InputError(f"{name}.{field} must contain exactly {horizon} integer values")
            for period, value in enumerate(values):
                _integer(value, f"{name}.{field}[{period}]", 0, 1_000_000)
        suppliers = item["suppliers"]
        if not isinstance(suppliers, list) or not 1 <= len(suppliers) <= MAX_SUPPLIERS_PER_ITEM:
            raise InputError(f"{name}.suppliers must contain between 1 and {MAX_SUPPLIERS_PER_ITEM} entries")
        supplier_ids = set()
        for sx, supplier in enumerate(suppliers):
            sn = f"{name}.suppliers[{sx}]"
            if not isinstance(supplier, dict):
                raise InputError(f"{sn} must be an object")
            _keys(supplier, {"supplier_id","eligible_for_sourcing","unit_cost_minor","pack_size_units","minimum_order_units","maximum_order_units","lead_time_periods","fixed_order_cost_minor","capacity_units_by_order_period"}, sn)
            sid = _text(supplier["supplier_id"], f"{sn}.supplier_id")
            if sid in supplier_ids:
                raise InputError(f"{sn} duplicates supplier_id")
            supplier_ids.add(sid)
            if supplier["eligible_for_sourcing"] is not True:
                raise InputError(f"{sn} must be pre-verified and eligible for sourcing")
            _integer(supplier["unit_cost_minor"], f"{sn}.unit_cost_minor", 1, 1_000_000)
            pack = _integer(supplier["pack_size_units"], f"{sn}.pack_size_units", 1, 1_000_000)
            minimum = _integer(supplier["minimum_order_units"], f"{sn}.minimum_order_units", 1, 1_000_000)
            maximum = _integer(supplier["maximum_order_units"], f"{sn}.maximum_order_units", 1, 1_000_000)
            if maximum < minimum or maximum < pack:
                raise InputError(f"{sn} maximum_order_units must cover MOQ and at least one pack")
            _integer(supplier["lead_time_periods"], f"{sn}.lead_time_periods", 0, MAX_HORIZON)
            _integer(supplier["fixed_order_cost_minor"], f"{sn}.fixed_order_cost_minor", 0, 1_000_000_000)
            capacity = supplier["capacity_units_by_order_period"]
            if not isinstance(capacity, list) or len(capacity) != horizon:
                raise InputError(f"{sn}.capacity_units_by_order_period must contain exactly {horizon} values")
            for period, value in enumerate(capacity):
                _integer(value, f"{sn}.capacity_units_by_order_period[{period}]", 0, 1_000_000)
    capacities = payload["warehouse_capacity_units_by_location_period"]
    if not isinstance(capacities, dict) or set(capacities) != {item["location_id"] for item in items}:
        raise InputError("warehouse capacity must be supplied for every used location and no other location")
    for location, values in capacities.items():
        if not isinstance(values, list) or len(values) != horizon:
            raise InputError(f"warehouse capacity for {location} must contain exactly {horizon} periods")
        for period, value in enumerate(values):
            _integer(value, f"warehouse capacity {location}[{period}]", 0, 1_000_000_000)
    return payload

def solve_replenishment(payload: dict[str, Any]) -> dict[str, Any]:
    request = validate_request(payload)
    snapshot_hash = _canonical_hash(request)
    horizon = request["planning_horizon_periods"]
    available_budget = min(request["budget_minor"] - request["existing_commitments_minor"], request["purchasing_authority_remaining_minor"])
    model = cp_model.CpModel()
    order_vars, inventory_vars, objective_terms, spend_terms = {}, {}, [], []
    for i, item in enumerate(request["items"]):
        for t in range(horizon):
            inventory_vars[(i,t)] = model.NewIntVar(0, MAX_SAFE_INTEGER, f"ending_stock_{i}_{t}")
        for si, supplier in enumerate(item["suppliers"]):
            pack = supplier["pack_size_units"]
            min_packs = (supplier["minimum_order_units"] + pack - 1) // pack
            for op in range(horizon):
                arrival = op + supplier["lead_time_periods"]
                if arrival >= horizon:
                    continue
                capacity = supplier["capacity_units_by_order_period"][op]
                max_packs = min(supplier["maximum_order_units"], capacity) // pack
                if max_packs < min_packs:
                    continue
                opened = model.NewBoolVar(f"order_open_{i}_{si}_{op}")
                packs = model.NewIntVar(0, max_packs, f"order_packs_{i}_{si}_{op}")
                model.Add(packs >= min_packs * opened)
                model.Add(packs <= max_packs * opened)
                order_vars[(i,si,op)] = (packs, opened, supplier)
                purchase = packs * pack * supplier["unit_cost_minor"]
                fixed = opened * supplier["fixed_order_cost_minor"]
                objective_terms.extend([purchase, fixed])
                spend_terms.extend([purchase, fixed])
    model.Add(sum(spend_terms) <= available_budget)
    for location, capacities in request["warehouse_capacity_units_by_location_period"].items():
        for t, capacity in enumerate(capacities):
            model.Add(sum(inventory_vars[(i,t)] * item["storage_capacity_units_per_stock_unit"] for i,item in enumerate(request["items"]) if item["location_id"] == location) <= capacity)
    for i, item in enumerate(request["items"]):
        for t in range(horizon):
            arrivals = [packs * supplier["pack_size_units"] for (ii,_,op),(packs,_,supplier) in order_vars.items() if ii == i and op + supplier["lead_time_periods"] == t]
            prior = item["opening_stock_units"] if t == 0 else inventory_vars[(i,t-1)]
            ending = inventory_vars[(i,t)]
            model.Add(ending == prior + sum(arrivals) - item["demand_units"][t])
            model.Add(ending >= item["safety_stock_units"][t])
            objective_terms.append(ending * item["holding_cost_minor_per_unit_period"])
    model.Minimize(sum(objective_terms))
    solver = cp_model.CpSolver()
    solver.parameters.max_time_in_seconds = request["max_solver_seconds"]
    solver.parameters.num_search_workers = 1
    solver.parameters.random_seed = 0
    status = solver.Solve(model)
    status_name = solver.StatusName(status).lower()
    status_map = {"optimal":"optimal","feasible":"feasible","infeasible":"infeasible","model_invalid":"model_invalid","unknown":"unknown"}
    result = {"schema_version":1,"run_model":MODEL_ID,"model_version":MODEL_VERSION,"company_id":request["company_id"],"snapshot_version":request["snapshot_version"],"input_snapshot_hash":snapshot_hash,"solver":"Google OR-Tools CP-SAT","solver_version":package_version("ortools"),"termination_status":status_map.get(status_name,"error"),"recommendations":[],"objective_value_minor":None,"best_bound_minor":None,"optimality_gap":None,"diagnostics":[],"read_only":True}
    if status in (cp_model.OPTIMAL, cp_model.FEASIBLE):
        objective = solver.ObjectiveValue()
        rounded = round(objective)
        if not math.isclose(objective, rounded, abs_tol=1e-6):
            raise RuntimeError("non-integral objective returned for integer model")
        bound = solver.BestObjectiveBound()
        result["objective_value_minor"] = int(rounded)
        result["best_bound_minor"] = format(bound, ".6f")
        result["optimality_gap"] = max(0.0, (objective-bound)/max(abs(objective),1.0)) if math.isfinite(bound) else None
        for (i,si,op),(packs,opened,supplier) in sorted(order_vars.items()):
            if solver.Value(opened):
                quantity = solver.Value(packs) * supplier["pack_size_units"]
                result["recommendations"].append({"sku_id":request["items"][i]["sku_id"],"location_id":request["items"][i]["location_id"],"supplier_id":supplier["supplier_id"],"order_period":op,"arrival_period":op+supplier["lead_time_periods"],"quantity_units":quantity,"estimated_purchase_cost_minor":quantity*supplier["unit_cost_minor"],"estimated_fixed_order_cost_minor":supplier["fixed_order_cost_minor"]})
        result["ending_stock_by_sku_location"] = [{"sku_id":item["sku_id"],"location_id":item["location_id"],"ending_stock_units":[solver.Value(inventory_vars[(i,t)]) for t in range(horizon)]} for i,item in enumerate(request["items"])]
        result["diagnostics"].append("Optimal for the encoded model and supplied input snapshot only." if status == cp_model.OPTIMAL else "A feasible solution was found; optimality was not proven within the time limit.")
    elif status == cp_model.INFEASIBLE:
        result["diagnostics"].append("No solution satisfies all encoded hard constraints. No constraints were relaxed.")
    elif status == cp_model.MODEL_INVALID:
        result["diagnostics"].append("The solver rejected the generated model as invalid.")
    else:
        result["diagnostics"].append("No feasible solution was proven before termination.")
    return result

def _reject_constant(value: str):
    raise InputError(f"invalid JSON numeric constant: {value}")

def _unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise InputError(f"duplicate JSON key: {key}")
        result[key] = value
    return result

def main() -> int:
    raw = sys.stdin.buffer.read(MAX_INPUT_BYTES + 1)
    if len(raw) > MAX_INPUT_BYTES:
        print(json.dumps({"error":"input exceeds 1 MB limit"}), file=sys.stderr)
        return 2
    try:
        payload = json.loads(raw.decode("utf-8"), parse_float=lambda v: (_ for _ in ()).throw(InputError("floating-point JSON values are not accepted")), parse_constant=_reject_constant, object_pairs_hook=_unique_object)
        sys.stdout.write(json.dumps(solve_replenishment(payload), separators=(",",":"), sort_keys=True) + "\n")
        return 0
    except (UnicodeDecodeError, json.JSONDecodeError, InputError) as exc:
        print(json.dumps({"error":str(exc)}), file=sys.stderr)
        return 2

if __name__ == "__main__":
    raise SystemExit(main())
