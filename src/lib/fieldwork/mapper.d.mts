export const LEGACY_SOURCE: string;
export const FIELDWORK_KINDS: readonly string[];
export function validateLegacyPayload(payload: unknown): { errors: string[]; rows: Array<{id:string;kind:string;date:string;zone:string;name:string;originZone?:string;sku:string;status:string;qty:number;price:number;cost:number;notes:string}>; category:string };
export function mapLegacyRow(row: {id:string;kind:string;date:string;zone:string;name:string;originZone?:string;sku:string;status:string;qty:number;price:number;cost:number;notes:string}, context: {companyId:string;userId:string;zones:Array<{id:string;name:string}>;products:Array<{id:string;name:string}>;zoneAssignments?:Record<string,Record<string,string>>;batchId:string}): {record?: Record<string, unknown>;error?:string};
