import test from "node:test";
import assert from "node:assert/strict";
import { validateLegacyPayload, mapLegacyRow } from "./mapper.mjs";

const zones=[{id:"zone-1",name:"Merkato / Addis Ketema"},{id:"zone-2",name:"Shola / Megenagna"}];
const products=[{id:"product-1",name:"Laundry detergent powder"}];
const context={companyId:"company-1",userId:"user-1",zones,products,batchId:"batch-1"};
const row=(overrides={})=>({id:"legacy-1",kind:"retailer",date:"2026-12-08",zone:"Merkato / Addis Ketema",name:"SHOP-01",sku:"Laundry detergent powder",status:"Observed purchase",qty:4,price:120,cost:20,notes:"receipt ref R-1",...overrides});

test("validates legacy backup without mutating source rows",()=>{
 const source=row(); const result=validateLegacyPayload({category:"detergent",rows:[source]});
 assert.deepEqual(result.errors,[]); assert.equal(result.rows.length,1); assert.equal(source.id,"legacy-1");
});

test("rejects duplicate source IDs and invalid quantities",()=>{
 const result=validateLegacyPayload({rows:[row(),row(),row({id:"legacy-3",qty:-1})]});
 assert.equal(result.rows.length,1); assert.equal(result.errors.length,2);
});

test("rejects unsupported record kinds and invalid dates",()=>{
 const result=validateLegacyPayload({rows:[row({kind:"unknown"}),row({id:"x",date:"yesterday"})]});
 assert.equal(result.rows.length,0); assert.equal(result.errors.length,2);
});

test("maps retailer evidence to the matching tenant zone and product",()=>{
 const mapped=mapLegacyRow(row(),context);
 assert.equal(mapped.record.record_type,"retailer_demand");
 assert.equal(mapped.record.zone_id,"zone-1");
 assert.equal(mapped.record.product_id,"product-1");
 assert.equal(mapped.record.unit_price_etb,120);
 assert.equal(mapped.record.metadata.fieldwork_row_id,"legacy-1");
 assert.equal(mapped.record.metadata.fieldwork_row.cost,20);
});

test("maps supplier price as supplier cost, not a sales price",()=>{
 const mapped=mapLegacyRow(row({kind:"supplier",price:99}),context);
 assert.equal(mapped.record.record_type,"supplier_verification");
 assert.equal(mapped.record.supplier_cost_etb,99);
 assert.equal(mapped.record.unit_price_etb,0);
});

test("requires explicit origin and destination mapping for transport quotes",()=>{
 const input=row({kind:"delivery",name:"Unknown origin",zone:"Merkato / Addis Ketema"});
 assert.match(mapLegacyRow(input,context).error,/origin and destination/);
 const mapped=mapLegacyRow(input,{...context,zoneAssignments:{"legacy-1":{origin:"zone-2",destination:"zone-1"}}});
 assert.equal(mapped.record.record_type,"delivery_quote");
 assert.equal(mapped.record.origin_zone_id,"zone-2");
 assert.equal(mapped.record.destination_zone_id,"zone-1");
});

test("requires a zone assignment rather than inventing one",()=>{
 const mapped=mapLegacyRow(row({kind:"sku",zone:""}),context);
 assert.match(mapped.error,/zone mapping/);
});

test("preserves SKU cost components from the original notes",()=>{
 const mapped=mapLegacyRow(row({kind:"sku",notes:"supplier=10 | freight=2 | handling=1 | tax=0.5 | loss=0.2 | payment=0.1 | delivery=0.3"}),context);
 assert.equal(mapped.record.record_type,"sku_cost_model");
 assert.equal(mapped.record.supplier_cost_etb,10);
 assert.equal(mapped.record.freight_etb,2);
 assert.equal(mapped.record.handling_etb,1);
 assert.equal(mapped.record.tax_duty_etb,0.5);
 assert.equal(mapped.record.variable_delivery_etb,0.3);
});

test("retains founder zone decisions as evidence logs, not purchase approvals",()=>{
 const mapped=mapLegacyRow(row({kind:"decision",status:"STOP"}),context);
 assert.equal(mapped.record.record_type,"geospatial_observation");
 assert.equal(mapped.record.metadata.record_purpose,"founder_zone_decision_log");
 assert.equal(mapped.record.status,"STOP");
});

test("accepts the original localStorage array format",()=>{
 const result=validateLegacyPayload([row()]);
 assert.deepEqual(result.errors,[]);
 assert.equal(result.rows[0].id,"legacy-1");
});

test("rejects impossible calendar dates instead of normalizing them",()=>{
 const result=validateLegacyPayload({rows:[row({date:"2026-02-31"})]});
 assert.equal(result.rows.length,0);
 assert.match(result.errors[0],/date must be YYYY-MM-DD/);
});
