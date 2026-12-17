"use client";

const PROCUREMENT_V2_ENABLED = process.env.NEXT_PUBLIC_PALMA_PROCUREMENT_V2_ENABLED === "true";

import Link from "next/link";
import {useCallback,useEffect,useState,type FormEvent} from "react";
import {createClient} from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Order={id:string;order_number:string;status:string;supplier_id:string};
type POLine={id:string;purchase_order_id:string;product_id:string;ordered_quantity:string|number;unit_price:string|number;line_total:string|number};
type Product={id:string;sku:string;name:string;unit:string};
type Location={id:string;name:string;active:boolean};
type Receipt={id:string;purchase_order_id:string;receipt_number:string;received_on:string;status:string;notes:string|null;created_at:string};
type ReceiptLine={id:string;goods_receipt_id:string;purchase_order_line_id:string;product_id:string;location_id:string;accepted_quantity:string|number;rejected_quantity:string|number;rejection_note:string|null};
type DraftLine={purchase_order_line_id:string;location_id:string;accepted_quantity:string;rejected_quantity:string;rejection_note:string};
const quantity=(v:string|number)=>new Intl.NumberFormat("en-ET",{maximumFractionDigits:3}).format(Number(v)||0);

export default function ReceivingPage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [companyId,setCompanyId]=useState("");
 const [role,setRole]=useState("");
 const [orders,setOrders]=useState<Order[]>([]);
 const [poLines,setPoLines]=useState<POLine[]>([]);
 const [products,setProducts]=useState<Product[]>([]);
 const [locations,setLocations]=useState<Location[]>([]);
 const [receipts,setReceipts]=useState<Receipt[]>([]);
 const [receiptLines,setReceiptLines]=useState<ReceiptLine[]>([]);
 const [loading,setLoading]=useState(true);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const [formOpen,setFormOpen]=useState(false);
 const [selectedOrder,setSelectedOrder]=useState("");
 const [draftLines,setDraftLines]=useState<DraftLine[]>([{purchase_order_line_id:"",location_id:"",accepted_quantity:"1",rejected_quantity:"0",rejection_note:""}]);

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setSelectedOrder("");setDraftLines([{purchase_order_line_id:"",location_id:"",accepted_quantity:"1",rejected_quantity:"0",rejection_note:""}]);
  try{
   const db=createClient();const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
   const {data:members,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!members?.length)throw new Error("No active company membership.");
   const active=members as Membership[];setMemberships(active);
   const company=selected&&active.some(m=>m.company_id===selected)?selected:active[0].company_id;
   setCompanyId(company);setRole(active.find(m=>m.company_id===company)?.role||"");
   const results=await Promise.all([
    db.from("purchase_orders").select("id,order_number,status,supplier_id").eq("company_id",company).order("order_date",{ascending:false}),
    db.from("purchase_order_lines").select("id,purchase_order_id,product_id,ordered_quantity,unit_price,line_total").eq("company_id",company).order("line_number"),
    db.from("products").select("id,sku,name,unit").eq("company_id",company).order("name"),
    db.from("locations").select("id,name,active").eq("company_id",company).eq("active",true).order("name"),
    db.from("goods_receipts").select("id,purchase_order_id,receipt_number,received_on,status,notes,created_at").eq("company_id",company).order("created_at",{ascending:false}).limit(200),
    db.from("goods_receipt_lines").select("id,goods_receipt_id,purchase_order_line_id,product_id,location_id,accepted_quantity,rejected_quantity,rejection_note").eq("company_id",company),
   ]);
   for(const r of results)if(r.error)throw r.error;
   setOrders((results[0].data||[]) as Order[]);setPoLines((results[1].data||[]) as POLine[]);
   setProducts((results[2].data||[]) as Product[]);setLocations((results[3].data||[]) as Location[]);
   setReceipts((results[4].data||[]) as Receipt[]);setReceiptLines((results[5].data||[]) as ReceiptLine[]);
  }catch(e){setError(e instanceof Error?e.message:"Unable to load warehouse receiving.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{if(PROCUREMENT_V2_ENABLED)void load();},[load]);

 const openOrders=orders.filter(o=>["approved","sent","part_received"].includes(o.status));
 const linesForOrder=poLines.filter(l=>l.purchase_order_id===selectedOrder);
 const productName=(id:string)=>products.find(p=>p.id===id)?.name||"Unknown product";
 const locationName=(id:string)=>locations.find(l=>l.id===id)?.name||"Unknown location";
 const orderName=(id:string)=>orders.find(o=>o.id===id)?.order_number||"Purchase order";
 const canReceive=role==="founder_a"||role==="operations";

 function updateLine(index:number,key:keyof DraftLine,value:string){
  setDraftLines(rows=>rows.map((line,i)=>i===index?{...line,[key]:value}:line));
 }
 async function createReceipt(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy)return;
  const form=new FormData(event.currentTarget);
  const receiptNumber=String(form.get("receipt_number")||"").trim();
  const receivedOn=String(form.get("received_on")||"");
  const notes=String(form.get("notes")||"").trim();
  if(!selectedOrder||receiptNumber.length<3||!receivedOn||draftLines.length===0){setError("Select an open purchase order and enter a receipt number, date and at least one line.");return;}
  for(const line of draftLines){
   if(!linesForOrder.some(po=>po.id===line.purchase_order_line_id)||!locations.some(l=>l.id===line.location_id)||
    !/^\d{1,9}(?:\.\d{1,3})?$/.test(line.accepted_quantity)||Number(line.accepted_quantity)<0||
    !/^\d{1,9}(?:\.\d{1,3})?$/.test(line.rejected_quantity)||Number(line.rejected_quantity)<0||
    Number(line.accepted_quantity)+Number(line.rejected_quantity)<=0||
    (Number(line.rejected_quantity)>0&&line.rejection_note.trim().length<5)){
    setError("Each line needs a PO line, active location, positive accepted/rejected quantity, and a reason for rejected goods.");return;
   }
  }
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {data,error:rpcError}=await db.rpc("create_goods_receipt_with_lines",{
    p_purchase_order_id:selectedOrder,p_receipt_number:receiptNumber,p_received_on:receivedOn,p_notes:notes||null,
    p_lines:draftLines.map(l=>({purchase_order_line_id:l.purchase_order_line_id,location_id:l.location_id,
     accepted_quantity:l.accepted_quantity,rejected_quantity:l.rejected_quantity,rejection_note:l.rejection_note||null}))
   });
   if(rpcError)throw rpcError;
   setNotice("Goods receipt draft saved atomically. It has not changed stock; review and post it to record accepted quantities.");
   setFormOpen(false);setSelectedOrder("");setDraftLines([{purchase_order_line_id:"",location_id:"",accepted_quantity:"1",rejected_quantity:"0",rejection_note:""}]);
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Goods receipt draft was not saved.");}
  finally{setBusy(false);}
 }
 async function postReceipt(id:string){
  if(busy)return;if(!canReceive){setError("Only Founder A or Operations may post a goods receipt.");return;}
  const receipt=receipts.find(r=>r.id===id);
  if(!window.confirm("Post goods receipt "+(receipt?.receipt_number||"")+"? Accepted quantities will enter stock and this receipt will become immutable."))return;
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("goods_receipts").update({status:"posted"}).eq("id",id).eq("company_id",companyId).eq("status","draft").select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Receipt was not posted. Refresh and check its current state.");
   setNotice("Goods receipt posted. Accepted quantities have been written once to the immutable inventory movement ledger; rejected quantities were excluded.");
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Goods receipt could not be posted.");}
  finally{setBusy(false);}
 }

 if(!PROCUREMENT_V2_ENABLED)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / PROCUREMENT V2</p><h1>This workspace is not activated.</h1><p>The route remains disabled until the procurement schema has passed staging and the production migration release is explicitly authorised.</p><Link href="/">Return to workspace</Link></section></main>;
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / WAREHOUSE</p><h1>Loading goods receipts…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Warehouse workspace unavailable</h1><p>{error}</p><Link href="/login">Sign in</Link></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma"/><span> / RECEIVING</span></Link>
   <div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}
    <Link href="/procurement">Procurement</Link><Link href="/inventory">Inventory</Link><Link href="/payables">Accounts payable</Link><button className="module-secondary" onClick={()=>void load(companyId)}>Refresh ↻</button>
   </div>
  </header>
  <section className="module-hero"><p className="eyebrow">WAREHOUSE OPERATIONS · IMMUTABLE RECEIPT EVIDENCE</p><h1>Goods receiving</h1><p>Receive only against approved purchase orders. Accepted stock is posted once; rejected units remain outstanding for supplier replacement and never enter stock or fulfil the ordered quantity.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis"><div><small>Open orders</small><b>{openOrders.length}</b></div><div><small>Goods receipts</small><b>{receipts.length}</b></div><div><small>Draft receipts</small><b>{receipts.filter(r=>r.status==="draft").length}</b></div><div><small>Posted receipts</small><b>{receipts.filter(r=>r.status==="posted").length}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">WAREHOUSE / 01</p><h2>Receive against an order</h2><p>Receipt creation is limited to Founder A and Operations. Rejected quantities require a reason.</p></div><button onClick={()=>setFormOpen(v=>!v)} disabled={!canReceive||!openOrders.length||!locations.length}>{formOpen?"Close":"New goods receipt +"}</button></div>
   {formOpen&&<form className="module-form module-form-grid" onSubmit={createReceipt}>
    <label>Purchase order<select required value={selectedOrder} onChange={e=>{setSelectedOrder(e.target.value);setDraftLines([{purchase_order_line_id:"",location_id:"",accepted_quantity:"1",rejected_quantity:"0",rejection_note:""}]);}}><option value="">Choose open order…</option>{openOrders.map(o=><option key={o.id} value={o.id}>{o.order_number} · {o.status}</option>)}</select></label>
    <label>Goods receipt number<input name="receipt_number" required maxLength={80}/></label>
    <label>Received date<input type="date" name="received_on" required defaultValue={new Date().toLocaleDateString("en-CA")}/></label>
    <label className="module-span">Notes<input name="notes" maxLength={1000}/></label>
    <div className="module-span"><div className="module-subhead"><h3>Receipt lines</h3></div>
     {draftLines.map((line,index)=><div className="module-form module-form-grid" key={index}>
      <label>Purchase order line<select required value={line.purchase_order_line_id} onChange={e=>updateLine(index,"purchase_order_line_id",e.target.value)}><option value="">Choose PO product…</option>{linesForOrder.map(po=><option key={po.id} value={po.id}>{productName(po.product_id)} · ordered {quantity(po.ordered_quantity)} · {Number(po.unit_price).toFixed(2)} ETB</option>)}</select></label>
      <label>Storage location<select required value={line.location_id} onChange={e=>updateLine(index,"location_id",e.target.value)}><option value="">Choose location…</option>{locations.map(l=><option key={l.id} value={l.id}>{l.name}</option>)}</select></label>
      <label>Accepted quantity<input required inputMode="decimal" value={line.accepted_quantity} onChange={e=>updateLine(index,"accepted_quantity",e.target.value)}/></label>
      <label>Rejected quantity<input required inputMode="decimal" value={line.rejected_quantity} onChange={e=>updateLine(index,"rejected_quantity",e.target.value)}/></label>
      {Number(line.rejected_quantity)>0&&<label className="module-span">Rejection reason<input required minLength={5} value={line.rejection_note} onChange={e=>updateLine(index,"rejection_note",e.target.value)}/></label>}
      <div className="module-form-actions"><button type="button" className="module-secondary" disabled={draftLines.length===1} onClick={()=>setDraftLines(rows=>rows.filter((_,i)=>i!==index))}>Remove line</button></div>
     </div>)}
     <button type="button" className="module-secondary" onClick={()=>setDraftLines(rows=>rows.length<200?[...rows,{purchase_order_line_id:"",location_id:"",accepted_quantity:"1",rejected_quantity:"0",rejection_note:""}]:rows)} disabled={draftLines.length>=200||!selectedOrder}>Add receipt line +</button>
    </div>
    <div className="module-form-actions module-span"><button disabled={busy||!selectedOrder}>{busy?"Saving…":"Save receipt draft"}</button><button type="button" className="module-secondary" onClick={()=>setFormOpen(false)}>Cancel</button></div>
   </form>}
   {!openOrders.length&&<div className="module-empty">No approved, dispatched or partially received purchase orders are awaiting receipt.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">WAREHOUSE / 02</p><h2>Goods receipt register</h2><p>Posting writes accepted stock movements and advances the purchase order receiving status. Posted receipt evidence cannot be edited.</p></div></div>
   {receipts.length?<div className="module-table-wrap"><table><thead><tr><th>Receipt</th><th>Purchase order</th><th>Date</th><th>Lines</th><th>Accepted</th><th>Rejected</th><th>Status / action</th></tr></thead><tbody>{receipts.map(r=>{
    const rows=receiptLines.filter(l=>l.goods_receipt_id===r.id);
    const accepted=rows.reduce((sum,l)=>sum+Number(l.accepted_quantity||0),0);
    const rejected=rows.reduce((sum,l)=>sum+Number(l.rejected_quantity||0),0);
    return <tr key={r.id}><td><b>{r.receipt_number}</b></td><td>{orderName(r.purchase_order_id)}</td><td>{r.received_on}</td><td>{rows.length}</td><td>{quantity(accepted)}</td><td>{quantity(rejected)}</td><td><span className="module-status">{r.status}</span> {r.status==="draft"&&canReceive&&<button className="module-inline" disabled={busy} onClick={()=>void postReceipt(r.id)}>Post receipt</button>}</td></tr>;
   })}</tbody></table></div>:<div className="module-empty">No goods receipts have been recorded.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">WAREHOUSE / 03</p><h2>Receipt detail</h2><p>Line-level acceptance and rejection evidence.</p></div></div>
   {receipts.map(r=><article className="journal-card" key={r.id}><div className="journal-card-head"><div><b>{r.receipt_number}</b><span>{orderName(r.purchase_order_id)} · {r.received_on}</span></div><span className="module-status">{r.status}</span></div>{r.notes&&<p>{r.notes}</p>}<div className="module-table-wrap"><table><thead><tr><th>Product</th><th>Location</th><th>Accepted</th><th>Rejected</th><th>Reason</th></tr></thead><tbody>{receiptLines.filter(l=>l.goods_receipt_id===r.id).map(l=><tr key={l.id}><td>{productName(l.product_id)}</td><td>{locationName(l.location_id)}</td><td>{quantity(l.accepted_quantity)}</td><td>{quantity(l.rejected_quantity)}</td><td>{l.rejection_note||"—"}</td></tr>)}</tbody></table></div></article>)}
  </section>
  <div className="module-boundary"><b>Inventory control</b><p>Only accepted quantities create inventory movements. Rejected quantities are retained as receipt evidence and consume the remaining PO quantity. Posting is idempotent through the receipt-line source key; posted receipts and movements are immutable.</p></div>
  <footer className="module-footer">PALMA TECH SOLUTIONS · WAREHOUSE CONTROL · {new Date().getFullYear()}</footer>
 </main>;
}
