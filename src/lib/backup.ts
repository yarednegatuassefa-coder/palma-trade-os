export type BackupRow = {
  id: string;
  date: string;
  zone: string;
  kind: "retailer" | "supplier" | "delivery" | "sku" | "decision";
  name: string;
  sku: string;
  status: string;
  qty: number;
  price: number;
  cost: number;
  notes: string;
};

export type BackupData = { category: string; rows: BackupRow[] };
export const BACKUP_FORMAT = "palma-fieldwork-backup";
export const BACKUP_VERSION = 1;
const kinds = new Set<BackupRow["kind"]>(["retailer", "supplier", "delivery", "sku", "decision"]);
const textFields = ["id", "date", "zone", "name", "sku", "status", "notes"] as const;
const numberFields = ["qty", "price", "cost"] as const;

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function validateData(value: unknown): BackupData {
  if (!isObject(value) || typeof value.category !== "string" || !Array.isArray(value.rows)) {
    throw new Error("Backup must include a category string and rows array.");
  }
  const rows = value.rows.map((row, index): BackupRow => {
    if (!isObject(row) || !kinds.has(row.kind as BackupRow["kind"])) {
      throw new Error(`Record ${index + 1} has an invalid kind.`);
    }
    for (const key of textFields) {
      if (typeof row[key] !== "string") throw new Error(`Record ${index + 1} has an invalid ${key}.`);
    }
    for (const key of numberFields) {
      if (typeof row[key] !== "number" || !Number.isFinite(row[key]) || row[key] < 0) {
        throw new Error(`Record ${index + 1} has an invalid ${key}; expected a finite non-negative number.`);
      }
    }
    return {
      id: row.id as string, date: row.date as string, zone: row.zone as string,
      kind: row.kind as BackupRow["kind"], name: row.name as string, sku: row.sku as string,
      status: row.status as string, qty: row.qty as number, price: row.price as number,
      cost: row.cost as number, notes: row.notes as string,
    };
  });
  return { category: value.category, rows };
}

export function encodeBackup(data: BackupData, exportedAt = new Date().toISOString()): string {
  const safeData = validateData(data);
  return JSON.stringify({ format: BACKUP_FORMAT, version: BACKUP_VERSION, exportedAt, ...safeData }, null, 2);
}

export function decodeBackup(input: unknown): BackupData {
  if (!isObject(input)) throw new Error("Backup must be a JSON object.");
  if (input.format !== undefined || input.version !== undefined) {
    if (input.format !== BACKUP_FORMAT) throw new Error("Unrecognized backup format.");
    if (input.version !== BACKUP_VERSION) throw new Error(`Unsupported backup version: ${String(input.version)}.`);
    if (typeof input.exportedAt !== "string" || Number.isNaN(Date.parse(input.exportedAt))) {
      throw new Error("Backup has an invalid export timestamp.");
    }
  }
  // Pre-versioned exports are accepted only when their complete data validates.
  return validateData(input);
}
