# Palma Trade Control Tower

Evidence-led operating dashboard for Palma's Addis Ababa distribution validation.

## First-category hypothesis
Laundry detergent powder and dishwashing liquid. This is a validation hypothesis, not a purchase approval or a claim of proven demand.

## Workflow
1. Retailer interviews: observed/evidenced purchases are separated from stated interest.
2. Supplier verification: physical checks, comparable written quotations, MOQ and lead time.
3. Transport quotations: actual origins, destinations, vehicle/load and handling.
4. SKU economics: landed cost and contribution per saleable unit.
5. Distribution-zone review: evidence gaps and Founder A decision.

## Data limitations
- MVP records are stored in browser local storage on the current device. Export/import JSON provides manual backup and transfer; each register supports CSV export.
- Not yet a multi-user database. Do not enter sensitive supplier identity numbers, private contact data, bank details or customer personal data.
- No GPS, IoT, carrier API, live shipment status, warehouse sensor or 3D container telemetry is connected.
- Zone diagram is a discovery index, not a surveyed map or verified customer/supplier location.
- Empty registers are intentional. No retailers, suppliers, prices, routes, sales or demand have been fabricated.
- Founder review is recorded manually. No weighted score or purchase approval is automated. Existing delegated purchasing limits remain in force.

## Run
npm install
npm run dev
