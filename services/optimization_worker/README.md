# PALMA Optimization Worker

Isolated, read-only Python worker for the first PALMA OR-Tools vertical slice.

## Local execution

Use Python 3.11+ in a virtual environment:

```bash
python -m venv .venv
# Windows: .venv\\Scripts\\activate
# Linux/macOS: source .venv/bin/activate
python -m pip install -r services/optimization_worker/requirements.txt
python -m unittest discover -s services/optimization_worker/tests -v
python services/optimization_worker/worker.py < services/optimization_worker/examples/single-sku.json
```

The worker accepts one JSON request on stdin and writes one JSON result to stdout. Validation errors go to stderr and return exit code 2.

## Security boundary
- No database, network, Supabase or service-role access.
- No ERP/Finance mutation capability.
- One bounded request per process: 1 MB input, 100 SKU/location items, 20 suppliers per item, 24 periods and 30 solver seconds.
- Company identity is carried for traceability only. The authenticated PALMA caller must authorize and construct the company-scoped snapshot; the worker is not an authorization boundary.
- All quantities and money are integers. Floating-point JSON input is rejected.
- Infeasible constraints remain infeasible; the worker never relaxes business limits.

## Model scope

v1 models fixed demand, integer stock units, supplier pack sizes/MOQs, supplier capacity by order period, pre-verified sourcing eligibility, shared warehouse capacity by location/period using each SKU's integer storage-capacity conversion factor, lead times, purchase/fixed-order costs, holding costs, approved budget and remaining purchasing-authority envelope. Shared warehouse capacity is enforced by location and period after converting each SKU's ending stock into integer storage-capacity units. Transfers, expiry, probabilistic demand, tax and FX conversion are not yet modelled.

## Result semantics

`optimal` means optimal for the encoded model and snapshot; `feasible` means a valid incumbent without proof of optimality. `infeasible`, `unknown`, `model_invalid` and `error` are not success states. Every result includes a canonical input snapshot hash and solver/model versions. Recommendations are evidence only, not approval or a purchase order.
