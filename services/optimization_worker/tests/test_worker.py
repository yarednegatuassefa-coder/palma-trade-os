import copy
import unittest
from services.optimization_worker.worker import InputError, solve_replenishment, validate_request

def sample_request():
    return {
        "schema_version":1,"company_id":"company-demo","snapshot_version":"snapshot-001",
        "planning_horizon_periods":2,"budget_minor":1000,"existing_commitments_minor":0,
        "purchasing_authority_remaining_minor":1000,"max_solver_seconds":5,"warehouse_capacity_units_by_location_period":{"LOC-1":[100,100]},
        "items":[{
            "sku_id":"SKU-1","location_id":"LOC-1","opening_stock_units":0,"storage_capacity_units_per_stock_unit":1,
            "demand_units":[5,0],"safety_stock_units":[0,0],
            "holding_cost_minor_per_unit_period":0,
            "suppliers":[{
                "supplier_id":"SUP-1","eligible_for_sourcing":True,"unit_cost_minor":2,"pack_size_units":5,
                "minimum_order_units":5,"maximum_order_units":20,"lead_time_periods":0,
                "fixed_order_cost_minor":0,"capacity_units_by_order_period":[20,20]
            }]
        }]
    }

class ReplenishmentWorkerTests(unittest.TestCase):
    def test_optimal_solution_respects_pack_size_and_demand(self):
        result=solve_replenishment(sample_request())
        self.assertEqual(result["termination_status"],"optimal")
        self.assertEqual(result["objective_value_minor"],10)
        self.assertEqual(result["recommendations"][0]["quantity_units"],5)
        self.assertEqual(result["ending_stock_by_sku_location"][0]["ending_stock_units"],[0,0])
        self.assertTrue(result["read_only"])

    def test_tiny_instance_matches_brute_force_enumeration(self):
        req=sample_request()
        solver_result=solve_replenishment(req)
        best=None
        for packs_period_0 in range(5):
            for packs_period_1 in range(5):
                ending_0=packs_period_0*5-5
                ending_1=ending_0+packs_period_1*5
                if ending_0 < 0 or ending_1 < 0:
                    continue
                spend=(packs_period_0+packs_period_1)*5*2
                if spend > req["budget_minor"]:
                    continue
                objective=spend
                if best is None or objective < best:
                    best=objective
        self.assertEqual(solver_result["objective_value_minor"],best)
    def test_selects_lowest_cost_eligible_supplier(self):
        req=sample_request()
        expensive=copy.deepcopy(req["items"][0]["suppliers"][0])
        expensive["supplier_id"]="SUP-2"
        expensive["unit_cost_minor"]=9
        req["items"][0]["suppliers"].append(expensive)
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"optimal")
        self.assertEqual({row["supplier_id"] for row in result["recommendations"]},{"SUP-1"})

    def test_shared_warehouse_capacity_aggregates_multiple_skus(self):
        req=sample_request()
        second=copy.deepcopy(req["items"][0])
        second["sku_id"]="SKU-2"
        second["opening_stock_units"]=4
        req["items"][0]["opening_stock_units"]=4
        req["items"][0]["demand_units"]=[0,0]
        second["demand_units"]=[0,0]
        req["items"].append(second)
        req["warehouse_capacity_units_by_location_period"]["LOC-1"]=[7,7]
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"infeasible")

    def test_infeasible_when_lead_time_misses_horizon(self):
        req=sample_request(); req["items"][0]["suppliers"][0]["lead_time_periods"]=2
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"infeasible")
        self.assertEqual(result["recommendations"],[])

    def test_supplier_lead_time_places_order_in_earlier_period(self):
        req=sample_request()
        req["items"][0]["demand_units"]=[0,5]
        req["items"][0]["suppliers"][0]["lead_time_periods"]=1
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"optimal")
        self.assertEqual(result["recommendations"][0]["order_period"],0)
        self.assertEqual(result["recommendations"][0]["arrival_period"],1)
    def test_budget_and_authority_are_hard_constraints(self):
        req=sample_request(); req["budget_minor"]=9
        self.assertEqual(solve_replenishment(req)["termination_status"],"infeasible")
        req=sample_request(); req["purchasing_authority_remaining_minor"]=9
        self.assertEqual(solve_replenishment(req)["termination_status"],"infeasible")
    def test_existing_commitments_reduce_budget(self):
        req=sample_request(); req["existing_commitments_minor"]=991
        self.assertEqual(solve_replenishment(req)["termination_status"],"infeasible")
    def test_moq_and_pack_multiple(self):
        req=sample_request(); supplier=req["items"][0]["suppliers"][0]
        supplier["pack_size_units"]=4; supplier["minimum_order_units"]=5
        req["items"][0]["demand_units"]=[5,0]
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"optimal")
        self.assertEqual(result["recommendations"][0]["quantity_units"],8)
    def test_hash_is_stable_and_sensitive_to_snapshot(self):
        req=sample_request(); first=solve_replenishment(req)
        self.assertEqual(first["input_snapshot_hash"],solve_replenishment(copy.deepcopy(req))["input_snapshot_hash"])
        req["snapshot_version"]="snapshot-002"
        self.assertNotEqual(first["input_snapshot_hash"],solve_replenishment(req)["input_snapshot_hash"])
    def test_rejects_float_boolean_and_unknown_fields(self):
        req=sample_request(); req["budget_minor"]=1.5
        with self.assertRaises(InputError): validate_request(req)
        req=sample_request(); req["items"][0]["opening_stock_units"]=True
        with self.assertRaises(InputError): validate_request(req)
        req=sample_request(); req["untrusted_company_scope"]="other"
        with self.assertRaises(InputError): validate_request(req)
    def test_rejects_bad_period_dimensions(self):
        req=sample_request(); req["items"][0]["demand_units"]=[5]
        with self.assertRaises(InputError): validate_request(req)

    def test_shared_warehouse_capacity_is_a_hard_constraint(self):
        req=sample_request()
        req["warehouse_capacity_units_by_location_period"]["LOC-1"]=[4,100]
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"infeasible")

    def test_storage_volume_conversion_is_used_for_shared_capacity(self):
        req=sample_request()
        req["items"][0]["storage_capacity_units_per_stock_unit"]=2
        req["warehouse_capacity_units_by_location_period"]["LOC-1"]=[9,100]
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"infeasible")
    def test_unverified_supplier_is_rejected(self):
        req=sample_request()
        req["items"][0]["suppliers"][0]["eligible_for_sourcing"]=False
        with self.assertRaises(InputError): validate_request(req)
    def test_no_order_when_stock_covers_demand(self):
        req=sample_request(); req["items"][0]["opening_stock_units"]=10
        result=solve_replenishment(req)
        self.assertEqual(result["termination_status"],"optimal")
        self.assertEqual(result["recommendations"],[])
        self.assertEqual(result["ending_stock_by_sku_location"][0]["ending_stock_units"],[5,5])

if __name__ == "__main__":
    unittest.main()
