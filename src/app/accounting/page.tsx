"use client";

import Link from "next/link";

import { useCallback,useEffect,useState } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Account={id:string;code:string;account_name:string;account_type:string;normal_balance:string;active:boolean;is_control_account:boolean;is_system_account:boolean};
type Period={id:string;period_name:string;starts_on:string;ends_on:string;status:string;closed_at:string|null};
type Entry={id:string;entry_number:string;entry_date:string;description:string;source_module:string;source_reference:string|null;currency:string;status:string;created_by:string|null;posted_by:string|null;posted_at:string|null};
type Line={id:string;journal_entry_id:string;line_number:number;account_id:string;debit:string|number;credit:string|number;memo:string|null};
const amount=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);

export default function AccountingPage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [companyId,setCompanyId]=useState("");
 const [accounts,setAccounts]=useState<Account[]>([]);
 const [periods,setPeriods]=useState<Period[]>([]);
 const [entries,setEntries]=useState<Entry[]>([]);
 const [lines,setLines]=useState<Line[]>([]);
 const [loading,setLoading]=useState(true);
 const [error,setError]=useState("");
 const [refreshedAt,setRefreshedAt]=useState("");

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setCompanyId("");setAccounts([]);setPeriods([]);setEntries([]);setLines([]);
  try{
   const db=createClient();const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
   const {data:m,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!m?.length)throw new Error("No active company membership.");
   setMemberships(m);const company=selected&&m.some(x=>x.company_id===selected)?selected:m[0].company_id;setCompanyId(company);
   const results=await Promise.all([
    db.from("chart_of_accounts").select("id,code,account_name,account_type,normal_balance,active,is_control_account,is_system_account").eq("company_id",company).order("code"),
    db.from("accounting_periods").select("id,period_name,starts_on,ends_on,status,closed_at").eq("company_id",company).order("starts_on",{ascending:false}),
    db.from("journal_entries").select("id,entry_number,entry_date,description,source_module,source_reference,currency,status,created_by,posted_by,posted_at").eq("company_id",company).order("entry_date",{ascending:false}).limit(200),
   ]);
   for(const result of results)if(result.error)throw result.error;
   setAccounts(results[0].data||[]);setPeriods(results[1].data||[]);setEntries(results[2].data||[]);
   const entryIds=(results[2].data||[]).map(x=>x.id);
   if(entryIds.length){const {data:journalLines,error:lineError}=await db.from("journal_lines").select("id,journal_entry_id,line_number,account_id,debit,credit,memo").eq("company_id",company).in("journal_entry_id",entryIds).order("line_number");if(lineError)throw lineError;setLines(journalLines||[]);}else setLines([]);
   setRefreshedAt(new Date().toLocaleTimeString());
  }catch(e){setError(e instanceof Error?e.message:"Unable to load accounting records.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{void load();},[load]);
 const accountName=(id:string)=>{const a=accounts.find(x=>x.id===id);return a?a.code+" · "+a.account_name:"Unknown account";};
 const posted=entries.filter(e=>e.status==="posted").length,drafts=entries.filter(e=>e.status==="draft").length;
 const totalDebits=(entryId:string)=>lines.filter(l=>l.journal_entry_id===entryId).reduce((s,l)=>s+Number(l.debit||0),0);
 const totalCredits=(entryId:string)=>lines.filter(l=>l.journal_entry_id===entryId).reduce((s,l)=>s+Number(l.credit||0),0);
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / ACCOUNTING</p><h1>Loading company accounting records…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Accounting workspace unavailable</h1><p>{error}</p><a href="/login">Sign in</a></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span> / ACCOUNTING</span></Link><div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}<a href="/procurement">Procurement →</a><a href="/pilot">Commercial fieldwork</a><button className="module-secondary" onClick={()=>void load(companyId)}>Refresh ↻</button></div></header>
  <section className="module-hero"><p className="eyebrow">AUTHENTICATED · READ-ONLY FINANCIAL CONTROL</p><h1>Accounting control</h1><p>Chart of accounts, period status and journal visibility. This release does not create, approve or post financial entries.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}
  <section className="module-kpis"><div><small>Chart accounts</small><b>{accounts.length}</b></div><div><small>Accounting periods</small><b>{periods.length}</b></div><div><small>Posted journals</small><b>{posted}</b></div><div><small>Draft journals</small><b>{drafts}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 01</p><h2>Accounting periods</h2><p>Only an open period can accept a posted journal. No period is created automatically.</p></div></div>
   {periods.length?<div className="module-table-wrap"><table><thead><tr><th>Period</th><th>Start</th><th>End</th><th>Status</th><th>Closed at</th></tr></thead><tbody>{periods.map(p=><tr key={p.id}><td>{p.period_name}</td><td>{p.starts_on}</td><td>{p.ends_on}</td><td><span className="module-status">{p.status}</span></td><td>{p.closed_at?new Date(p.closed_at).toLocaleString():"—"}</td></tr>)}</tbody></table></div>:<div className="module-empty">No accounting periods have been opened. Journal posting must remain blocked until a valid period is created and authorised.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 02</p><h2>Chart of accounts</h2><p>Tenant-scoped account definitions from the existing production database.</p></div></div>
   {accounts.length?<div className="module-table-wrap"><table><thead><tr><th>Code</th><th>Account</th><th>Type</th><th>Normal balance</th><th>Control</th><th>Status</th></tr></thead><tbody>{accounts.map(a=><tr key={a.id}><td>{a.code}</td><td>{a.account_name}{a.is_system_account&&<small className="module-tag">SYSTEM</small>}</td><td>{a.account_type.replaceAll("_"," ")}</td><td>{a.normal_balance}</td><td>{a.is_control_account?"Yes":"—"}</td><td><span className="module-status">{a.active?"Active":"Inactive"}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No chart-of-accounts records are available to this company.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 03</p><h2>Journal register</h2><p>Posted entries are immutable. Corrections require reversing entries, not editing posted history.</p></div></div>
   {entries.length?entries.map(entry=><article className="journal-card" key={entry.id}><div className="journal-card-head"><div><b>{entry.entry_number}</b><span>{entry.entry_date} · {entry.source_module}</span></div><span className="module-status">{entry.status}</span></div><p>{entry.description}</p><div className="module-table-wrap"><table><thead><tr><th>Line</th><th>Account</th><th>Memo</th><th>Debit</th><th>Credit</th></tr></thead><tbody>{lines.filter(l=>l.journal_entry_id===entry.id).map(l=><tr key={l.id}><td>{l.line_number}</td><td>{accountName(l.account_id)}</td><td>{l.memo||"—"}</td><td>{amount(l.debit)}</td><td>{amount(l.credit)}</td></tr>)}</tbody></table></div><div className="journal-totals"><span>Debits <b>{amount(totalDebits(entry.id))}</b></span><span>Credits <b>{amount(totalCredits(entry.id))}</b></span><span>Posted by <b>{entry.posted_by||"—"}</b></span></div></article>):<div className="module-empty">No journal entries exist yet. The existing finance engine can calculate and validate proposed journals, but posting requires a separately authorised server-side workflow.</div>}
  </section>
  <div className="module-boundary"><b>Financial integrity boundary</b><p>Journal creation, approval and posting are deliberately unavailable in this read-only release. The next integration will persist procurement journal proposals, enforce distinct preparer/approver/poster identities in PostgreSQL, require an open accounting period and use the existing immutable posted-entry controls.</p></div>
  <footer className="module-footer">PALMA · ACCOUNTING CONTROL · {refreshedAt?"LAST REFRESH "+refreshedAt:""}</footer>
 </main>;
}
