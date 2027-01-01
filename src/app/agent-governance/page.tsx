"use client";

import Link from "next/link";
import { useCallback,useEffect,useState,type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Agent={id:string;agent_key:string;display_name:string;purpose:string;owner_role:string;status:string;allowed_actions:string[];allowed_tools:string[];created_at:string};
type EventRow={id:string;agent_id:string;event_type:string;action_name:string;tool_name:string|null;outcome:string;occurred_at:string};
type Alert={id:string;agent_id:string;severity:string;signal_code:string;evidence:Record<string,unknown>;status:string;created_at:string;review_reason:string|null};
const short=(id:string)=>id.slice(0,8);

export default function AgentGovernancePage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [companyId,setCompanyId]=useState("");
 const [agents,setAgents]=useState<Agent[]>([]);
 const [events,setEvents]=useState<EventRow[]>([]);
 const [alerts,setAlerts]=useState<Alert[]>([]);
 const [loading,setLoading]=useState(true);
 const [busy,setBusy]=useState(false);
 const [error,setError]=useState("");
 const [notice,setNotice]=useState("");
 const [formOpen,setFormOpen]=useState(false);
 const [reviewReasons,setReviewReasons]=useState<Record<string,string>>({});

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");
  try{
   const db=createClient();
   const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
   const {data:memberRows,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;
   if(!memberRows?.length)throw new Error("No active company membership.");
   const active=memberRows as Membership[];setMemberships(active);
   const company=selected&&active.some(m=>m.company_id===selected)?selected:active[0].company_id;setCompanyId(company);
   const [a,e,d]=await Promise.all([
    db.from("agent_registry").select("id,agent_key,display_name,purpose,owner_role,status,allowed_actions,allowed_tools,created_at").eq("company_id",company).order("created_at",{ascending:false}),
    db.from("agent_events").select("id,agent_id,event_type,action_name,tool_name,outcome,occurred_at").eq("company_id",company).order("occurred_at",{ascending:false}).limit(50),
    db.from("agent_drift_alerts").select("id,agent_id,severity,signal_code,evidence,status,created_at,review_reason").eq("company_id",company).order("created_at",{ascending:false}).limit(100)
   ]);
   for(const r of [a,e,d])if(r.error)throw r.error;
   setAgents((a.data||[]) as Agent[]);setEvents((e.data||[]) as EventRow[]);setAlerts((d.data||[]) as Alert[]);
  }catch(e){setError(e instanceof Error?e.message:"Agent governance could not be loaded.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{void load();},[load]);

 async function register(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy)return;
  const form=event.currentTarget;
  const data=new FormData(event.currentTarget);
  const agentKey=String(data.get("agent_key")||"").trim();
  const name=String(data.get("display_name")||"").trim();
  const purpose=String(data.get("purpose")||"").trim();
  const ownerRole=String(data.get("owner_role")||"");
  const actions=String(data.get("allowed_actions")||"").split(",").map(x=>x.trim()).filter(Boolean);
  const tools=String(data.get("allowed_tools")||"").split(",").map(x=>x.trim()).filter(Boolean);
  if(agentKey.length<3||name.length<2||purpose.length<10||!actions.length||actions.length>30){
   setError("Provide a valid key, name, purpose and between 1 and 30 declared actions.");return;
  }
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {data:{user}}=await db.auth.getUser();
   if(!user)throw new Error("Session expired. Sign in again.");
   const {error:insertError}=await db.from("agent_registry").insert({
    company_id:companyId,agent_key:agentKey,display_name:name,purpose,owner_role:ownerRole,
    allowed_actions:actions,allowed_tools:tools,created_by:user.id
   });
   if(insertError)throw insertError;
   setNotice("Agent registered. Declared actions are governance metadata; database permissions remain the enforcement boundary.");
   setFormOpen(false);form.reset();await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Agent registration failed.");}
  finally{setBusy(false);}
 }

 async function review(alertId:string,status:"acknowledged"|"resolved"){
  if(busy)return;const reason=(reviewReasons[alertId]||"").trim();
  if(reason.length<5){setError("Enter a review reason of at least five characters.");return;}
  setBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {data,error:rpcError}=await db.rpc("review_agent_drift_alert",{
    p_alert_id:alertId,p_status:status,p_reason:reason
   });
   if(rpcError)throw rpcError;if(!data)throw new Error("Alert review was not recorded.");
   setNotice("Alert review recorded with immutable audit evidence.");
   setReviewReasons(rows=>({...rows,[alertId]:""}));await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Alert review failed.");}
  finally{setBusy(false);}
 }
 const agentName=(id:string)=>agents.find(a=>a.id===id)?.display_name||short(id);
 const role=memberships.find(m=>m.company_id===companyId)?.role;
 const canReview=role==="founder_a"||role==="finance";
 const openAlerts=alerts.filter(a=>a.status==="open");
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / AGENT GOVERNANCE</p><h1>Loading governance records…</h1></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma"/><span> / AGENT GOVERNANCE</span></Link>
   <div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{short(m.company_id)} · {m.role}</option>)}</select>}
    <Link href="/procurement">Procurement</Link><Link href="/accounting">Accounting</Link><button className="module-secondary" onClick={()=>void load(companyId)}>Refresh ↻</button>
   </div>
  </header>
  <section className="module-hero"><p className="eyebrow">PALMA / CONTROL PLANE</p><h1>Agent governance</h1><p>Register AI agents, inspect append-only runtime telemetry and review behavioural drift alerts. This is observe-and-review infrastructure; existing database permissions and human approval controls remain authoritative.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis"><div><small>Registered agents</small><b>{agents.length}</b></div><div><small>Open alerts</small><b>{openAlerts.length}</b></div><div><small>Critical alerts</small><b>{openAlerts.filter(a=>a.severity==="critical").length}</b></div><div><small>Recent events</small><b>{events.length}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">GOVERNANCE / 01</p><h2>Agent registry</h2><p>Every agent must have a company owner, purpose and declared action scope. Only Founder A can register agents.</p></div><button onClick={()=>setFormOpen(v=>!v)} disabled={busy||role!=="founder_a"}>{formOpen?"Close":"Register agent +"}</button></div>
   {formOpen&&<form className="module-form" onSubmit={register}>
    <label>Agent key<input name="agent_key" required minLength={3} maxLength={100} placeholder="palma-procurement-agent"/></label>
    <label>Display name<input name="display_name" required minLength={2} maxLength={120}/></label>
    <label>Purpose<textarea name="purpose" required minLength={10} maxLength={1000}/></label>
    <label>Accountable owner role<select name="owner_role" defaultValue="operations"><option value="founder_a">Founder A</option><option value="finance">Finance</option><option value="operations">Operations</option><option value="sales">Sales</option><option value="technology">Technology</option></select></label>
    <label>Declared allowed actions (comma-separated)<input name="allowed_actions" required placeholder="read_purchase_orders, prepare_purchase_order"/></label>
    <label>Declared tool identifiers (comma-separated)<input name="allowed_tools" placeholder="procurement.read, procurement.prepare"/></label>
    <div className="module-span module-form-actions"><button type="submit" disabled={busy}>{busy?"Registering…":"Register agent"}</button></div>
    <p className="module-span">Declared actions are metadata, not access control. Do not give an agent database or payment authority through this form.</p>
   </form>}
   {agents.length?<div className="module-table-wrap"><table><thead><tr><th>Agent</th><th>Purpose</th><th>Owner</th><th>Declared actions / tools</th><th>Status</th></tr></thead><tbody>{agents.map(a=><tr key={a.id}><td><b>{a.display_name}</b><small>{a.agent_key}</small></td><td>{a.purpose}</td><td>{a.owner_role.replaceAll("_"," ")}</td><td><b>Actions:</b> {(a.allowed_actions||[]).join(", ")}<small><b>Tools:</b> {(a.allowed_tools||[]).join(", ")||"None"}</small></td><td><span className="module-status">{a.status}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No agents registered for this company.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">GOVERNANCE / 02</p><h2>Behavioural drift alerts</h2><p>Policy violations and unauthorised actions are critical; unexpected tools are high; retry and baseline deviations require human review.</p></div></div>
   {alerts.length?<div className="module-table-wrap"><table><thead><tr><th>Severity / signal</th><th>Agent</th><th>Evidence</th><th>Status</th><th>Review</th></tr></thead><tbody>{alerts.map(a=><tr key={a.id}><td><b>{a.severity.toUpperCase()}</b><small>{a.signal_code.replaceAll("_"," ")}</small></td><td>{agentName(a.agent_id)}</td><td><code>{JSON.stringify(a.evidence)}</code></td><td><span className="module-status">{a.status}</span>{a.review_reason&&<small>{a.review_reason}</small>}</td><td>{(a.status==="open"||a.status==="acknowledged")&&canReview?<div className="module-form-actions"><input aria-label="Review reason" value={reviewReasons[a.id]||""} onChange={e=>setReviewReasons(rows=>({...rows,[a.id]:e.target.value}))} placeholder="Review reason"/>{a.status==="open"&&<button className="module-inline" disabled={busy} onClick={()=>void review(a.id,"acknowledged")}>Acknowledge</button>}<button className="module-inline" disabled={busy} onClick={()=>void review(a.id,"resolved")}>Resolve</button></div>:(a.status==="open"||a.status==="acknowledged")?"Founder A / Finance review required":"—"}</td></tr>)}</tbody></table></div>:<div className="module-empty">No drift alerts recorded. This is not proof of agent safety; telemetry must first be integrated into trusted runtime middleware.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">GOVERNANCE / 03</p><h2>Runtime telemetry</h2><p>Latest 50 decisions, tool calls, delegations, policy checks, task outcomes and errors.</p></div></div>
   {events.length?<div className="module-table-wrap"><table><thead><tr><th>Time</th><th>Agent</th><th>Event</th><th>Action / tool</th><th>Outcome</th></tr></thead><tbody>{events.map(e=><tr key={e.id}><td>{new Date(e.occurred_at).toLocaleString()}</td><td>{agentName(e.agent_id)}</td><td>{e.event_type}</td><td>{e.action_name}{e.tool_name&&<small>{e.tool_name}</small>}</td><td><span className="module-status">{e.outcome}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No telemetry events yet. A trusted server-side agent runtime must call the service-role-only ingestion function; browser clients cannot write events.</div>}
  </section>
  <div className="module-boundary"><b>Control boundary</b><p>OCEAN values are operational proxies, not model personality measurements or employee assessments. A proxy deviation raises an alert only; it never automatically suspends an agent or authorises a financial action. The service-role key must remain server-side. The declared action list does not replace RLS, database privileges, approval workflows or maker-checker controls.</p></div>
  <footer className="module-footer">PALMA TECH SOLUTIONS · AGENT GOVERNANCE · {new Date().getFullYear()}</footer>
 </main>;
}
