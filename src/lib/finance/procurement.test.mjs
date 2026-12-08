import test from "node:test";
import assert from "node:assert/strict";
import { validatePurchaseOrder, validateGoodsReceipt, performThreeWayMatch, valueReceivedInventory, calculateSupplierPayable, proposeProcurementJournal, assertProcurementPostingAuthorized } from "./procurement.mjs";
const po = { id:"po-1", companyId:"co-1", supplierId:"sup-1", status:"approved", currency:"ETB", lines:[
  {productId:"sku-a",orderedQuantityMilli:5000,unitPriceMinor:10000},
  {productId:"sku-b",orderedQuantityMilli:2000,unitPriceMinor:20000},
]};
const receipt = { id:"grn-1",purchaseOrderId:"po-1",receivedOn:"2026-12-08",lines:[
  {productId:"sku-a",acceptedQuantityMilli:4000,rejectedQuantityMilli:1000},
  {productId:"sku-b",acceptedQuantityMilli:2000,rejectedQuantityMilli:0},
]};
const invoice = { id:"inv-1",invoiceNumber:"SUP-100",supplierId:"sup-1",purchaseOrderId:"po-1",currency:"ETB",subtotalMinor:80000,taxMinor:0,freightMinor:5000,grossMinor:85000,lines:[
  {productId:"sku-a",invoicedQuantityMilli:4000,unitPriceMinor:10000},
  {productId:"sku-b",invoicedQuantityMilli:2000,unitPriceMinor:20000},
]};
test("approved PO is required before receipt",()=>{assert.equal(validatePurchaseOrder(po).valid,true);assert.throws(()=>validatePurchaseOrder({...po,status:"draft"}),/approved/);});
test("GRN rejects over-receipt and products not on PO",()=>{assert.equal(validateGoodsReceipt({purchaseOrder:po,receipt}).valid,true);assert.throws(()=>validateGoodsReceipt({purchaseOrder:po,receipt:{...receipt,lines:[{productId:"sku-a",acceptedQuantityMilli:6000}]}}),/exceeds ordered/);assert.throws(()=>validateGoodsReceipt({purchaseOrder:po,receipt:{...receipt,lines:[{productId:"sku-x",acceptedQuantityMilli:1}]}}),/not on the purchase order/);});
test("three-way match requires supplier, accepted quantities and prices to agree",()=>{const m=performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:invoice});assert.equal(m.status,"matched_pending_approval");assert.equal(m.requiresHumanReview,true);const over=performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:{...invoice,lines:[{...invoice.lines[0],invoicedQuantityMilli:5000},invoice.lines[1]]}});assert.equal(over.status,"exception");assert.ok(over.exceptions.some(x=>x.code==="INVOICE_QUANTITY_EXCEEDS_ACCEPTED_RECEIPT"));assert.throws(()=>performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:{...invoice,supplierId:"other"}}),/does not match/);});
test("price variance requires explicit tolerance",()=>{const changed={...invoice,subtotalMinor:80400,grossMinor:85400,lines:[{...invoice.lines[0],unitPriceMinor:10100},invoice.lines[1]]};assert.equal(performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:changed}).status,"exception");assert.equal(performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:changed,priceToleranceMinor:100}).status,"matched_pending_approval");});
test("inventory valuation uses accepted quantity and allocates freight exactly",()=>{const v=valueReceivedInventory({goodsReceipt:receipt,purchaseOrder:po,freightMinor:101});assert.equal(v.baseValueMinor,"80000");assert.equal(v.freightMinor,"101");assert.equal(v.totalInventoryValueMinor,"80101");assert.equal(v.lines.reduce((n,x)=>n+BigInt(x.allocatedFreightMinor),0n).toString(),"101");assert.equal(v.lines[0].acceptedQuantityMilli,"4000");});
test("AP subtracts only approved credits and posted payments",()=>{assert.deepEqual(calculateSupplierPayable({invoiceGrossMinor:85000,approvedCreditMinor:5000,postedPaymentMinor:10000}),{invoiceGrossMinor:"85000",approvedCreditMinor:"5000",postedPaymentMinor:"10000",outstandingMinor:"70000",currency:"ETB"});assert.throws(()=>calculateSupplierPayable({invoiceGrossMinor:100,postedPaymentMinor:101}),/cannot exceed/);});
test("journal proposal requires match, valuation and approved tax treatment",()=>{const match=performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:invoice});const valuation=valueReceivedInventory({goodsReceipt:receipt,purchaseOrder:po,freightMinor:5000});assert.throws(()=>proposeProcurementJournal({match,valuation,sourceDate:"2026-12-08"}),/Approved tax treatment/);const p=proposeProcurementJournal({match,valuation,sourceDate:"2026-12-08",taxTreatment:{status:"approved",recoverable:true,approvedBy:"accountant-1",authorityReference:"verified-policy-ref"},accounts:{inventory:"1300",taxRecoverable:"1410",accountsPayable:"2100"}});assert.equal(p.status,"proposed_not_posted");assert.equal(p.debitMinor,"85000");assert.equal(p.creditMinor,"85000");});
test("posting requires independent approval, three distinct actors and open period",()=>{const input={proposal:{status:"proposed_not_posted"},preparerId:"p1",approverId:"p2",posterId:"p3",approvalStatus:"approved",accountingPeriodStatus:"open"};assert.equal(assertProcurementPostingAuthorized(input).authorized,true);assert.throws(()=>assertProcurementPostingAuthorized({...input,approverId:"p1"}),/distinct/);assert.throws(()=>assertProcurementPostingAuthorized({...input,approvalStatus:"pending"}),/approval/);assert.throws(()=>assertProcurementPostingAuthorized({...input,accountingPeriodStatus:"closed"}),/open/);});

test("three-way matching rejects cumulative over-receipt across multiple GRNs",()=>{
  const second={id:"grn-2",purchaseOrderId:"po-1",receivedOn:"2026-12-09",lines:[{productId:"sku-a",acceptedQuantityMilli:1001,rejectedQuantityMilli:0}]};
  assert.throws(()=>performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt,second],supplierInvoice:invoice}),/Cumulative goods receipts exceed/);
});
test("three-way matching detects invoice line subtotal arithmetic mismatch",()=>{
  const bad={...invoice,subtotalMinor:79999,grossMinor:84999};
  const result=performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:bad});
  assert.equal(result.status,"exception");
  assert.ok(result.exceptions.some(x=>x.code==="INVOICE_LINE_SUBTOTAL_MISMATCH"));
});

test("nonrecoverable tax cannot be capitalized until valuation explicitly includes it",()=>{
  const taxable={...invoice,taxMinor:100,grossMinor:85100};
  const match=performThreeWayMatch({purchaseOrder:po,goodsReceipts:[receipt],supplierInvoice:taxable});
  const valuation=valueReceivedInventory({goodsReceipt:receipt,purchaseOrder:po,freightMinor:5000});
  assert.throws(()=>proposeProcurementJournal({
    match,valuation,sourceDate:"2026-12-08",
    taxTreatment:{status:"approved",recoverable:false,approvedBy:"accountant-1",authorityReference:"verified-policy-ref"},
    accounts:{inventory:"1300",accountsPayable:"2100"},
  }),/Nonrecoverable tax requires/);
});
