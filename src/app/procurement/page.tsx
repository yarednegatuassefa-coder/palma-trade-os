"use client";

import Link from "next/link";

import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";
import { auditSupplierQuotes, summarizeSupplierQuotePrices } from "../../lib/finance/procurement-evidence-audit.mjs";

type Membership={company_id:string;role:string};
type Supplier={id:string;legal_name:string;trading_name:string|null;status:string};
type Product={id:string;name:string;sku:string;unit:string};
type RequestRow={id:string;purpose:string;estimated_total:string|number;currency:string;status:string;created_at:string;requested_by:string|null};
type OrderRow={id:string;order_number:string;order_date:string;expected_date:string|null;status:string;total:string|number;currency:string;supplier_id:string;request_id:string|null};
type QuoteRow={id:string;supplier_id:string;product_id:string;quoted_unit_cost:string|number;currency:string;minimum_order_qty:string|number|null;lead_time_days:number|null;quote_valid_until:string|null;delivery_cost:string|number;source_document:string|null;verified:boolean;created_at:string};
const money=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);
const decimal=(v:string)=>/^\d{1,12}(?:\.\d{1,2})?$/.test(v.trim())&&Number(v)>0;
const addisToday=()=>{
 const parts=new Intl.DateTimeFormat("en-CA",{timeZone:"Africa/Addis_Ababa",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date());
 const part=(type:string)=>parts.find(item=>item.type===type)?.value||"";
 return `${part("year")}-${part("month")}-${part("day")}`;
};

export default function ProcurementPage(){
 const [userId,setUserId]=useState("");
 const [companyId,setCompanyId]=useState("");
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [suppliers,setSuppliers]=useState<Supplier[]>([]);
 const [products,setProducts]=useState<Product[]>([]);
 const [requests,setRequests]=useState<RequestRow[]>([]);
 const [orders,setOrders]=useState<OrderRow[]>([]);
 const [quotes,setQuotes]=useState<QuoteRow[]>([]);
 const [loading,setLoading]=useState(true);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const [requestOpen,setRequestOpen]=useState(false);
 const [supplierOpen,setSupplierOpen]=useState(false);
 const [quoteOpen,setQuoteOpen]=useState(false);
 const requestIdempotencyKey=useRef<string|null>(null);
 const requestSubmitKeys=useRef<Map<string,string>>(new Map());
 const requestDecisionKeys=useRef<Map<string,string>>(new Map());

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setCompanyId("");setSuppliers([]);setProducts([]);setRequests([]);setOrders([]);setQuotes([]);
  try{
   const db=createClient();
   const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
   setUserId(user.id);
   const {data:m,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!m?.length)throw new Error("No active company membership.");
   setMemberships(m);
   const company=selected&&m.some(x=>x.company_id===selected)?selected:m[0].company_id;
   setCompanyId(company);
   const results=await Promise.all([
    db.from("counterparties").select("id,legal_name,trading_name,status").eq("company_id",company).eq("kind","supplier").order("legal_name"),
    db.from("products").select("id,name,sku,unit").eq("company_id",company).eq("active",true).order("name"),
    db.from("purchase_requests").select("id,purpose,estimated_total,currency,status,created_at,requested_by").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("purchase_orders").select("id,order_number,order_date,expected_date,status,total,currency,supplier_id,request_id").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("supplier_quotes").select("id,supplier_id,product_id,quoted_unit_cost,currency,minimum_order_qty,lead_time_days,quote_valid_until,delivery_cost,source_document,verified,created_at").eq("company_id",company).order("created_at",{ascending:false}),
   ]);
   for(const result of results)if(result.error)throw result.error;
   setSuppliers(results[0].data||[]);setProducts(results[1].data||[]);setRequests(results[2].data||[]);setOrders(results[3].data||[]);setQuotes(results[4].data||[]);
  }catch(e){setError(e instanceof Error?e.message:"Unable to load procurement records.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{void load();},[load]);

 async function createRequest(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const purpose=String(form.get("purpose")||"").trim(),amount=String(form.get("estimated_total")||"").trim();
  if(purpose.length<8||purpose.length>1000){setError("Purpose must be between 8 and 1,000 characters.");return;}
  if(!decimal(amount)){setError("Enter a positive ETB estimate with no more than two decimal places.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();requestIdempotencyKey.current??=crypto.randomUUID();const {data:createdRequestId,error:insertError}=await db.rpc("palma_create_purchase_request_authenticated",{p_company_id:companyId,p_actor_id:userId,p_purpose:purpose,p_estimated_total:amount,p_currency:"ETB",p_idempotency_key:requestIdempotencyKey.current});if(insertError)throw insertError;if(!createdRequestId)throw new Error("The procurement command returned no request identifier.");requestIdempotencyKey.current=null;setNotice("Draft purchase request saved. It creates no purchase commitment.");formElement.reset();setRequestOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Purchase request was not saved.");}
  finally{setBusy(false);}
 }
 async function submitRequest(id:string){
  if(busy)return;setBusy(true);setError("");setNotice("");
  try{const db=createClient();const key=requestSubmitKeys.current.get(id)??crypto.randomUUID();requestSubmitKeys.current.set(id,key);const {data:updated,error:updateError}=await db.rpc("palma_submit_purchase_request_authenticated",{p_company_id:companyId,p_actor_id:userId,p_request_id:id,p_idempotency_key:key});if(updateError)throw updateError;if(!updated)throw new Error("The submission command returned no request identifier.");requestSubmitKeys.current.delete(id);setNotice("Request submitted for Founder A review. No order has been placed.");await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Request could not be submitted.");}
  finally{setBusy(false);}
 }
 async function decideRequest(id:string,decision:"approved"|"rejected"){
  if(busy)return;let reason="";
  if(decision==="rejected"){
   const supplied=window.prompt("Reason for rejecting this purchase request (required):");
   if(supplied===null)return;reason=supplied.trim();
   if(!reason){setError("A reason is required to reject a purchase request.");return;}
  }
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const keyName=id+":"+decision;const key=requestDecisionKeys.current.get(keyName)??crypto.randomUUID();requestDecisionKeys.current.set(keyName,key);
   const {data:decidedId,error:decisionError}=await db.rpc("palma_decide_purchase_request_authenticated",{p_company_id:companyId,p_actor_id:userId,p_request_id:id,p_decision:decision,p_reason:reason||null,p_idempotency_key:key});
   if(decisionError)throw decisionError;if(!decidedId)throw new Error("The decision command returned no request identifier.");
   requestDecisionKeys.current.delete(keyName);setNotice(decision==="approved"?"Purchase request approved. No purchase order has been created.":"Purchase request rejected with a recorded reason.");await load(companyId);
  }catch(err){setError(err instanceof Error?err.message:"Purchase request decision failed.");}
  finally{setBusy(false);}
 }
 async function createSupplier(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const legal=String(form.get("legal_name")||"").trim();if(legal.length<2){setError("Enter the supplier's legal or trading identity.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("counterparties").insert({company_id:companyId,kind:"supplier",legal_name:legal,trading_name:String(form.get("trading_name")||"").trim()||null,tin:String(form.get("tin")||"").trim()||null,phone:String(form.get("phone")||"").trim()||null,address:String(form.get("address")||"").trim()||null,status:"prospect"});if(insertError)throw insertError;setNotice("Supplier prospect saved. It is not verified or approved.");formElement.reset();setSupplierOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Supplier prospect was not saved.");}
  finally{setBusy(false);}
 }
 async function createQuote(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const supplierId=String(form.get("supplier_id")||""),productId=String(form.get("product_id")||""),cost=String(form.get("quoted_unit_cost")||"").trim(),freight=String(form.get("delivery_cost")||"0").trim(),minimum=String(form.get("minimum_order_qty")||"").trim(),lead=String(form.get("lead_time_days")||"").trim();
  if(!supplierId||!productId||!decimal(cost)||!/^\d{1,12}(?:\.\d{1,2})?$/.test(freight)){setError("Choose a supplier and product, and enter valid quote and delivery amounts.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("supplier_quotes").insert({company_id:companyId,supplier_id:supplierId,product_id:productId,quoted_unit_cost:cost,currency:"ETB",minimum_order_qty:minimum||null,lead_time_days:lead?Number(lead):null,quote_valid_until:String(form.get("quote_valid_until")||"")||null,delivery_cost:freight,payment_terms:String(form.get("payment_terms")||"").trim()||null,source_document:String(form.get("source_document")||"").trim()||null,verified:false});if(insertError)throw insertError;setNotice("Supplier quote saved as unverified evidence.");formElement.reset();setQuoteOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Supplier quote was not saved.");}
  finally{setBusy(false);}
 }

 const supplierName=(id:string)=>suppliers.find(x=>x.id===id)?.trading_name||suppliers.find(x=>x.id===id)?.legal_name||"Unknown supplier";
 const productName=(id:string)=>products.find(x=>x.id===id)?.name||"Unknown product";
 const quoteAudit=auditSupplierQuotes({quotes,suppliers,products,asOfDate:addisToday()});
 const quoteComparison=summarizeSupplierQuotePrices({quotes,asOfDate:addisToday()});
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / PROCUREMENT</p><h1>Loading company procurement records…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Procurement workspace unavailable</h1><p>{error}</p><a href="/login">Sign in</a></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span> / PROCUREMENT</span></Link><div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}<a href="/accounting">Accounting →</a><a href="/pilot">Commercial fieldwork</a></div></header>
  <section className="module-hero"><p className="eyebrow">AUTHENTICATED · COMPANY-SCOPED</p><h1>Procurement control</h1><p>Supplier evidence, purchase requests and order visibility. Every write uses your authenticated session and existing database permissions.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis"><div><small>Purchase requests</small><b>{requests.length}</b></div><div><small>Supplier prospects</small><b>{suppliers.length}</b></div><div><small>Supplier quotes</small><b>{quotes.length}</b></div><div><small>Purchase orders</small><b>{orders.length}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PROCUREMENT / 01</p><h2>Purchase requests</h2><p>Draft → submitted → Founder A decision. Submission is not an order or spending approval.</p></div><button onClick={()=>setRequestOpen(x=>!x)}>New request +</button></div>
   {requestOpen&&<form className="module-form" onSubmit={createRequest}><label>Purpose / business justification<textarea name="purpose" required minLength={8} maxLength={1000} rows={3}/></label><label>Estimated total (ETB)<input name="estimated_total" inputMode="decimal" placeholder="0.00" required/></label><div className="module-form-actions"><button disabled={busy}>{busy?"Saving…":"Save draft request"}</button><button type="button" className="module-secondary" onClick={()=>setRequestOpen(false)}>Cancel</button></div></form>}
   {requests.length?<div className="module-table-wrap"><table><thead><tr><th>Created</th><th>Purpose</th><th>Estimate</th><th>Status</th><th>Action</th></tr></thead><tbody>{requests.map(r=><tr key={r.id}><td>{new Date(r.created_at).toLocaleDateString()}</td><td>{r.purpose}</td><td>{money(r.estimated_total)}</td><td><span className="module-status">{r.status.replaceAll("_"," ")}</span></td><td>{r.status==="draft"&&r.requested_by===userId?<button className="module-inline" disabled={busy} onClick={()=>void submitRequest(r.id)}>Submit for review</button>:r.status==="submitted"&&r.requested_by!==userId&&memberships.some(m=>m.company_id===companyId&&m.role==="founder_a")?<div className="module-button-row"><button className="module-inline" disabled={busy} onClick={()=>void decideRequest(r.id,"approved")}>Approve</button><button className="module-inline module-secondary" disabled={busy} onClick={()=>void decideRequest(r.id,"rejected")}>Reject</button></div>:<span className="module-muted">—</span>}</td></tr>)}</tbody></table></div>:<div className="module-empty">No purchase requests yet. Create a draft with a clear business purpose and estimate.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PROCUREMENT / 02</p><h2>Suppliers and quotations</h2><p>Prospects and written quotations are evidence records. Verification remains a separate human control.</p></div><div className="module-button-row"><button className="module-secondary" onClick={()=>setSupplierOpen(x=>!x)}>Add supplier</button><button onClick={()=>setQuoteOpen(x=>!x)} disabled={!suppliers.length||!products.length}>Record quote +</button></div></div>
   {supplierOpen&&<form className="module-form module-form-grid" onSubmit={createSupplier}><label>Legal / registered name<input name="legal_name" required/></label><label>Trading name<input name="trading_name"/></label><label>TIN (if verified)<input name="tin"/></label><label>Phone<input name="phone"/></label><label className="module-span">Address<input name="address"/></label><div className="module-form-actions module-span"><button disabled={busy}>Save supplier prospect</button><button type="button" className="module-secondary" onClick={()=>setSupplierOpen(false)}>Cancel</button></div></form>}
   {quoteOpen&&<form className="module-form module-form-grid" onSubmit={createQuote}><label>Supplier<select name="supplier_id" required><option value="">Choose supplier…</option>{suppliers.map(s=><option key={s.id} value={s.id}>{s.trading_name||s.legal_name}</option>)}</select></label><label>Product<select name="product_id" required><option value="">Choose product…</option>{products.map(p=><option key={p.id} value={p.id}>{p.name} · {p.sku}</option>)}</select></label><label>Quoted unit cost (ETB)<input name="quoted_unit_cost" inputMode="decimal" required/></label><label>Delivery cost (ETB)<input name="delivery_cost" inputMode="decimal" defaultValue="0"/></label><label>Minimum order quantity<input name="minimum_order_qty" inputMode="decimal"/></label><label>Lead time (days)<input name="lead_time_days" type="number" min="0" step="1"/></label><label>Quote valid until<input name="quote_valid_until" type="date"/></label><label>Payment terms<input name="payment_terms"/></label><label className="module-span">Source document / reference<input name="source_document"/></label><div className="module-form-actions module-span"><button disabled={busy}>Save unverified quote</button><button type="button" className="module-secondary" onClick={()=>setQuoteOpen(false)}>Cancel</button></div></form>}
   <div className="module-subhead"><h3>Supplier register <small>{suppliers.length}</small></h3></div>
   {suppliers.length?<div className="module-table-wrap"><table><thead><tr><th>Supplier</th><th>Trading name</th><th>Status</th></tr></thead><tbody>{suppliers.map(s=><tr key={s.id}><td>{s.legal_name}</td><td>{s.trading_name||"—"}</td><td><span className="module-status">{s.status}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No supplier prospects. Do not invent supplier identities or verification status.</div>}
   <div className="module-subhead"><h3>Quotation register <small>{quotes.length}</small></h3></div>
   {quotes.length?<div className="module-table-wrap"><table><thead><tr><th>Supplier</th><th>Product</th><th>Unit cost</th><th>MOQ</th><th>Lead time</th><th>Validity</th><th>Verification</th></tr></thead><tbody>{quotes.map(q=><tr key={q.id}><td>{supplierName(q.supplier_id)}</td><td>{productName(q.product_id)}</td><td>{money(q.quoted_unit_cost)}</td><td>{q.minimum_order_qty??"—"}</td><td>{q.lead_time_days??"—"}</td><td>{q.quote_valid_until||"—"}</td><td><span className="module-status">{q.verified?"Verified":"Unverified"}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No supplier quotations recorded.</div>}
   <div className="module-boundary">
    <b>Supplier evidence audit · read-only</b>
    <p>Checks the currently loaded quotations as of {addisToday()}. It identifies missing or expired evidence fields; it does not verify suppliers, rank offers, recommend a purchase or authorize spending.</p>
    <div className="module-kpis">
      <div><small>Quotes assessed</small><b>{quoteAudit.quoteCount}</b></div>
      <div><small>Quotes with gaps</small><b>{quoteAudit.affectedQuoteCount}</b></div>
      <div><small>Blocking gaps</small><b>{quoteAudit.blockingCount}</b></div>
      <div><small>Review items</small><b>{quoteAudit.reviewCount}</b></div>
     </div>
     {quoteAudit.issues.length ? <div className="module-table-wrap"><table><thead><tr><th>Supplier</th><th>Product</th><th>Evidence gap</th><th>Severity</th></tr></thead><tbody>{quoteAudit.issues.slice(0,25).map(issue=><tr key={issue.quoteId+":"+issue.code}><td>{supplierName(issue.supplierId)}</td><td>{productName(issue.productId)}</td><td>{issue.message}</td><td><span className="module-status">{issue.severity}</span></td></tr>)}</tbody></table>{quoteAudit.issues.length>25&&<p className="module-hint">Showing 25 of {quoteAudit.issueCount} evidence gaps.</p>}</div> : <div className="module-empty">{quoteAudit.quoteCount?"No field-level gaps found in the loaded quotations. Human verification is still required.":"No quotations are available to audit yet."}</div>}
   </div>
   <div className="module-boundary">
    <b>Quoted unit-price dispersion · read-only</b>
    <p>Compares the newest current ETB quotation per supplier for each product. Expired, undated, non-ETB and invalid-price records are excluded. Unverified quotations remain visible in the comparison and are counted separately. This is descriptive price evidence, not a supplier ranking or purchase recommendation.</p>
    {quoteComparison.groups.length ? <div className="module-table-wrap"><table><thead><tr><th>Product</th><th>Suppliers</th><th>Current quotes</th><th>ETB / unit range</th><th>Spread</th><th>Unverified</th></tr></thead><tbody>{quoteComparison.groups.map(group=><tr key={group.productId}><td>{productName(group.productId)}</td><td>{group.supplierCount}</td><td>{group.comparableQuoteCount}</td><td>{group.minimumUnitPriceMinor===null?"—":money(Number(group.minimumUnitPriceMinor)/100)+" – "+money(Number(group.maximumUnitPriceMinor)/100)}</td><td>{group.comparisonReady?money(Number(group.spreadMinor)/100)+" · "+group.spreadPercent:"Insufficient suppliers"}</td><td>{group.unverifiedCount}</td></tr>)}</tbody></table></div> : <div className="module-empty">No product-linked quotations are available for comparison.</div>}
    <p className="module-hint">{quoteComparison.comparableProductCount} product groups have quotes from at least two distinct suppliers. The comparison uses only the currently loaded company-scoped records as of {addisToday()}.</p>
   </div>
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PROCUREMENT / 03</p><h2>Purchase orders</h2><p>Existing order headers are visible, but order-line persistence and receiving are not yet implemented.</p></div></div>
   {orders.length?<div className="module-table-wrap"><table><thead><tr><th>Order</th><th>Supplier</th><th>Date</th><th>Expected</th><th>Total</th><th>Status</th></tr></thead><tbody>{orders.map(o=><tr key={o.id}><td>{o.order_number}</td><td>{supplierName(o.supplier_id)}</td><td>{o.order_date}</td><td>{o.expected_date||"—"}</td><td>{money(o.total)}</td><td><span className="module-status">{o.status.replaceAll("_"," ")}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No purchase orders. PO creation is intentionally withheld until line items, goods receipts and supplier-invoice matching are persisted.</div>}
   <div className="module-boundary"><b>Next engineering gate</b><p>The production schema currently has no purchase-order line items, goods-receipt headers or lines, supplier-invoice headers or lines, or three-way-match records. This screen does not simulate them. They must be added with tenant-scoped RLS, immutable receipt evidence, idempotent inventory movements and server-enforced approval transitions before PO approval is enabled.</p></div>
  </section>
  <footer className="module-footer">PALMA · PROCUREMENT CONTROL · AUTHENTICATED DATABASE SESSION</footer>
 </main>;
}
