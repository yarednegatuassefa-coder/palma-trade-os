"use client";

import Link from "next/link";
import { useCallback,useEffect,useState,type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Supplier={id:string;supplier_code:string;legal_name:string;status:string};
type Product={id:string;sku:string;name:string;unit:string};
type Order={id:string;order_number:string;supplier_id:string;status:string;currency:string};
type Invoice={id:string;invoice_number:string;invoice_date:string;due_date:string;total_minor:number;currency:string;status:string;supplier_id:string;purchase_order_id:string;created_at:string};
type Match={id:string;supplier_invoice_id:string;status:string;exception_codes:string[];matched_at:string};
type Proposal={id:string;supplier_invoice_id:string;invoice_number:string;amount_minor:number;due_date:string;status:string};
type Decision={id:string;proposal_id:string;decision:string;reason:string;decided_by:string;decided_at:string};
type Valuation={id:string;supplier_invoice_id:string;freight_minor:number;allocation_method:string;status:string;created_by:string;created_at:string};
type ValuationLine={id:string;proposal_id:string;purchase_order_line_id:string;invoiced_quantity_milli:number;base_value_minor:number;freight_allocated_minor:number;total_value_minor:number};
type InvoiceLineDraft={product_id:string;quantity:string;unit_price:string};
const money=(minor:number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB"}).format((Number(minor)||0)/100);
const minor=(value:string)=>Math.round(Number(value)*100);
const validAmount=(value:string)=>/^\d{1,12}(?:\.\d{1,2})?$/.test(value.trim())&&Number(value)>0;

export default function PayablesPage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [companyId,setCompanyId]=useState("");
 const [invoiceLines,setInvoiceLines]=useState<InvoiceLineDraft[]>([{product_id:"",quantity:"1",unit_price:""}]);
 const [suppliers,setSuppliers]=useState<Supplier[]>([]);
 const [products,setProducts]=useState<Product[]>([]);
 const [orders,setOrders]=useState<Order[]>([]);
 const [invoices,setInvoices]=useState<Invoice[]>([]);
 const [matches,setMatches]=useState<Match[]>([]);
 const [proposals,setProposals]=useState<Proposal[]>([]);
 const [decisions,setDecisions]=useState<Decision[]>([]);
 const [valuations,setValuations]=useState<Valuation[]>([]);
 const [valuationLines,setValuationLines]=useState<ValuationLine[]>([]);
 const [valuationDecisions,setValuationDecisions]=useState<Decision[]>([]);
 const [valuationReason,setValuationReason]=useState<Record<string,string>>({});
 const [decisionReason,setDecisionReason]=useState<Record<string,string>>({});
 const [loading,setLoading]=useState(true);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const [formOpen,setFormOpen]=useState(false);

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");
  try{
   const db=createClient();
   const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
    const {data:members,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!members?.length)throw new Error("No active company membership.");
   const active=members as Membership[];setMemberships(active);
   const company=selected&&active.some(m=>m.company_id===selected)?selected:active[0].company_id;setCompanyId(company);
   const results=await Promise.all([
    db.from("suppliers").select("id,supplier_code,legal_name,status").eq("company_id",company).order("legal_name"),
    db.from("products").select("id,sku,name,unit").eq("company_id",company).eq("active",true).order("name"),
    db.from("purchase_orders").select("id,order_number,supplier_id,status,currency").eq("company_id",company).in("status",["part_received","received"]).order("created_at",{ascending:false}),
    db.from("supplier_invoices").select("id,invoice_number,invoice_date,due_date,total_minor,currency,status,supplier_id,purchase_order_id,created_at").eq("company_id",company).order("created_at",{ascending:false}).limit(200),
    db.from("supplier_invoice_match_runs").select("id,supplier_invoice_id,status,exception_codes,matched_at").eq("company_id",company).order("matched_at",{ascending:false}),
    db.from("accounts_payable_proposals").select("id,supplier_invoice_id,invoice_number,amount_minor,due_date,status").eq("company_id",company).order("due_date"),
    db.from("accounts_payable_proposal_decisions").select("id,proposal_id,decision,reason,decided_by,decided_at").eq("company_id",company).order("decided_at",{ascending:false}),
    db.from("inventory_valuation_proposals").select("id,supplier_invoice_id,freight_minor,allocation_method,status,created_by,created_at").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("inventory_valuation_proposal_lines").select("id,proposal_id,purchase_order_line_id,invoiced_quantity_milli,base_value_minor,freight_allocated_minor,total_value_minor").eq("company_id",company),
    db.from("inventory_valuation_proposal_decisions").select("id,proposal_id,decision,reason,decided_by,decided_at").eq("company_id",company).order("decided_at",{ascending:false}),

   ]);
   for(const r of results)if(r.error)throw r.error;
   setSuppliers((results[0].data||[]) as Supplier[]);setProducts((results[1].data||[]) as Product[]);
   setOrders((results[2].data||[]) as Order[]);setInvoices((results[3].data||[]) as Invoice[]);
   setMatches((results[4].data||[]) as Match[]);setProposals((results[5].data||[]) as Proposal[]);setDecisions((results[6].data||[]) as Decision[]);
   setValuations((results[7].data||[]) as Valuation[]);setValuationLines((results[8].data||[]) as ValuationLine[]);setValuationDecisions((results[9].data||[]) as Decision[]);

  }catch(e){setError(e instanceof Error?e.message:"Unable to load accounts payable.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{void load();},[load]);

 async function createInvoice(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy)return;
  const form=event.currentTarget;const data=new FormData(form);
  const supplierId=String(data.get("supplier_id")||"");
  const orderId=String(data.get("purchase_order_id")||"");
  const invoiceNumber=String(data.get("invoice_number")||"").trim();
  const invoiceDate=String(data.get("invoice_date")||"");
  const dueDate=String(data.get("due_date")||"");
  const tax=String(data.get("tax")||"0").trim();
  const freight=String(data.get("freight")||"0").trim();
  const selectedOrder=orders.find(o=>o.id===orderId);
  if(!supplierId||!selectedOrder||selectedOrder.supplier_id!==supplierId||invoiceNumber.length<1||invoiceNumber.length>100||
    !invoiceDate||!dueDate||dueDate<invoiceDate||
    !/^\d{1,12}(?:\.\d{1,2})?$/.test(tax)||Number(tax)<0||
    !/^\d{1,12}(?:\.\d{1,2})?$/.test(freight)||Number(freight)<0||
    invoiceLines.length===0||invoiceLines.length>200){
    setError("Check supplier, received purchase order, invoice dates, tax, freight and line count.");return;
  }
  const seen=new Set<string>();
  for(const line of invoiceLines){
   if(!products.some(p=>p.id===line.product_id)||seen.has(line.product_id)||
    !/^\d{1,9}(?:\.\d{1,3})?$/.test(line.quantity)||Number(line.quantity)<=0||
    !validAmount(line.unit_price)){
    setError("Every line needs a unique product, positive quantity and positive ETB unit price. Combine duplicate product lines.");return;
   }
   seen.add(line.product_id);
  }
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();
   const {data:invoiceId,error:rpcError}=await db.rpc("create_supplier_invoice_with_lines",{
    p_company_id:companyId,p_supplier_id:supplierId,p_purchase_order_id:orderId,
    p_invoice_number:invoiceNumber,p_invoice_date:invoiceDate,p_due_date:dueDate,
    p_tax_minor:minor(tax),p_freight_minor:minor(freight),
    p_lines:invoiceLines.map(line=>({
     product_id:line.product_id,description:products.find(p=>p.id===line.product_id)?.name||"Supplier invoice line",
     invoiced_quantity_milli:Math.round(Number(line.quantity)*1000),unit_price_minor:minor(line.unit_price)
    })),
    p_source_document_ref:null,p_source_document_sha256:null
   });
   if(rpcError)throw rpcError;
   if(!invoiceId)throw new Error("The database did not return a supplier invoice identifier.");
   setNotice("Supplier invoice and all lines saved atomically as a draft. It has not been matched, approved or posted.");
   setFormOpen(false);setInvoiceLines([{product_id:"",quantity:"1",unit_price:""}]);form.reset();await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Supplier invoice draft was not saved.");}
  finally{setBusy(false);}
 }

 async function submitInvoice(id:string){
  if(busy)return;setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("supplier_invoices").update({status:"submitted"}).eq("id",id).eq("company_id",companyId).eq("status","draft").select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Invoice was not submitted. Refresh and verify its state.");
   setNotice("Invoice submitted and locked for matching.");await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Invoice could not be submitted.");}
  finally{setBusy(false);}
 }

 async function decideProposal(id:string,decision:"approved"|"rejected"){
  if(busy)return;
  const reason=(decisionReason[id]||"").trim();
  if(reason.length<5){setError("Enter a decision reason of at least five characters.");return;}
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();
   const {data,error:rpcError}=await db.rpc("decide_accounts_payable_proposal",{
    p_proposal_id:id,p_decision:decision,p_reason:reason
   });
   if(rpcError)throw rpcError;
   if(!data)throw new Error("The database did not return a decision identifier.");
   setNotice(`Payable proposal ${decision}. The decision is recorded as immutable evidence; no journal or payment was created.`);
   setDecisionReason(rows=>({...rows,[id]:""}));
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Payable proposal decision failed.");}
  finally{setBusy(false);}
 }


 async function decideValuation(id:string,decision:"approved"|"rejected"){
  if(busy)return;
  const reason=(valuationReason[id]||"").trim();
  if(reason.length<5){setError("Enter a valuation decision reason of at least five characters.");return;}
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();
   const {data,error:rpcError}=await db.rpc("decide_inventory_valuation_proposal",{
    p_proposal_id:id,p_decision:decision,p_reason:reason
   });
   if(rpcError)throw rpcError;
   if(!data)throw new Error("The database did not return a valuation decision identifier.");
   setNotice(`Inventory valuation proposal ${decision}. The review is immutable evidence only; stock cost and ledger balances have not changed.`);
   setValuationReason(rows=>({...rows,[id]:""}));
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Inventory valuation decision failed.");}
  finally{setBusy(false);}
 }
 async function matchInvoice(id:string){
  if(busy)return;setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:rpcError}=await db.rpc("match_supplier_invoice",{p_supplier_invoice_id:id,p_idempotency_key:"palma-ui-"+id});
   if(rpcError)throw rpcError;setNotice("Three-way match completed. Review the match result and any proposed payable before approval.");await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Invoice matching failed.");}
  finally{setBusy(false);}
 }

 const supplierName=(id:string)=>suppliers.find(s=>s.id===id)?.legal_name||"Unknown supplier";
 const orderName=(id:string)=>orders.find(o=>o.id===id)?.order_number||"Purchase order";
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / ACCOUNTS PAYABLE</p><h1>Loading supplier bills…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Accounts payable unavailable</h1><p>{error}</p><Link href="/login">Sign in</Link></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma"/><span> / ACCOUNTS PAYABLE</span></Link>
   <div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}
    <Link href="/procurement">Procurement</Link><Link href="/inventory">Inventory</Link><Link href="/accounting">Accounting</Link>
    <button className="module-secondary" onClick={()=>void load(companyId)}>Refresh ↻</button>
   </div>
  </header>
  <section className="module-hero"><p className="eyebrow">SUPPLIER BILLS · THREE-WAY MATCH</p><h1>Accounts payable</h1><p>Capture supplier invoices against received purchase orders. The system checks accepted quantities and approved purchase prices before proposing a payable. No supplier payment or journal posting is enabled here.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis">
   <div><small>Supplier invoices</small><b>{invoices.length}</b></div><div><small>Awaiting match</small><b>{invoices.filter(i=>i.status==="submitted").length}</b></div>
   <div><small>Exceptions</small><b>{invoices.filter(i=>i.status==="exception").length}</b></div><div><small>AP proposals</small><b>{proposals.length}</b></div>
  </section>
  <section className="module-section">
   <div className="module-section-head"><div><p className="eyebrow">PAYABLES / 01</p><h2>Supplier invoice register</h2><p>Only received purchase orders are selectable. A submitted invoice is immutable until a reasoned exception revision.</p></div>
    <button onClick={()=>setFormOpen(v=>!v)} disabled={busy||!orders.length||!suppliers.length||!products.length}>{formOpen?"Close":"New invoice draft +"}</button>
   </div>
   {formOpen&&<form className="module-form" onSubmit={createInvoice}>
    <label>Supplier<select name="supplier_id" required defaultValue=""><option value="" disabled>Select supplier</option>{suppliers.filter(s=>s.status==="active").map(s=><option key={s.id} value={s.id}>{s.legal_name} · {s.supplier_code}</option>)}</select></label>
    <label>Received purchase order<select name="purchase_order_id" required defaultValue=""><option value="" disabled>Select received PO</option>{orders.map(o=><option key={o.id} value={o.id}>{o.order_number} · {o.status}</option>)}</select></label>
    <label>Supplier invoice number<input name="invoice_number" required maxLength={100}/></label>
    <label>Invoice date<input type="date" name="invoice_date" required/></label>
    <label>Due date<input type="date" name="due_date" required/></label>
    <div className="module-span"><div className="module-subhead"><h3>Invoice lines</h3></div>
     {invoiceLines.map((line,index)=><div className="module-form module-form-grid" key={index}>
      <label>Product on purchase order<select required value={line.product_id} onChange={e=>setInvoiceLines(rows=>rows.map((r,i)=>i===index?{...r,product_id:e.target.value}:r))}><option value="">Select product</option>{products.map(p=><option key={p.id} value={p.id}>{p.sku} · {p.name}</option>)}</select></label>
      <label>Invoiced quantity<input required inputMode="decimal" value={line.quantity} onChange={e=>setInvoiceLines(rows=>rows.map((r,i)=>i===index?{...r,quantity:e.target.value}:r))} placeholder="e.g. 12.000"/></label>
      <label>Unit price (ETB)<input required inputMode="decimal" value={line.unit_price} onChange={e=>setInvoiceLines(rows=>rows.map((r,i)=>i===index?{...r,unit_price:e.target.value}:r))} placeholder="e.g. 125.00"/></label>
      <div className="module-form-actions"><button type="button" className="module-secondary" disabled={invoiceLines.length===1} onClick={()=>setInvoiceLines(rows=>rows.filter((_,i)=>i!==index))}>Remove line</button></div>
     </div>)}
     <button type="button" className="module-secondary" onClick={()=>setInvoiceLines(rows=>rows.length<200?[...rows,{product_id:"",quantity:"1",unit_price:""}]:rows)} disabled={invoiceLines.length>=200}>Add invoice line +</button>
    </div>
    <label>Tax (ETB)<input name="tax" inputMode="decimal" defaultValue="0"/></label>
    <label>Freight (ETB)<input name="freight" inputMode="decimal" defaultValue="0"/></label>
    <div className="module-span module-form-actions"><button type="submit" disabled={busy}>{busy?"Saving…":"Save draft invoice"}</button></div>
   </form>}
   {invoices.length?<div className="module-table-wrap"><table><thead><tr><th>Invoice</th><th>Supplier</th><th>Purchase order</th><th>Invoice date</th><th>Due date</th><th>Total</th><th>Status / action</th></tr></thead><tbody>{invoices.map(i=><tr key={i.id}>
    <td><b>{i.invoice_number}</b></td><td>{supplierName(i.supplier_id)}</td><td>{orderName(i.purchase_order_id)}</td><td>{i.invoice_date}</td><td>{i.due_date}</td><td>{money(i.total_minor)}</td>
    <td><span className="module-status">{i.status}</span> {i.status==="draft"&&<button className="module-inline" disabled={busy} onClick={()=>void submitInvoice(i.id)}>Submit</button>} {i.status==="submitted"&&<button className="module-inline" disabled={busy} onClick={()=>void matchInvoice(i.id)}>Run match</button>}</td>
   </tr>)}</tbody></table></div>:<div className="module-empty">No supplier invoices have been recorded for this company.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PAYABLES / 02</p><h2>Three-way match results</h2><p>Exceptions are held for human resolution. Matching never creates an approved or paid liability.</p></div></div>
   {matches.length?<div className="module-table-wrap"><table><thead><tr><th>Invoice</th><th>Result</th><th>Exception codes</th><th>Matched at</th></tr></thead><tbody>{matches.map(m=><tr key={m.id}><td>{invoices.find(i=>i.id===m.supplier_invoice_id)?.invoice_number||m.supplier_invoice_id.slice(0,8)}</td><td><span className="module-status">{m.status}</span></td><td>{m.exception_codes?.length?m.exception_codes.join(", "):"—"}</td><td>{new Date(m.matched_at).toLocaleString()}</td></tr>)}</tbody></table></div>:<div className="module-empty">No invoice match runs yet.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">PAYABLES / 03</p><h2>Accounts-payable proposals</h2><p>These are pending proposals, not posted ledger balances and not payment instructions.</p></div></div>
   {proposals.length?<div className="module-table-wrap"><table><thead><tr><th>Invoice</th><th>Due date</th><th>Amount</th><th>Decision</th><th>Control action</th></tr></thead><tbody>{proposals.map(p=>{const decision=decisions.find(d=>d.proposal_id===p.id);const role=memberships.find(m=>m.company_id===companyId)?.role;const canDecide=role==="founder_a"||role==="finance";return <tr key={p.id}><td>{p.invoice_number}</td><td>{p.due_date}</td><td>{money(p.amount_minor)}</td><td><span className="module-status">{decision?decision.decision.replaceAll("_"," "):p.status.replaceAll("_"," ")}</span>{decision&&<small> · {new Date(decision.decided_at).toLocaleDateString()}</small>}</td><td>{decision?<span>Recorded by {decision.decided_by.slice(0,8)} · {decision.reason}</span>:canDecide?<div className="module-form-actions"><input aria-label={`Decision reason for ${p.invoice_number}`} value={decisionReason[p.id]||""} onChange={e=>setDecisionReason(rows=>({...rows,[p.id]:e.target.value}))} placeholder="Reason (required)"/><button className="module-inline" disabled={busy} onClick={()=>void decideProposal(p.id,"approved")}>Approve</button><button className="module-inline" disabled={busy} onClick={()=>void decideProposal(p.id,"rejected")}>Reject</button></div>:<span>Finance approval required</span>}</td></tr>})}</tbody></table></div>:<div className="module-empty">No matched invoices have generated payable proposals.</div>}
  </section>

  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">INVENTORY VALUATION / 04</p><h2>Inbound freight allocation review</h2><p>Freight is allocated proportionally by matched base value. Each allocation must reconcile to the invoice freight total before an independent decision can be recorded.</p></div></div>
   {valuations.length?<div className="module-table-wrap"><table><thead><tr><th>Invoice</th><th>Freight total</th><th>Allocation basis</th><th>Allocated lines</th><th>Review</th><th>Decision / action</th></tr></thead><tbody>{valuations.map(v=>{
    const invoice=invoices.find(i=>i.id===v.supplier_invoice_id);
    const lines=valuationLines.filter(l=>l.proposal_id===v.id);
    const decision=valuationDecisions.find(d=>d.proposal_id===v.id);
    const role=memberships.find(m=>m.company_id===companyId)?.role;
    const canDecide=(role==="founder_a"||role==="finance")&&v.created_by!==(decisions.find(d=>d.proposal_id===v.id)?.decided_by||"");
    const allocated=lines.reduce((sum,l)=>sum+Number(l.freight_allocated_minor||0),0);
    return <tr key={v.id}><td>{invoice?.invoice_number||v.supplier_invoice_id.slice(0,8)}</td><td>{money(v.freight_minor)}</td><td>{v.allocation_method.replaceAll("_"," ")}</td><td>{lines.length} · {money(allocated)}</td><td><span className="module-status">{v.status}</span></td><td>{decision?<span>{decision.decision} · {decision.reason} · {new Date(decision.decided_at).toLocaleDateString()}</span>:<div className="module-form-actions"><input aria-label={`Valuation decision reason for ${invoice?.invoice_number||"invoice"}`} value={valuationReason[v.id]||""} onChange={e=>setValuationReason(rows=>({...rows,[v.id]:e.target.value}))} placeholder="Reason (required)"/><button className="module-inline" disabled={busy||!canDecide} onClick={()=>void decideValuation(v.id,"approved")}>Approve allocation</button><button className="module-inline" disabled={busy||!canDecide} onClick={()=>void decideValuation(v.id,"rejected")}>Reject</button></div>}</td></tr>
   })}</tbody></table></div>:<div className="module-empty">No inbound freight valuation proposals have been generated.</div>}
   {valuations.some(v=>valuationLines.filter(l=>l.proposal_id===v.id).length>0)&&<div className="module-table-wrap"><table><thead><tr><th>Proposal</th><th>PO line</th><th>Invoice quantity</th><th>Base value</th><th>Freight allocation</th><th>Total proposed value</th></tr></thead><tbody>{valuationLines.map(l=><tr key={l.id}><td>{valuations.find(v=>v.id===l.proposal_id)?.supplier_invoice_id.slice(0,8)||"—"}</td><td>{l.purchase_order_line_id.slice(0,8)}</td><td>{(l.invoiced_quantity_milli/1000).toFixed(3)}</td><td>{money(l.base_value_minor)}</td><td>{money(l.freight_allocated_minor)}</td><td>{money(l.total_value_minor)}</td></tr>)}</tbody></table></div>}
  </section>
  <div className="module-boundary"><b>Control boundary</b><p>Current release supports multi-line invoice drafts (up to 200 distinct products), ETB amounts, strict PO price matching and accepted-receipt quantity checks. Credit notes, VAT/withholding treatment, partial settlements, subledger journal posting and supplier payments remain subsequent ERP work. Freight allocation proposals now require independent Founder A/Finance review with immutable reasons; approval does not itself change inventory valuation or the general ledger. Matched payable proposals now require independent Founder A/Finance approval or rejection with an immutable reason; this decision does not post a liability or execute a payment.</p></div>
  <footer className="module-footer">PALMA TECH SOLUTIONS · FINANCIAL CONTROL · {new Date().getFullYear()}</footer>
 </main>;
}
