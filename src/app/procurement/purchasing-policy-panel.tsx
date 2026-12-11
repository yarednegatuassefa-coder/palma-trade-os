"use client";

import { useCallback,useEffect,useState,type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

type Policy={id:string;policy_name:string;subject_role:string;currency:string;per_transaction_limit:string|number;per_commitment_group_limit:string|number;monthly_limit:string|number;effective_from:string;effective_until:string|null;status:string;version:number;rationale:string;activated_at:string|null};
type Props={companyId:string;role:string|undefined};
const localDateTime=(d:Date)=>new Date(d.getTime()-d.getTimezoneOffset()*60000).toISOString().slice(0,16);
const money=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);

export default function PurchasingPolicyPanel({companyId,role}:Props){
 const [policies,setPolicies]=useState<Policy[]>([]);
 const [open,setOpen]=useState(false);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const load=useCallback(async()=>{
  if(!companyId)return;
  const db=createClient();
  const {data,error}=await db.from("purchase_authority_policies")
   .select("id,policy_name,subject_role,currency,per_transaction_limit,per_commitment_group_limit,monthly_limit,effective_from,effective_until,status,version,rationale,activated_at")
   .eq("company_id",companyId).order("version",{ascending:false});
  if(error)setError(error.message);else setPolicies(data||[]);
 },[companyId]);
 useEffect(()=>{void load();},[load]);
 async function propose(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;
  const form=e.currentTarget;const d=new FormData(form);
  const name=String(d.get("policy_name")||"").trim();
  const role="founder_b";
  const per=String(d.get("per_transaction_limit")||"");
  const group=String(d.get("per_commitment_group_limit")||"");
  const month=String(d.get("monthly_limit")||"");
  const rationale=String(d.get("rationale")||"").trim();
  const effective=String(d.get("effective_from")||"");
  const amount=/^\d{1,14}(?:\.\d{1,2})?$/.test(per)&&Number(per)>0&&/^\d{1,14}(?:\.\d{1,2})?$/.test(group)&&Number(group)>0&&/^\d{1,14}(?:\.\d{1,2})?$/.test(month)&&Number(month)>0;
  if(name.length<3||rationale.length<12||!amount||!effective){setError("Enter a policy name, reason, valid ETB limits and effective date.");return;}
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {data:{user}}=await db.auth.getUser();
   if(!user)throw new Error("Session expired. Sign in again.");
   const {error}=await db.from("purchase_authority_policies").insert({
    company_id:companyId,policy_name:name,subject_role:role,currency:"ETB",
    per_transaction_limit:per,per_commitment_group_limit:group,monthly_limit:month,
    effective_from:new Date(effective).toISOString(),status:"draft",rationale,created_by:user.id
   });
   if(error)throw error;
   setNotice("Policy proposal saved. It does not change purchasing authority until Founder A activates it.");
   form.reset();setOpen(false);await load();
  }catch(err){setError(err instanceof Error?err.message:"Policy proposal could not be saved.");}
  finally{setBusy(false);}
 }
 async function activate(id:string){
  if(busy)return;
  if(!window.confirm("Activate this policy prospectively? The previous policy will remain effective until this policy's effective date."))return;
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {error}=await db.rpc("activate_purchase_authority_policy",{p_policy_id:id});
   if(error)throw error;
   setNotice("Policy activated. Existing purchase orders retain the policy version recorded at approval.");
   await load();
  }catch(err){setError(err instanceof Error?err.message:"Policy activation failed.");}
  finally{setBusy(false);}
 }
 const now=new Date();\n const active=policies.find(p=>(p.status==="active"||p.status==="superseded")&&new Date(p.effective_from)<=now&&(!p.effective_until||new Date(p.effective_until)>now));
 return <section className="module-section">
  <div className="module-section-head"><div><p className="eyebrow">GOVERNANCE / DELEGATED AUTHORITY</p><h2>Purchasing policy versions</h2><p>Limits are company policy data. Proposals do not take effect until Founder A activates them; every approved order stores the policy version used.</p></div>
   <button onClick={()=>setOpen(v=>!v)}>{open?"Close":"Propose policy change +"}</button>
  </div>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  {active?<div className="module-boundary"><b>Currently configured policy · {active.policy_name}</b><p>Per transaction: {money(active.per_transaction_limit)} · Per related commitment: {money(active.per_commitment_group_limit)} · Monthly: {money(active.monthly_limit)} · Effective: {new Date(active.effective_from).toLocaleString()}</p></div>:<div className="module-empty">No active policy version is configured. Founder A must activate a policy before delegated approvals can proceed.</div>}
  {open&&<form className="module-form module-form-grid" onSubmit={propose}>
   <label>Policy name<input name="policy_name" required minLength={3} defaultValue="Revised Founder B delegation"/></label>
   <label>Applies to role<input value="Founder B" readOnly/><input type="hidden" name="subject_role" value="founder_b"/></label>
   <label>Per-transaction limit (ETB)<input name="per_transaction_limit" inputMode="decimal" required placeholder="2000"/></label>
   <label>Per-related-commitment limit (ETB)<input name="per_commitment_group_limit" inputMode="decimal" required placeholder="2000"/></label>
   <label>Monthly limit (ETB)<input name="monthly_limit" inputMode="decimal" required placeholder="10000"/></label>
   <label>Effective from<input name="effective_from" type="datetime-local" required defaultValue={localDateTime(new Date(Date.now()+86400000))}/></label>
   <label className="module-span">Business rationale<textarea name="rationale" required minLength={12} maxLength={1000} rows={3}/></label>
   <div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Save draft proposal"}</button><button type="button" className="module-secondary" onClick={()=>setOpen(false)}>Cancel</button></div>
  </form>}
  {policies.length>0&&<div className="module-table-wrap"><table><thead><tr><th>Version</th><th>Policy</th><th>Role</th><th>Transaction</th><th>Related group</th><th>Monthly</th><th>Effective from</th><th>Status / action</th></tr></thead><tbody>
   {policies.map(p=><tr key={p.id}><td>v{p.version}</td><td>{p.policy_name}<br/><small>{p.rationale}</small></td><td>{p.subject_role.replaceAll("_"," ")}</td><td>{money(p.per_transaction_limit)}</td><td>{money(p.per_commitment_group_limit)}</td><td>{money(p.monthly_limit)}</td><td>{new Date(p.effective_from).toLocaleString()}</td><td><span className="module-status">{p.status}</span>{p.status==="draft"&&role==="founder_a"&&<button className="module-inline" disabled={busy} onClick={()=>void activate(p.id)}>Activate</button>}</td></tr>)}
  </tbody></table></div>}
 </section>;
}
