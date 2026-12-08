"use client";

import Link from "next/link";

import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";
import { mapLegacyRow, validateLegacyPayload } from "../../lib/fieldwork/mapper.mjs";

type FieldRow = { id:string; kind:string; date:string; zone:string; name:string; originZone?:string; sku:string; status:string; qty:number; price:number; cost:number; notes:string };
type Zone = { id:string; name:string; code:string };
type Product = { id:string; name:string };
type Membership = { company_id:string; role:string };
type Assignment = Record<string, Record<string,string>>;
type EvidenceRecord = { id:string; fieldwork_row_id?:string|null; metadata:{source?:string;fieldwork_row?:FieldRow}|null; record_type:string; zone_id:string|null; origin_zone_id:string|null; destination_zone_id:string|null; occurred_on:string; subject_code:string|null; status:string; quantity:number|string; unit_price_etb:number|string; supplier_cost_etb:number|string; handling_etb:number|string; notes:string|null };
const TABS = ["overview","retailers","suppliers","delivery","economics","zones"] as const;
type Tab = typeof TABS[number];
const LABELS: Record<Tab,string> = {overview:"Overview",retailers:"Retailer demand",suppliers:"Supplier verification",delivery:"Transport quotes",economics:"SKU economics",zones:"Zone decisions"};
const KINDS: Record<Exclude<Tab,"overview">,string> = {retailers:"retailer",suppliers:"supplier",delivery:"delivery",economics:"sku",zones:"decision"};
const money = (n:number) => new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(n || 0);
const localRows = () => {
  try {
    const raw = localStorage.getItem("palma-ops-v1");
    if (!raw) return { rows:[] as FieldRow[], error:"" };
    const parsed = validateLegacyPayload(JSON.parse(raw));
    return { rows:parsed.rows as FieldRow[], error:parsed.errors.join(" ") };
  } catch { return { rows:[] as FieldRow[], error:"The saved browser backup is not valid JSON. It has been left untouched." }; }
};
const fromDatabase = (records:EvidenceRecord[], zones:Zone[]):FieldRow[] => records.map(record => {
  const saved = record.metadata?.fieldwork_row;
  if (saved) return {...saved, id:record.fieldwork_row_id || saved.id,
    zone:record.record_type==="delivery_quote" ? (zones.find(z=>z.id===record.destination_zone_id)?.name || saved.zone) : (zones.find(z=>z.id===record.zone_id)?.name || saved.zone),
    originZone:record.record_type==="delivery_quote" ? (zones.find(z=>z.id===record.origin_zone_id)?.name || saved.originZone) : saved.originZone};
  const zone = zones.find(z => z.id === record.zone_id || z.id === record.destination_zone_id)?.name || "";
  const kind = ({retailer_demand:"retailer",supplier_verification:"supplier",delivery_quote:"delivery",sku_cost_model:"sku",geospatial_observation:"decision"} as Record<string,string>)[record.record_type] || "decision";
  return {id:record.id,kind,date:record.occurred_on,zone,name:record.subject_code || "",sku:"",status:record.status || "",qty:Number(record.quantity || 0),price:Number(record.unit_price_etb || record.supplier_cost_etb || 0),cost:Number(record.handling_etb || 0),notes:record.notes || ""};
});

