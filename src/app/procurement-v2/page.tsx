"use client";

const PROCUREMENT_V2_ENABLED = process.env.NEXT_PUBLIC_PALMA_PROCUREMENT_V2_ENABLED === "true";

import Link from "next/link";

import { useCallback, useEffect, useState, type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";
import { auditSupplierQuotes, summarizeSupplierQuotePrices } from "../../lib/finance/procurement-evidence-audit.mjs";
import PurchasingPolicyPanel from "./purchasing-policy-panel";

function addisToday():string{return new Intl.DateTimeFormat("en-CA",{timeZone:"Africa/Addis_Ababa"}).format(new Date());}

type Membership={company_id:string;role:string};
type Supplier={id:string;legal_name:string;trading_name:string|null;status:string};
type SupplierMaster={id:string;supplier_code:string;legal_name:string;trading_name:string|null;status:string};
type Product={id:string;name:string;sku:string;unit:string};
type Envelope={id:string;initiative_key:string;initiative_name:string;scope_description:string;approved_budget:string|number;status:string;valid_from:string;valid_until:string|null};
type CommitmentGroup={id:string;authority_envelope_id:string;group_key:string;purpose:string;approved_budget:string|number;status:string};
type RequestRow={id:string;purpose:string;estimated_total:string|number;currency:string;status:string;created_at:string;requested_by:string|null;authority_envelope_id:string;commitment_group_id:string|null};
type OrderRow={id:string;order_number:string;order_date:string;expected_date:string|null;status:string;total:string|number;currency:string;supplier_id:string;request_id:string|null;commitment_group_id:string|null};
type POLineDraft={product_id:string;ordered_quantity:string;unit_price:string};
type PurchaseOrderLine={id:string;purchase_order_id:string;product_id:string;ordered_quantity:string|number;unit_price:string|number;line_total:string|number};
type QuoteRow={id:string;supplier_id:string;product_id:string;quoted_unit_cost:string|number;currency:string;minimum_order_qty:string|number|null;lead_time_days:number|null;quote_valid_until:string|null;delivery_cost:string|number;source_document:string|null;verified:boolean;created_at:string};
const money=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);
const decimal=(v:string)=>/^\d{1,12}(?:\.\d{1,2})?$/.test(v.trim())&&Number(v)>0;

