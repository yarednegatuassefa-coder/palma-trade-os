export const LEGACY_SOURCE = "palma-localstorage-v1";
export const FIELDWORK_KINDS = ["retailer", "supplier", "delivery", "sku", "decision"];

const isObject = value => value !== null && typeof value === "object" && !Array.isArray(value);
const finiteNonNegative = value => typeof value === "number" && Number.isFinite(value) && value >= 0;
const validDate = value => { if (typeof value !== "string" || !/^\\d{4}-\\d{2}-\\d{2}$/.test(value)) return false; const parsed = new Date(value + "T00:00:00Z"); return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0,10) === value; };
const cleanText = (value, max = 2000) => typeof value === "string" ? value.trim().slice(0, max) : "";

export function validateLegacyPayload(payload) {
  const errors = [];
  const legacyRows = Array.isArray(payload) ? payload : isObject(payload) ? payload.rows : null;
  const category = isObject(payload) ? cleanText(payload.category, 200) : "";
  if (!Array.isArray(legacyRows)) return { errors: ["Backup must be a record array or an object containing a rows array."], rows: [], category };
  if (legacyRows.length > 2000) errors.push("A single import is limited to 2,000 records. Split the backup before importing.");
  const ids = new Set();
  const rows = [];
  for (let index = 0; index < Math.min(legacyRows.length, 2000); index += 1) {
    const row = legacyRows[index];
    const prefix = `Row ${index + 1}`;
    if (!isObject(row)) { errors.push(`${prefix}: expected an object.`); continue; }
    const rowErrors = [];
    if (typeof row.id !== "string" || !row.id.trim() || row.id.length > 100) rowErrors.push("missing or invalid record ID");
    else if (ids.has(row.id)) rowErrors.push("duplicate record ID in backup");
    else ids.add(row.id);
    if (!FIELDWORK_KINDS.includes(row.kind)) rowErrors.push("unsupported record type");
    if (!validDate(row.date)) rowErrors.push("date must be YYYY-MM-DD");
    for (const key of ["qty", "price", "cost"]) {
      if (row[key] !== undefined && !finiteNonNegative(row[key])) rowErrors.push(`${key} must be a non-negative number`);
    }
    for (const key of ["zone", "name", "sku", "status", "notes"]) {
      if (row[key] !== undefined && typeof row[key] !== "string") rowErrors.push(`${key} must be text`);
    }
    if (row.originZone !== undefined && typeof row.originZone !== "string") rowErrors.push("originZone must be text");
    if (rowErrors.length) errors.push(`${prefix}: ${rowErrors.join("; ")}.`);
    else rows.push({
      id: row.id, kind: row.kind, date: row.date, zone: cleanText(row.zone, 200),
      name: cleanText(row.name, 200), originZone: cleanText(row.originZone, 200),
      sku: cleanText(row.sku, 200), status: cleanText(row.status, 200),
      qty: row.qty ?? 0, price: row.price ?? 0, cost: row.cost ?? 0, notes: cleanText(row.notes, 5000),
    });
  }
  if (legacyRows.length > 2000) errors.push("Records after row 2,000 were not examined.");
  return { errors, rows, category };
}

function parseCostComponents(notes) {
  const result = {};
  for (const key of ["supplier", "freight", "handling", "tax", "loss", "payment", "delivery"]) {
    const match = new RegExp(`(?:^|\\s\\|\\s)${key}=([0-9]+(?:\\.[0-9]+)?)`).exec(notes || "");
    if (match) result[key] = Number(match[1]);
  }
  return result;
}

export function mapLegacyRow(row, context) {
  const { companyId, userId, zones, products, zoneAssignments = {}, batchId } = context;
  const zoneByName = new Map(zones.map(zone => [zone.name.trim().toLowerCase(), zone.id]));
  const productByName = new Map(products.map(product => [product.name.trim().toLowerCase(), product.id]));
  const assigned = zoneAssignments[row.id] || {};
  const resolveZone = (label, assignmentKey = "zone") => {
    const explicit = assigned[assignmentKey];
    if (explicit) return explicit;
    return zoneByName.get((label || "").trim().toLowerCase()) || null;
  };
  const original = { ...row };
  const base = {
    company_id: companyId,
    product_id: productByName.get((row.sku || "").trim().toLowerCase()) || null,
    subject_code: cleanText(row.name, 200) || null,
    status: cleanText(row.status, 200) || "recorded",
    occurred_on: row.date,
    evidence_grade: "D",
    evidence_reference: `legacy-local-storage:${row.id}`,
    quantity: row.qty || 0,
    unit_price_etb: 0,
    supplier_cost_etb: 0,
    freight_etb: 0,
    handling_etb: 0,
    tax_duty_etb: 0,
    expected_loss_etb: 0,
    payment_cost_etb: 0,
    variable_delivery_etb: 0,
    load_weight_kg: 0,
    notes: cleanText(row.notes, 5000) || null,
    created_by: userId,
    metadata: {
      source: "palma-fieldwork-v1",
      legacy_source: LEGACY_SOURCE,
      fieldwork_row_id: row.id,
      fieldwork_row: original,
      import_batch_id: batchId,
      original_zone_label: row.zone || null,
      original_origin_label: row.kind === "delivery" ? (row.originZone || row.name || null) : null,
    },
  };

  if (row.kind === "delivery") {
    const origin = resolveZone(row.originZone || row.name, "origin");
    const destination = resolveZone(row.zone, "destination");
    if (!origin || !destination) return { error: "Transport quote requires explicit origin and destination zone mapping." };
    return { record: { ...base, record_type: "delivery_quote", origin_zone_id: origin, destination_zone_id: destination, unit_price_etb: row.price || 0, handling_etb: row.cost || 0, load_weight_kg: row.qty || 0 } };
  }

  const zoneId = resolveZone(row.zone, "zone");
  if (!zoneId) return { error: "This record requires an explicit distribution-zone mapping." };
  if (row.kind === "retailer") return { record: { ...base, record_type: "retailer_demand", zone_id: zoneId, unit_price_etb: row.price || 0 } };
  if (row.kind === "supplier") return { record: { ...base, record_type: "supplier_verification", zone_id: zoneId, supplier_cost_etb: row.price || 0 } };
  if (row.kind === "sku") {
    const c = parseCostComponents(row.notes);
    return { record: { ...base, record_type: "sku_cost_model", zone_id: zoneId, unit_price_etb: row.price || 0,
      supplier_cost_etb: c.supplier || 0, freight_etb: c.freight || 0, handling_etb: c.handling || 0,
      tax_duty_etb: c.tax || 0, expected_loss_etb: c.loss || 0, payment_cost_etb: c.payment || 0,
      variable_delivery_etb: c.delivery || 0 } };
  }
  return { record: { ...base, record_type: "geospatial_observation", zone_id: zoneId,
    metadata: { ...base.metadata, record_purpose: "founder_zone_decision_log" } } };
}