export default function CommercialFieldworkPage() {
  const [tab,setTab] = useState<Tab>("overview");
  const [userId,setUserId] = useState("");
  const [memberships,setMemberships] = useState<Membership[]>([]);
  const [companyId,setCompanyId] = useState("");
  const [zones,setZones] = useState<Zone[]>([]);
  const [products,setProducts] = useState<Product[]>([]);
  const [databaseRows,setDatabaseRows] = useState<FieldRow[]>([]);
  const [pendingRows,setPendingRows] = useState<FieldRow[]>([]);
  const [category,setCategory] = useState("Laundry detergent powder + dishwashing liquid");
  const [loading,setLoading] = useState(true);
  const [error,setError] = useState("");
  const [notice,setNotice] = useState("");
  const [backupError,setBackupError] = useState("");
  const [zoneAssignments,setZoneAssignments] = useState<Assignment>({});
  const [importBusy,setImportBusy] = useState(false);
  const [formBusy,setFormBusy] = useState(false);

  const loadWorkspace = useCallback(async (selectedCompany?:string) => {
    setLoading(true); setError(""); setCompanyId(""); setZones([]); setProducts([]); setDatabaseRows([]); setPendingRows([]); setMemberships([]);
    try {
      const supabase = createClient();
      const {data:{user},error:userError} = await supabase.auth.getUser();
      if (userError || !user) throw new Error("Your session could not be verified. Sign in again.");
      setUserId(user.id);
      const {data:memberRows,error:memberError} = await supabase.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
      if (memberError) throw memberError;
      if (!memberRows?.length) throw new Error("No active company membership is assigned to this account.");
      setMemberships(memberRows);
      const activeCompany = selectedCompany && memberRows.some(m=>m.company_id===selectedCompany) ? selectedCompany : memberRows[0].company_id;
      setCompanyId(activeCompany); setZoneAssignments({});
      const [zoneResult,productResult,recordResult] = await Promise.all([
        supabase.from("commercial_zones").select("id,name,code").eq("company_id",activeCompany).order("name"),
        supabase.from("products").select("id,name").eq("company_id",activeCompany).order("name"),
        supabase.from("commercial_evidence_records").select("id,company_id,record_type,zone_id,origin_zone_id,destination_zone_id,subject_code,status,occurred_on,evidence_grade,evidence_reference,quantity,unit_price_etb,supplier_cost_etb,freight_etb,handling_etb,tax_duty_etb,expected_loss_etb,payment_cost_etb,variable_delivery_etb,load_weight_kg,notes,metadata").eq("company_id",activeCompany).order("created_at",{ascending:false}).limit(5000),
      ]);
      if (zoneResult.error) throw zoneResult.error;
      if (productResult.error) throw productResult.error;
      if (recordResult.error) throw new Error(recordResult.error.message.includes("fieldwork_row_id") ? "The fieldwork import migration is not yet installed. Database viewing is available after the migration is approved and applied." : recordResult.error.message);
      setZones(zoneResult.data || []); setProducts(productResult.data || []);
      const fieldworkRecords = (recordResult.data || []).filter(r=>r.metadata?.source==="palma-fieldwork-v1" || r.fieldwork_row_id);
      const db = fromDatabase(fieldworkRecords,zoneResult.data || []);
      setDatabaseRows(db);
      const local = localRows(); setBackupError(local.error);
      const imported = new Set(fieldworkRecords.map(r=>r.metadata?.fieldwork_row_id).filter((id): id is string => typeof id==="string" && id.length>0));
      setPendingRows(local.rows.filter(r=>!imported.has(r.id)));
      try { const savedCategory=localStorage.getItem("palma-category-v1"); if(savedCategory) setCategory(savedCategory); } catch {}
    } catch (e) { setError(e instanceof Error ? e.message : "Unable to load the company workspace."); }
    finally { setLoading(false); }
  },[]);

  useEffect(()=>{void loadWorkspace();},[loadWorkspace]);

  const allRows = useMemo(()=>[...databaseRows,...pendingRows], [databaseRows,pendingRows]);
  const group = (kind:string)=>allRows.filter(r=>r.kind===kind);
  const current = group(tab==="retailers"?"retailer":tab==="suppliers"?"supplier":tab==="delivery"?"delivery":tab==="economics"?"sku":"decision");
  const observed = group("retailer").filter(r=>r.status==="Observed purchase").length;
  const stated = group("retailer").filter(r=>r.status==="Stated interest only").length;
  const contribution = group("sku").map(r=>r.price-r.cost);
  const avg = contribution.length ? contribution.reduce((a,b)=>a+b,0)/contribution.length : 0;
  const zoneName = (id:string) => zones.find(z=>z.id===id)?.name || "";

  const autoZone = (label:string) => zones.find(z=>z.name.trim().toLowerCase()===label.trim().toLowerCase())?.id || "";
  const assign = (rowId:string,key:string,value:string) => setZoneAssignments(prev=>({...prev,[rowId]:{...(prev[rowId]||{}),[key]:value}}));

  async function restoreBackup(file:File) {
    if(file.size>5*1024*1024) { setError("Backup file exceeds the 5 MB import limit. The original file has not been changed."); return; }
    try {
      const parsed=validateLegacyPayload(JSON.parse(await file.text()));
      if(parsed.errors.length) { setError("Backup validation failed: "+parsed.errors.slice(0,8).join(" ")); return; }
      const known=new Set([...databaseRows,...pendingRows].map(r=>r.id));
      const additions=parsed.rows.filter(r=>!known.has(r.id)) as FieldRow[];
      setPendingRows(prev=>[...prev,...additions]);
      if(parsed.category) setCategory(parsed.category);
      setError("");
      setNotice(`Backup validated. ${additions.length} new record(s) added to the import preview; existing records were not overwritten.`);
    } catch { setError("Backup could not be parsed as valid JSON. No existing data was changed."); }
  }

  const backup = () => {
    const blob = new Blob([JSON.stringify({category,rows:[...pendingRows,...databaseRows]},null,2)],{type:"application/json"});
    const url=URL.createObjectURL(blob); const a=document.createElement("a"); a.href=url; a.download="palma-fieldwork-backup.json"; a.click(); URL.revokeObjectURL(url);
  };

  async function importLegacy() {
    if (!pendingRows.length || importBusy) return;
    const batchId = crypto.randomUUID();
    const mapped = pendingRows.map(row=>({row,...mapLegacyRow(row,{companyId,userId,zones,products,zoneAssignments,batchId})}));
    const invalid = mapped.filter(x=>!x.record);
    if (invalid.length) { setError(`${invalid.length} record(s) still need a valid zone mapping. No records were imported.`); return; }
    setImportBusy(true); setError(""); setNotice("");
    try {
      const supabase=createClient();
      const payload=mapped.map(x=>x.record).filter((record): record is Record<string, unknown> => Boolean(record));
      for(let i=0;i<payload.length;i+=50) {
        const {error:insertError}=await supabase.from("commercial_evidence_records").upsert(payload.slice(i,i+50),{onConflict:"company_id,fieldwork_row_id",ignoreDuplicates:true});
        if(insertError) throw insertError;
      }
      setNotice(`Import submitted for ${payload.length} legacy records. Existing source IDs were safely skipped. Your browser backup remains intact.`);
      await loadWorkspace(companyId);
    } catch(e) { const message=e instanceof Error ? e.message : "Import failed."; setError(message.includes("fieldwork_row_id") || message.includes("on conflict") ? "The fieldwork idempotency migration is not installed yet. Your browser backup is intact; import remains disabled until the reviewed migration is applied." : message+" The original browser records were preserved."); }
    finally { setImportBusy(false); }
  }

  async function saveRecord(event:FormEvent<HTMLFormElement>) {
    event.preventDefault(); if(formBusy) return;
    const formElement=event.currentTarget; const form=new FormData(formElement);
    const kind=KINDS[tab as Exclude<Tab,"overview">];
    const components = kind==="sku" ? ["supplier","freight","handling","tax","loss","payment","delivery"].map(key=>key+"="+Number(form.get(key)||0)) : [];
    const notes = [String(form.get("notes")||""),...components].filter(Boolean).join(" | ");
    const cost = kind==="sku" ? ["supplier","freight","handling","tax","loss","payment","delivery"].reduce((sum,key)=>sum+Number(form.get(key)||0),0) : Number(form.get("cost")||0);
    const row:FieldRow={id:crypto.randomUUID(),kind,date:String(form.get("date")||""),zone:zoneName(String(form.get("zone")||"")),name:String(form.get("name")||""),originZone:kind==="delivery"?zoneName(String(form.get("origin")||"")):"",sku:String(form.get("sku")||""),status:String(form.get("status")||""),qty:Number(form.get("qty")||0),price:Number(form.get("price")||0),cost,notes};
    const batchId=crypto.randomUUID();
    const mapped=mapLegacyRow(row,{companyId,userId,zones,products,zoneAssignments:{[row.id]:{zone:String(form.get("zone")||""),origin:String(form.get("origin")||""),destination:String(form.get("zone")||"")}},batchId});
    if(!mapped.record) { setError(mapped.error || "Record could not be mapped to a company zone."); return; }
    setFormBusy(true);setError("");setNotice("");
    try {
      const supabase=createClient();
      const {error:insertError}=await supabase.from("commercial_evidence_records").insert(mapped.record);
      if(insertError) throw insertError;
      setDatabaseRows(prev=>[row,...prev]); setNotice("Record saved to the company database.");
      formElement.reset();
    } catch(e) { setError(e instanceof Error ? e.message : "Record was not saved. No local-only success was reported."); }
    finally { setFormBusy(false); }
  }

  const exportCsv=()=>{
    const keys=["date","zone","name","sku","status","qty","price","cost","notes"];
    const csv=[keys.join(","),...current.map(row=>keys.map(key=>'"'+String(row[key as keyof FieldRow]??"").replaceAll('"','""')+'"').join(","))].join("\n");
    const url=URL.createObjectURL(new Blob([csv],{type:"text/csv"}));const a=document.createElement("a");a.href=url;a.download="palma-"+tab+".csv";a.click();URL.revokeObjectURL(url);
  };

  if(loading) return <main className="workspace-shell"><section className="workspace-card"><p className="eyebrow">PALMA / COMMERCIAL CONTROL</p><h1>Loading verified company records…</h1></section></main>;
  if(error && !companyId) return <main className="workspace-shell"><section className="workspace-card"><h1>Commercial workspace unavailable</h1><p>{error}</p><a href="/login">Return to sign in</a></section></main>;

  return <main className="fieldwork-shell">
    <aside className="fieldwork-sidebar"><div className="brand-lockup"><span>P.</span><div><b>PALMA</b><small>TRADE OPERATIONS</small></div></div><p className="eyebrow">WORKSPACE</p>{memberships.length>1?<select aria-label="Company workspace" value={companyId} onChange={e=>void loadWorkspace(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>:<div className="fieldwork-workspace">● Company workspace</div>}<nav>{TABS.map((t,i)=><button key={t} className={tab===t?"active":""} onClick={()=>setTab(t)}><small>0{i+1}</small>{LABELS[t]}</button>)}</nav><div className="fieldwork-crossnav"><Link href="/">Company overview</Link><a href="/procurement">Procurement</a><a href="/accounting">Accounting</a></div><div className="fieldwork-sidefoot"><small>OPERATING STANDARD</small><b>Evidence first</b><p>Database records · source traceability · no simulated telemetry</p></div></aside>
    <section className="fieldwork-main"><header className="fieldwork-header"><div>PALMA TRADE OS <i>/</i> {LABELS[tab]}</div><div className="fieldwork-actions"><span className="sync-indicator">● Connected to company database</span><button onClick={backup}>Export backup ↓</button><label className="fieldwork-filebutton">Restore backup<input type="file" accept="application/json,.json" onChange={e=>{const file=e.target.files?.[0];if(file)void restoreBackup(file);e.currentTarget.value="";}}/></label><button onClick={()=>void loadWorkspace(companyId)}>Refresh ↻</button></div></header>
    <div className="fieldwork-content">
      <div className="fieldwork-hero"><div><small>COMMERCIAL CONTROL TOWER · ADDIS ABABA</small><h1>Move goods.<br/><em>Know the economics.</em></h1><p>Retailer demand → supplier verification → transport → landed cost → founder decision.</p></div><div className="fieldwork-orb"><b>P</b><small>TRADE</small></div></div>
      <div className="fieldwork-category"><div><small>FIRST-CATEGORY HYPOTHESIS · NOT PURCHASE APPROVAL</small><b>{category}</b></div><input aria-label="Edit category hypothesis" value={category} onChange={e=>setCategory(e.target.value)}/></div>
      {error&&<div className="fieldwork-alert" role="alert">{error}</div>}{notice&&<div className="fieldwork-notice" role="status">{notice}</div>}{backupError&&<div className="fieldwork-alert" role="status">{backupError} The database remains unaffected.</div>}
      <section className="fieldwork-import"><div><small>LEGACY DATA MIGRATION</small><h2>{pendingRows.length} browser record(s) awaiting import</h2><p>Records are validated and mapped to existing company zones before import. The local backup is retained even after successful import.</p></div><button disabled={!pendingRows.length||importBusy||!zones.length} onClick={()=>void importLegacy()}>{importBusy?"Importing…":"Import validated records →"}</button></section>
      {pendingRows.length>0&&<section className="fieldwork-mapping"><div className="fieldwork-sectionhead"><div><small>IMPORT PREVIEW / ZONE MAPPING</small><h2>Resolve source locations</h2></div><span>{pendingRows.length} pending</span></div>{pendingRows.map(row=>{
        const delivery=row.kind==="delivery";
        const primaryKey=delivery?"destination":"zone";
        const primaryValue=zoneAssignments[row.id]?.[primaryKey]||autoZone(row.zone);
        const originValue=zoneAssignments[row.id]?.origin||autoZone(row.originZone || row.name);
        return <div className="mapping-row" key={row.id}><div><b>{row.kind.toUpperCase()} · {row.name||row.sku||row.id}</b><small>{row.date} · Original zone: {row.zone||"not specified"}</small></div><label>{delivery?"Destination zone":"Assign zone"}<select value={primaryValue} onChange={e=>assign(row.id,primaryKey,e.target.value)}><option value="">Choose verified zone…</option>{zones.map(z=><option key={z.id} value={z.id}>{z.name}</option>)}</select></label>{delivery&&<label>Origin zone<select value={originValue} onChange={e=>assign(row.id,"origin",e.target.value)}><option value="">Choose verified origin…</option>{zones.map(z=><option key={z.id} value={z.id}>{z.name}</option>)}</select></label>}</div>;
      })}</section>}
      {tab==="overview"?<><div className="fieldwork-sectionhead"><div><small>FIELDWORK STATUS</small><h2>Commercial evidence, not dashboard theatre.</h2></div><span className="fieldwork-pill">DATABASE MODE</span></div><div className="fieldwork-metrics">{[["Retailer interviews",group("retailer").length],["Observed purchases",observed],["Stated interest",stated],["Supplier records",group("supplier").length],["Delivery quotes",group("delivery").length],["SKU models",group("sku").length]].map(([label,value])=><div className="fieldwork-metric" key={String(label)}><small>{label}</small><b>{value}</b><span>Company records</span></div>)}</div><div className="fieldwork-panels"><section><small>EVIDENCE PIPELINE</small><h3>From demand to decision</h3>{[["A","Retailer demand","retailer"],["B","Supplier verification","supplier"],["C","Transport quotations","delivery"],["D","SKU contribution","sku"],["E","Founder review","decision"]].map(x=><div className="fieldwork-pipe" key={x[0]}><i>{x[0]}</i><span>{x[1]}</span><b>{group(x[2]).length}</b></div>)}</section><section><small>COMMERCIAL GEOGRAPHY</small><h3>Addis observation zones</h3><div className="fieldwork-zone-list">{zones.map(z=><span key={z.id}>{z.name}<small>Discovery / fieldwork zone</small></span>)}</div><p>Zone names are discovery candidates, not verified customers, suppliers or routes.</p></section></div><div className="fieldwork-panels"><section><small>DEMAND QUALITY</small><h3>Observed vs stated</h3><div className="fieldwork-split"><b>{observed}<small>Observed purchase</small></b><b>{stated}<small>Stated interest only</small></b></div></section><section><small>ECONOMIC SIGNAL</small><h3>Average modeled contribution</h3><div className="fieldwork-big">{contribution.length?money(avg):"—"}</div><p>Indicative model from entered records, not a verified financial result.</p></section></div></>:<><div className="fieldwork-page-title"><small>FIELDWORK / {TABS.indexOf(tab).toString().padStart(2,"0")}</small><h2>{LABELS[tab]}</h2><p>{({retailers:"Record observed purchases separately from stated interest.",suppliers:"Record physical verification and comparable supplier quotations.",delivery:"Capture real origin-destination quotations for realistic loads.",economics:"Calculate landed cost and contribution per saleable unit in ETB.",zones:"Record Founder A zone decisions; a decision log is not purchase approval."} as Record<string,string>)[tab]}</p></div>
      <form className="fieldwork-form" onSubmit={saveRecord}><h3>{tab==="retailers"?"New retailer interview":tab==="suppliers"?"New supplier record":tab==="delivery"?"New delivery quotation":tab==="economics"?"New SKU cost model":"Founder A zone decision log"}</h3><div className="fieldwork-fields"><label>Date<input type="date" name="date" required defaultValue={new Date().toISOString().slice(0,10)}/></label>{tab!=="delivery"&&<label>Zone<select name="zone" required><option value="">Choose zone…</option>{zones.map(z=><option key={z.id} value={z.id}>{z.name}</option>)}</select></label>}{tab==="delivery"&&<><label>Origin zone<select name="origin" required><option value="">Choose origin…</option>{zones.map(z=><option key={z.id} value={z.id}>{z.name}</option>)}</select></label><label>Destination zone<select name="zone" required><option value="">Choose destination…</option>{zones.map(z=><option key={z.id} value={z.id}>{z.name}</option>)}</select></label></>}<label>{tab==="retailers"?"Anonymous shop code":tab==="suppliers"?"Supplier code":tab==="delivery"?"Carrier / quote reference":tab==="economics"?"Pack size":"Decision rationale title"}<input name="name" placeholder="Enter verified detail"/></label><label>SKU / Product<select name="sku"><option value="">Unassigned / not applicable</option>{products.map(p=><option key={p.id} value={p.name}>{p.name}</option>)}</select></label>
      {tab==="retailers"&&<><label>Purchase evidence<select name="status"><option>Observed purchase</option><option>Stated interest only</option><option>No current demand</option></select></label><label>Observed quantity<input type="number" min="0" step="0.001" name="qty"/></label><label>Current unit purchase price (ETB)<input type="number" min="0" step=".01" name="price"/></label><label>Stated monthly quantity (preserved in notes)<input type="number" min="0" step=".001" name="cost"/></label></>}
      {tab==="suppliers"&&<><label>Verification status<select name="status"><option>Not yet verified</option><option>Premises visited</option><option>Stock physically checked</option><option>Identity and licence checked</option></select></label><label>Minimum order quantity<input type="number" min="0" step=".001" name="qty"/></label><label>Quoted unit price (ETB)<input type="number" min="0" step=".01" name="price"/></label><label>Lead time days<input type="number" min="0" step="1" name="cost"/></label></>}
      {tab==="delivery"&&<><label>Load weight kg<input type="number" min="0" step=".01" name="qty"/></label><label>Transport quote ETB<input type="number" min="0" step=".01" name="price"/></label><label>Handling ETB<input type="number" min="0" step=".01" name="cost"/></label></>}
      {tab==="economics"&&<><label>Expected net selling price / unit<input type="number" min="0" step=".01" name="price"/></label><label>Supplier cost / unit<input type="number" min="0" step=".01" name="supplier"/></label><label>Freight / unit<input type="number" min="0" step=".01" name="freight"/></label><label>Handling / unit<input type="number" min="0" step=".01" name="handling"/></label><label>Non-recoverable tax & duties / unit<input type="number" min="0" step=".01" name="tax"/></label><label>Expected loss / shrink / unit<input type="number" min="0" step=".01" name="loss"/></label><label>Payment cost / unit<input type="number" min="0" step=".01" name="payment"/></label><label>Variable delivery / unit<input type="number" min="0" step=".01" name="delivery"/></label></>}
      {tab==="zones"&&<label>Decision<select name="status"><option>INSUFFICIENT EVIDENCE</option><option>GO TO NEXT VALIDATION</option><option>REVISE</option><option>STOP</option></select></label>}
      <label className="fieldwork-wide">Evidence reference / notes<textarea name="notes" rows={3} placeholder="Quote reference, receipt evidence, source, limitations, next verification…"/></label></div><button className="fieldwork-primary" disabled={formBusy}>{formBusy?"Saving…":"Save to company database"}</button></form>
      <section className="fieldwork-table"><div className="fieldwork-tablehead"><h3>Register <small>{current.length} records</small></h3><button onClick={exportCsv}>Export CSV ↓</button></div>{current.length?<div className="fieldwork-scroll"><table><thead><tr><th>Date</th><th>Zone / route</th><th>Record</th><th>SKU</th><th>Status</th><th>Qty</th><th>Price</th><th>Cost</th><th>Evidence</th></tr></thead><tbody>{current.map(r=><tr key={r.id}><td>{r.date}</td><td>{r.kind==="delivery"?(r.originZone||"Origin")+" → "+r.zone:r.zone}</td><td>{r.name}</td><td>{r.sku}</td><td>{r.status}</td><td>{r.qty||"—"}</td><td>{r.price?money(r.price):"—"}</td><td>{r.cost?money(r.cost):"—"}</td><td>{r.notes}</td></tr>)}</tbody></table></div>:<div className="fieldwork-empty">No records yet. Blank registers are intentional; no demand, supplier or route data has been fabricated.</div>}</section></>}
      <footer className="fieldwork-footer">PALMA TRADE OS · COMPANY-SCOPED DATABASE <span>LOCAL STORAGE RETAINED AS RECOVERY BACKUP</span></footer>
    </div></section>
  </main>;
}