export default function ProcurementPage(){
 const [userId,setUserId]=useState("");
 const [companyId,setCompanyId]=useState("");
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [suppliers,setSuppliers]=useState<Supplier[]>([]);
 const [supplierMasters,setSupplierMasters]=useState<SupplierMaster[]>([]);
 const [products,setProducts]=useState<Product[]>([]);
 const [requests,setRequests]=useState<RequestRow[]>([]);
 const [envelopes,setEnvelopes]=useState<Envelope[]>([]);
 const [commitmentGroups,setCommitmentGroups]=useState<CommitmentGroup[]>([]);
 const [requestGroupSelections,setRequestGroupSelections]=useState<Record<string,string>>({});
 const [orders,setOrders]=useState<OrderRow[]>([]);
 const [purchaseOrderLines,setPurchaseOrderLines]=useState<PurchaseOrderLine[]>([]);
 const [quotes,setQuotes]=useState<QuoteRow[]>([]);
 const [loading,setLoading]=useState(true);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const [requestOpen,setRequestOpen]=useState(false);
 const [envelopeOpen,setEnvelopeOpen]=useState(false);
 const [groupOpen,setGroupOpen]=useState(false);
 const [supplierOpen,setSupplierOpen]=useState(false);
 const [supplierMasterOpen,setSupplierMasterOpen]=useState(false);
 const [quoteOpen,setQuoteOpen]=useState(false);
 const [purchaseOrderOpen,setPurchaseOrderOpen]=useState(false);
 const [poLines,setPoLines]=useState<POLineDraft[]>([{product_id:"",ordered_quantity:"1",unit_price:""}]);

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setCompanyId("");setSuppliers([]);setSupplierMasters([]);setProducts([]);setRequests([]);setOrders([]);setPurchaseOrderLines([]);setQuotes([]);setEnvelopes([]);setCommitmentGroups([]);setRequestGroupSelections({});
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
    db.from("purchase_requests").select("id,purpose,estimated_total,currency,status,created_at,requested_by,authority_envelope_id,commitment_group_id").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("purchase_orders").select("id,order_number,order_date,expected_date,status,total,currency,supplier_id,request_id,commitment_group_id").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("supplier_quotes").select("id,supplier_id,product_id,quoted_unit_cost,currency,minimum_order_qty,lead_time_days,quote_valid_until,delivery_cost,source_document,verified,created_at").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("purchase_authority_envelopes").select("id,initiative_key,initiative_name,scope_description,approved_budget,status,valid_from,valid_until").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("purchase_commitment_groups").select("id,authority_envelope_id,group_key,purpose,approved_budget,status").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("suppliers").select("id,supplier_code,legal_name,trading_name,status").eq("company_id",company).order("legal_name"),
    db.from("purchase_order_lines").select("id,purchase_order_id,product_id,ordered_quantity,unit_price,line_total").eq("company_id",company).order("line_number"),
   ]);
   for(const result of results)if(result.error)throw result.error;
   setSuppliers(results[0].data||[]);setProducts(results[1].data||[]);setRequests(results[2].data||[]);setOrders(results[3].data||[]);setQuotes(results[4].data||[]);setEnvelopes(results[5].data||[]);setCommitmentGroups(results[6].data||[]);setSupplierMasters(results[7].data||[]);setPurchaseOrderLines(results[8].data||[]);
  }catch(e){setError(e instanceof Error?e.message:"Unable to load procurement records.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{if(PROCUREMENT_V2_ENABLED)void load();},[load]);

 async function createCommitmentGroup(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;
  if(memberships.find(x=>x.company_id===companyId)?.role!=="founder_a"){setError("Only Founder A may establish related-transaction groups.");return;}
  const formElement=e.currentTarget;const form=new FormData(formElement);
  const envelopeId=String(form.get("authority_envelope_id")||"");
  const key=String(form.get("group_key")||"").trim().toLowerCase();
  const purpose=String(form.get("purpose")||"").trim();
  const budget=String(form.get("approved_budget")||"").trim();
  const envelope=envelopes.find(x=>x.id===envelopeId&&x.status==="active");
  if(!envelope||!/^[a-z0-9][a-z0-9_-]{2,79}$/.test(key)||purpose.length<8||purpose.length>500||
    !decimal(budget)||Number(budget)>Number(envelope.approved_budget)){
    setError("Choose an active initiative and enter a unique group key, clear purpose and budget within its approved ceiling.");return;
  }
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("purchase_commitment_groups").insert({
    company_id:companyId,authority_envelope_id:envelopeId,group_key:key,purpose,approved_budget:budget,currency:"ETB",status:"active",created_by:userId
  });if(insertError)throw insertError;setNotice("Related-transaction group established by Founder A. Founder B approvals will aggregate all commitments assigned to this group.");formElement.reset();setGroupOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Related-transaction group was not created.");}
  finally{setBusy(false);}
 }
 async function createRequest(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const purpose=String(form.get("purpose")||"").trim(),amount=String(form.get("estimated_total")||"").trim(),envelopeId=String(form.get("authority_envelope_id")||"");
  const commitmentGroupId=memberships.find(x=>x.company_id===companyId)?.role==="founder_a"?String(form.get("commitment_group_id")||"")||null:null;
  if(purpose.length<8||purpose.length>1000){setError("Purpose must be between 8 and 1,000 characters.");return;}
  if(!envelopeId||!envelopes.some(x=>x.id===envelopeId&&x.status==="active")){setError("Choose an active Founder A-approved initiative envelope.");return;}
  if(!decimal(amount)){setError("Enter a positive ETB estimate with no more than two decimal places.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("purchase_requests").insert({company_id:companyId,requested_by:userId,purpose,estimated_total:amount,currency:"ETB",status:"draft",authority_envelope_id:envelopeId,commitment_group_id:commitmentGroupId});if(insertError)throw insertError;setNotice("Draft purchase request saved. It creates no purchase commitment.");formElement.reset();setRequestOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Purchase request was not saved.");}
  finally{setBusy(false);}
 }
 async function createEnvelope(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;
  if(memberships.find(x=>x.company_id===companyId)?.role!=="founder_a"){setError("Only Founder A can establish purchasing authority envelopes.");return;}
  const formElement=e.currentTarget;const form=new FormData(formElement);
  const key=String(form.get("initiative_key")||"").trim().toLowerCase();
  const name=String(form.get("initiative_name")||"").trim();
  const scope=String(form.get("scope_description")||"").trim();
  const budget=String(form.get("approved_budget")||"").trim();
  if(!/^[a-z0-9][a-z0-9_-]{2,79}$/.test(key)||name.length<3||scope.length<10||!decimal(budget)){setError("Enter a unique initiative key, meaningful scope and positive ETB budget.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("purchase_authority_envelopes").insert({company_id:companyId,initiative_key:key,initiative_name:name,scope_description:scope,currency:"ETB",approved_budget:budget,status:"active",valid_until:String(form.get("valid_until")||"")||null,created_by:userId});if(insertError)throw insertError;setNotice("Purchasing authority envelope established. Related requests and orders must use this initiative.");formElement.reset();setEnvelopeOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Authority envelope was not created.");}
  finally{setBusy(false);}
 }
 async function submitRequest(id:string){
  if(busy)return;setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data:updated,error:updateError}=await db.from("purchase_requests").update({status:"submitted"}).eq("id",id).eq("company_id",companyId).eq("requested_by",userId).eq("status","draft").select("id").maybeSingle();if(updateError)throw updateError;if(!updated)throw new Error("No matching draft request was updated. Refresh and verify its current status.");setNotice("Request submitted for Founder A review. No order has been placed.");await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Request could not be submitted.");}
  finally{setBusy(false);}
 }
 async function decideRequest(id:string,status:"approved"|"rejected"){
  if(busy||memberships.find(x=>x.company_id===companyId)?.role!=="founder_a")return;
  const request=requests.find(x=>x.id===id);
  const groupId=requestGroupSelections[id]||request?.commitment_group_id||"";
  if(status==="approved"&&(!groupId||!commitmentGroups.some(g=>g.id===groupId&&g.authority_envelope_id===request?.authority_envelope_id&&g.status==="active"))){
    setError("Assign an active Founder A-approved related-transaction group before approving this request.");return;
  }
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data:updated,error:updateError}=await db.from("purchase_requests").update({
    status,commitment_group_id:status==="approved"?groupId:request?.commitment_group_id||null,
    approval_notes:status==="approved"?"Approved by Founder A in Palma procurement workspace.":"Rejected by Founder A in Palma procurement workspace."
   }).eq("id",id).eq("company_id",companyId).eq("status","submitted").select("id").maybeSingle();
   if(updateError)throw updateError;if(!updated)throw new Error("No matching submitted request was updated. Refresh and verify its current status.");
   setNotice(status==="approved"?"Purchase request approved and assigned to its related-transaction group. A purchase order has not yet been created.":"Purchase request rejected.");await load(companyId);
  }catch(err){setError(err instanceof Error?err.message:"Purchase request decision could not be saved.");}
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
 async function createPurchaseOrder(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const requestId=String(form.get("request_id")||"");
  const supplierId=String(form.get("supplier_id")||"");
  const orderNumber=String(form.get("order_number")||"").trim().toUpperCase();
  const orderDate=String(form.get("order_date")||"");
  const expectedDate=String(form.get("expected_date")||"")||null;
  const deliveryCost=String(form.get("delivery_cost")||"0").trim();
  const taxAmount=String(form.get("tax_amount")||"0").trim();
  const validLines=poLines.filter(line=>line.product_id&&/^\\d{1,9}(?:\\.\\d{1,3})?$/.test(line.ordered_quantity.trim())&&Number(line.ordered_quantity)>0&&decimal(line.unit_price));
  if(!requestId||!supplierId||orderNumber.length<3||orderNumber.length>80||!orderDate||
    (expectedDate!==null&&expectedDate<orderDate)||
    !/^\d{1,12}(?:\.\d{1,2})?$/.test(deliveryCost)||Number(deliveryCost)<0||
    !/^\d{1,12}(?:\.\d{1,2})?$/.test(taxAmount)||Number(taxAmount)<0||
    validLines.length!==poLines.length||validLines.length===0){
    setError("Complete the approved request, active supplier, order dates, non-negative charges and every PO line.");return;
  }
  if(!requests.some(r=>r.id===requestId&&r.status==="approved")){setError("A purchase order can only be created from an approved request.");return;}
  if(!supplierMasters.some(s=>s.id===supplierId&&s.status==="active")){setError("Choose an active supplier master record.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:rpcError}=await db.rpc("create_purchase_order_with_lines",{
    p_request_id:requestId,p_supplier_id:supplierId,p_order_number:orderNumber,p_order_date:orderDate,
    p_expected_date:expectedDate,p_delivery_cost:deliveryCost,p_tax_amount:taxAmount,
    p_lines:validLines.map(line=>({product_id:line.product_id,ordered_quantity:line.ordered_quantity,unit_price:line.unit_price}))
  });if(rpcError)throw rpcError;
  setNotice("Purchase order and all line items were saved atomically as a draft. It is not approved or dispatched.");
  setPurchaseOrderOpen(false);setPoLines([{product_id:"",ordered_quantity:"1",unit_price:""}]);formElement.reset();await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Purchase order was not created.");}
  finally{setBusy(false);}
 }
 async function approvePurchaseOrder(id:string){
  if(busy)return;const role=memberships.find(m=>m.company_id===companyId)?.role;
  if(role!=="founder_a"&&role!=="founder_b"){setError("Only Founder A or Founder B may approve a purchase order.");return;}
  const order=orders.find(o=>o.id===id);
  if(role==="founder_b"&&!order?.commitment_group_id){setError("Founder B approval requires a Founder A-assigned related-transaction group.");return;}
  if(!window.confirm("Approve purchase order "+(order?.order_number||"")+" for "+money(order?.total||0)+"? Server-side initiative and delegated authority limits will be checked."))return;
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("purchase_orders").update({status:"approved"}).eq("id",id).eq("company_id",companyId).in("status",["draft","pending_approval"]).select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Purchase order was not approved. Refresh and check its status and line totals.");
   setNotice("Purchase order approved under the server-enforced initiative and delegated authority limits.");await load(companyId);
  }catch(err){setError(err instanceof Error?err.message:"Purchase order approval failed.");}
  finally{setBusy(false);}
 }
 async function createSupplierMaster(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const formElement=e.currentTarget;const form=new FormData(formElement);
  const code=String(form.get("supplier_code")||"").trim().toUpperCase();
  const legal=String(form.get("legal_name")||"").trim();
  if(!/^[A-Z0-9][A-Z0-9_-]{1,39}$/.test(code)||legal.length<2||legal.length>200){setError("Enter a unique supplier code and legal name (2–200 characters).");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("suppliers").insert({
    company_id:companyId,supplier_code:code,legal_name:legal,
    trading_name:String(form.get("trading_name")||"").trim()||null,
    tax_identifier:String(form.get("tax_identifier")||"").trim()||null,
    phone:String(form.get("phone")||"").trim()||null,
    address:String(form.get("address")||"").trim()||null,
    default_payment_terms_days:Number(form.get("payment_terms_days")||0),status:"pending_review",created_by:userId
  });if(insertError)throw insertError;setNotice("Supplier master record created in pending review. Only Founder A or Finance can approve it for operational use.");formElement.reset();setSupplierMasterOpen(false);await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Supplier master record was not created.");}
  finally{setBusy(false);}
 }
 async function approveSupplierMaster(id:string){
  if(busy)return;
  const role=memberships.find(m=>m.company_id===companyId)?.role;
  if(role!=="founder_a"&&role!=="finance"){setError("Only Founder A or Finance may approve a supplier master record.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:updateError}=await db.from("suppliers").update({status:"active"}).eq("id",id).eq("company_id",companyId).eq("status","pending_review");if(updateError)throw updateError;setNotice("Supplier status approved by an authorised reviewer. Verify source documents separately and retain the evidence record.");await load(companyId);}
  catch(err){setError(err instanceof Error?err.message:"Supplier approval was not recorded.");}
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
 const orderSupplierName=(id:string)=>supplierMasters.find(x=>x.id===id)?.trading_name||supplierMasters.find(x=>x.id===id)?.legal_name||"Unknown supplier";
 const quoteAudit=auditSupplierQuotes({quotes,suppliers,products,asOfDate:addisToday()});
 const quoteComparison=summarizeSupplierQuotePrices({quotes,asOfDate:addisToday()});
 if(!PROCUREMENT_V2_ENABLED)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / PROCUREMENT V2</p><h1>Advanced procurement is not activated.</h1><p>This workspace requires reviewed migrations in staging and production, followed by an authorised feature-flag release. The current production procurement workspace remains available.</p><Link href="/">Return to workspace</Link></section></main>;
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / PROCUREMENT</p><h1>Loading company procurement records…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Procurement workspace unavailable</h1><p>{error}</p><a href="/login">Sign in</a></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span> / PROCUREMENT</span></Link><div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}<a href="/receiving">Goods receiving →</a><a href="/payables">Accounts payable →</a><a href="/accounting">Accounting →</a><a href="/pilot">Commercial fieldwork</a></div></header>
  <section className="module-hero"><p className="eyebrow">AUTHENTICATED · COMPANY-SCOPED</p><h1>Procurement control</h1><p>Supplier evidence, purchase requests and order visibility. Every write uses your authenticated session and existing database permissions.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis"><div><small>Authority envelopes</small><b>{envelopes.length}</b></div><div><small>Purchase requests</small><b>{requests.length}</b></div><div><small>Supplier prospects</small><b>{suppliers.length}</b></div><div><small>Supplier quotes</small><b>{quotes.length}</b></div><div><small>Purchase orders</small><b>{orders.length}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">GOVERNANCE / 00</p><h2>Purchasing authority envelopes</h2><p>Founder A defines each initiative, scope and total approved budget. Related requests and orders must share the same envelope; Founder B cannot create or split envelopes.</p></div>{memberships.find(x=>x.company_id===companyId)?.role==="founder_a"&&<button onClick={()=>setEnvelopeOpen(x=>!x)}>New approved initiative +</button>}</div>
   {envelopeOpen&&<form className="module-form module-form-grid" onSubmit={createEnvelope}><label>Initiative key<input name="initiative_key" required pattern="[a-z0-9][a-z0-9_-]{2,79}" placeholder="warehouse-replenishment"/></label><label>Initiative name<input name="initiative_name" required minLength={3}/></label><label className="module-span">Approved scope<textarea name="scope_description" required minLength={10} rows={3}/></label><label>Approved budget (ETB)<input name="approved_budget" inputMode="decimal" required/></label><label>Valid until (optional)<input name="valid_until" type="date"/></label><div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Establish authority envelope"}</button><button type="button" className="module-secondary" onClick={()=>setEnvelopeOpen(false)}>Cancel</button></div></form>}
   {envelopes.length?<div className="module-table-wrap"><table><thead><tr><th>Initiative</th><th>Scope</th><th>Budget</th><th>Validity</th><th>Status</th></tr></thead><tbody>{envelopes.map(e=><tr key={e.id}><td><b>{e.initiative_name}</b><br/><small>{e.initiative_key}</small></td><td>{e.scope_description}</td><td>{money(e.approved_budget)}</td><td>{e.valid_from} – {e.valid_until||"open-ended"}</td><td><span className="module-status">{e.status}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No approved purchasing initiatives. Founder A must establish an initiative and budget before purchase requests can be submitted.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">DELEGATED AUTHORITY / RELATED TRANSACTIONS</p><h2>Commitment groups</h2><p>Founder A defines which requests belong to one related purchase. Founder B approvals aggregate across the group, not across every unrelated purchase in an initiative.</p></div><button onClick={()=>setGroupOpen(v=>!v)} disabled={memberships.find(x=>x.company_id===companyId)?.role!=="founder_a"}>{groupOpen?"Close":"Create commitment group +"}</button></div>
   {groupOpen&&<form className="module-form module-form-grid" onSubmit={createCommitmentGroup}><label>Initiative<select name="authority_envelope_id" required defaultValue=""><option value="">Choose initiative…</option>{envelopes.filter(e=>e.status==="active").map(e=><option key={e.id} value={e.id}>{e.initiative_name} · {money(e.approved_budget)}</option>)}</select></label><label>Group key<input name="group_key" required pattern="[a-z0-9][a-z0-9_-]{2,79}" placeholder="warehouse-replenishment"/></label><label>Group budget (ETB)<input name="approved_budget" required inputMode="decimal"/></label><label className="module-span">Related purchase purpose<textarea name="purpose" required minLength={8} maxLength={500} rows={2}/></label><div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Create group"}</button><button type="button" className="module-secondary" onClick={()=>setGroupOpen(false)}>Cancel</button></div></form>}
   {commitmentGroups.length?<div className="module-table-wrap"><table><thead><tr><th>Group</th><th>Initiative</th><th>Related purpose</th><th>Budget</th><th>Status</th></tr></thead><tbody>{commitmentGroups.map(g=><tr key={g.id}><td>{g.group_key}</td><td>{envelopes.find(e=>e.id===g.authority_envelope_id)?.initiative_name||"Unknown initiative"}</td><td>{g.purpose}</td><td>{money(g.approved_budget)}</td><td><span className="module-status">{g.status}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No related-transaction groups have been established. Founder A must define a group before Founder B can approve a purchase order.</div>}
  </section>
  <PurchasingPolicyPanel companyId={companyId} role={memberships.find(x=>x.company_id===companyId)?.role}/>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PROCUREMENT / 01</p><h2>Purchase requests</h2><p>Draft → submitted → Founder A decision. Submission is not an order or spending approval.</p></div><button onClick={()=>setRequestOpen(x=>!x)}>New request +</button></div>
   {requestOpen&&<form className="module-form" onSubmit={createRequest}><label>Approved initiative<select name="authority_envelope_id" required><option value="">Choose initiative…</option>{envelopes.filter(x=>x.status==="active").map(x=><option key={x.id} value={x.id}>{x.initiative_name} · {money(x.approved_budget)}</option>)}</select></label><label>Purpose / business justification<textarea name="purpose" required minLength={8} maxLength={1000} rows={3}/></label><label>Estimated total (ETB)<input name="estimated_total" inputMode="decimal" placeholder="0.00" required/></label>{memberships.find(x=>x.company_id===companyId)?.role==="founder_a"&&<label>Related-transaction group (optional)<select name="commitment_group_id" defaultValue=""><option value="">Assign at approval</option>{commitmentGroups.filter(g=>g.status==="active").map(g=><option key={g.id} value={g.id}>{g.group_key} · {money(g.approved_budget)}</option>)}</select></label>}<div className="module-form-actions"><button disabled={busy}>{busy?"Saving…":"Save draft request"}</button><button type="button" className="module-secondary" onClick={()=>setRequestOpen(false)}>Cancel</button></div></form>}
   {requests.length?<div className="module-table-wrap"><table><thead><tr><th>Created</th><th>Initiative</th><th>Purpose</th><th>Estimate</th><th>Related group</th><th>Status</th><th>Action</th></tr></thead><tbody>{requests.map(r=><tr key={r.id}><td>{new Date(r.created_at).toLocaleDateString()}</td><td>{envelopes.find(x=>x.id===r.authority_envelope_id)?.initiative_name||"Unknown initiative"}</td><td>{r.purpose}</td><td>{money(r.estimated_total)}</td><td>{commitmentGroups.find(g=>g.id===r.commitment_group_id)?.group_key||"Not assigned"}</td><td><span className="module-status">{r.status.replaceAll("_"," ")}</span></td><td>{r.status==="draft"&&r.requested_by===userId?<button className="module-inline" disabled={busy} onClick={()=>void submitRequest(r.id)}>Submit for review</button>:r.status==="submitted"&&memberships.find(x=>x.company_id===companyId)?.role==="founder_a"?<div className="module-button-row"><select aria-label={"Related transaction group for "+r.purpose} value={requestGroupSelections[r.id]||r.commitment_group_id||""} onChange={e=>setRequestGroupSelections(v=>({...v,[r.id]:e.target.value}))}><option value="">Choose group…</option>{commitmentGroups.filter(g=>g.status==="active"&&g.authority_envelope_id===r.authority_envelope_id).map(g=><option key={g.id} value={g.id}>{g.group_key} · {money(g.approved_budget)}</option>)}</select><button className="module-inline" disabled={busy} onClick={()=>void decideRequest(r.id,"approved")}>Approve</button><button className="module-inline module-secondary" disabled={busy} onClick={()=>void decideRequest(r.id,"rejected")}>Reject</button></div>:<span className="module-muted">—</span>}</td></tr>)}</tbody></table></div>:<div className="module-empty">No purchase requests yet. Create a draft with a clear business purpose and estimate.</div>}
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
    <div className="module-kpis"><div><small>Quotes assessed</small><b>{quoteAudit.quoteCount}</b></div><div><small>Quotes with gaps</small><b>{quoteAudit.affectedQuoteCount}</b></div><div><small>Blocking gaps</small><b>{quoteAudit.blockingCount}</b></div><div><small>Review items</small><b>{quoteAudit.reviewCount}</b></div></div>
    {quoteAudit.issues.length ? <div className="module-table-wrap"><table><thead><tr><th>Supplier</th><th>Product</th><th>Evidence gap</th><th>Severity</th></tr></thead><tbody>{quoteAudit.issues.slice(0,25).map(issue=><tr key={issue.quoteId+":"+issue.code}><td>{supplierName(issue.supplierId)}</td><td>{productName(issue.productId)}</td><td>{issue.message}</td><td><span className="module-status">{issue.severity}</span></td></tr>)}</tbody></table>{quoteAudit.issues.length>25&&<p className="module-hint">Showing 25 of {quoteAudit.issueCount} evidence gaps.</p>}</div> : <div className="module-empty">{quoteAudit.quoteCount?"No field-level gaps found in the loaded quotations. Human verification is still required.":"No quotations are available to audit yet."}</div>}
   </div>
   <div className="module-boundary">
    <b>Quoted unit-price dispersion · read-only</b>
    <p>Compares the newest current ETB quotation per supplier for each product. Expired, undated, non-ETB and invalid-price records are excluded. Unverified quotations remain visible in the comparison and are counted separately. This is descriptive price evidence, not a supplier ranking or purchase recommendation.</p>
    {quoteComparison.groups.length ? <div className="module-table-wrap"><table><thead><tr><th>Product</th><th>Suppliers</th><th>Current quotes</th><th>ETB / unit range</th><th>Spread</th><th>Unverified</th></tr></thead><tbody>{quoteComparison.groups.map(group=><tr key={group.productId}><td>{productName(group.productId)}</td><td>{group.supplierCount}</td><td>{group.comparableQuoteCount}</td><td>{group.minimumUnitPriceMinor===null?"—":money(Number(group.minimumUnitPriceMinor)/100)+" – "+money(Number(group.maximumUnitPriceMinor)/100)}</td><td>{group.comparisonReady?money(Number(group.spreadMinor)/100)+" · "+group.spreadPercent:"Insufficient suppliers"}</td><td>{group.unverifiedCount}</td></tr>)}</tbody></table></div> : <div className="module-empty">No product-linked quotations are available for comparison.</div>}
    <p className="module-hint">{quoteComparison.comparableProductCount} product groups have quotes from at least two distinct suppliers. The comparison uses only the currently loaded company-scoped records as of {addisToday()}.</p>
   </div>
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">SUPPLIER MASTER / 02A</p><h2>Operational supplier records</h2><p>These company-scoped supplier IDs are used by purchase orders and accounts payable. A prospect or quotation record is not automatically an operational supplier.</p></div><button onClick={()=>setSupplierMasterOpen(v=>!v)}>{supplierMasterOpen?"Close":"Create supplier master +"}</button></div>
   {supplierMasterOpen&&<form className="module-form module-form-grid" onSubmit={createSupplierMaster}><label>Supplier code<input name="supplier_code" required pattern="[A-Za-z0-9][A-Za-z0-9_-]{1,39}" placeholder="SUP-0001"/></label><label>Legal / registered name<input name="legal_name" required minLength={2} maxLength={200}/></label><label>Trading name<input name="trading_name"/></label><label>Tax identifier / TIN<input name="tax_identifier"/></label><label>Phone<input name="phone"/></label><label>Default payment terms (days)<input name="payment_terms_days" type="number" min="0" max="365" step="1" defaultValue="0"/></label><label className="module-span">Address<input name="address"/></label><div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Create supplier record"}</button><button type="button" className="module-secondary" onClick={()=>setSupplierMasterOpen(false)}>Cancel</button></div></form>}
   {supplierMasters.length?<div className="module-table-wrap"><table><thead><tr><th>Code</th><th>Legal name</th><th>Trading name</th><th>Status</th></tr></thead><tbody>{supplierMasters.map(s=><tr key={s.id}><td>{s.supplier_code}</td><td>{s.legal_name}</td><td>{s.trading_name||"—"}</td><td><span className="module-status">{s.status.replaceAll("_"," ")}</span> {s.status==="pending_review"&&(memberships.find(m=>m.company_id===companyId)?.role==="founder_a"||memberships.find(m=>m.company_id===companyId)?.role==="finance")&&<button className="module-inline" disabled={busy} onClick={()=>void approveSupplierMaster(s.id)}>Approve identity review</button>}</td></tr>)}</tbody></table></div>:<div className="module-empty">No operational supplier master records. Create a company-scoped supplier record before creating purchase orders or supplier invoices.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PROCUREMENT / 03</p><h2>Purchase orders</h2><p>Create a draft from an approved request. Header and line items are created atomically; approval rechecks the initiative budget and Founder B limits.</p></div><button onClick={()=>setPurchaseOrderOpen(v=>!v)} disabled={!requests.some(r=>r.status==="approved")||!supplierMasters.some(s=>s.status==="active")||!products.length}>{purchaseOrderOpen?"Close":"Create purchase order +"}</button></div>
   {purchaseOrderOpen&&<form className="module-form module-form-grid" onSubmit={createPurchaseOrder}>
    <label>Approved request<select name="request_id" required defaultValue=""><option value="" disabled>Select approved request</option>{requests.filter(r=>r.status==="approved").map(r=><option key={r.id} value={r.id}>{r.purpose.slice(0,70)} · {money(r.estimated_total)}</option>)}</select></label>
    <label>Active supplier<select name="supplier_id" required defaultValue=""><option value="" disabled>Select supplier master</option>{supplierMasters.filter(s=>s.status==="active").map(s=><option key={s.id} value={s.id}>{s.supplier_code} · {s.legal_name}</option>)}</select></label>
    <label>Purchase order number<input name="order_number" required minLength={3} maxLength={80}/></label>
    <label>Order date<input name="order_date" type="date" required defaultValue={new Date().toISOString().slice(0,10)}/></label>
    <label>Expected delivery<input name="expected_date" type="date"/></label>
    <label>Delivery cost (ETB)<input name="delivery_cost" inputMode="decimal" defaultValue="0"/></label>
    <label>Tax amount (ETB)<input name="tax_amount" inputMode="decimal" defaultValue="0"/></label>
    <div className="module-span"><div className="module-subhead"><h3>Order lines</h3></div>
     {poLines.map((line,index)=><div className="module-form module-form-grid" key={index}>
      <label>Product<select value={line.product_id} onChange={e=>setPoLines(rows=>rows.map((r,i)=>i===index?{...r,product_id:e.target.value}:r))} required><option value="">Choose product…</option>{products.map(p=><option key={p.id} value={p.id}>{p.sku} · {p.name}</option>)}</select></label>
      <label>Quantity<input value={line.ordered_quantity} onChange={e=>setPoLines(rows=>rows.map((r,i)=>i===index?{...r,ordered_quantity:e.target.value}:r))} inputMode="decimal" required/></label>
      <label>Unit price (ETB)<input value={line.unit_price} onChange={e=>setPoLines(rows=>rows.map((r,i)=>i===index?{...r,unit_price:e.target.value}:r))} inputMode="decimal" required/></label>
      <div className="module-form-actions"><button type="button" className="module-secondary" disabled={poLines.length===1} onClick={()=>setPoLines(rows=>rows.filter((_,i)=>i!==index))}>Remove line</button></div>
     </div>)}
     <button type="button" className="module-secondary" onClick={()=>setPoLines(rows=>rows.length<200?[...rows,{product_id:"",ordered_quantity:"1",unit_price:""}]:rows)} disabled={poLines.length>=200}>Add line +</button>
    </div>
    <div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Save draft purchase order"}</button><button type="button" className="module-secondary" onClick={()=>setPurchaseOrderOpen(false)}>Cancel</button></div>
   </form>}
   {orders.length?<div className="module-table-wrap"><table><thead><tr><th>Order</th><th>Supplier</th><th>Date</th><th>Expected</th><th>Related group</th><th>Lines</th><th>Total</th><th>Status / action</th></tr></thead><tbody>{orders.map(o=><tr key={o.id}><td>{o.order_number}</td><td>{orderSupplierName(o.supplier_id)}</td><td>{o.order_date}</td><td>{o.expected_date||"—"}</td><td>{commitmentGroups.find(g=>g.id===o.commitment_group_id)?.group_key||"—"}</td><td>{purchaseOrderLines.filter(l=>l.purchase_order_id===o.id).length}</td><td>{money(o.total)}</td><td><span className="module-status">{o.status.replaceAll("_"," ")}</span> {(o.status==="draft"||o.status==="pending_approval")&&(memberships.find(m=>m.company_id===companyId)?.role==="founder_a"||memberships.find(m=>m.company_id===companyId)?.role==="founder_b")&&<button className="module-inline" disabled={busy} onClick={()=>void approvePurchaseOrder(o.id)}>Approve</button>}</td></tr>)}</tbody></table></div>:<div className="module-empty">No purchase orders have been created.</div>}
   <div className="module-boundary"><b>Receiving workflow</b><p>Use the <a href="/receiving">warehouse receiving workspace</a> to capture draft receipts and post accepted quantities. Rejected units are recorded but excluded from inventory movements.</p></div>
  </section>
  <footer className="module-footer">PALMA · PROCUREMENT CONTROL · AUTHENTICATED DATABASE SESSION</footer>
 </main>;
}
