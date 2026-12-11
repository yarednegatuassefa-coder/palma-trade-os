"use client";

import Link from "next/link";

import { useCallback,useEffect,useState,type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Account={id:string;code:string;account_name:string;account_type:string;normal_balance:string;active:boolean;is_control_account:boolean;is_system_account:boolean};
type Period={id:string;period_name:string;starts_on:string;ends_on:string;status:string;closed_at:string|null};
type Entry={id:string;entry_number:string;entry_date:string;description:string;source_module:string;source_reference:string|null;currency:string;status:string;created_by:string|null;posted_by:string|null;posted_at:string|null};
type Line={id:string;journal_entry_id:string;line_number:number;account_id:string;debit:string|number;credit:string|number;memo:string|null};
type Approval={id:string;journal_entry_id:string;maker_user_id:string;approver_user_id:string;approval_note:string;approved_at:string};
type JournalLineDraft={account_id:string;debit:string;credit:string;memo:string};
const amount=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);

export default function AccountingPage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [companyId,setCompanyId]=useState("");
 const [accounts,setAccounts]=useState<Account[]>([]);
 const [periods,setPeriods]=useState<Period[]>([]);
 const [entries,setEntries]=useState<Entry[]>([]);
 const [lines,setLines]=useState<Line[]>([]);
 const [approvals,setApprovals]=useState<Approval[]>([]);
 const [userId,setUserId]=useState("");
 const [journalOpen,setJournalOpen]=useState(false);
 const [draftLines,setDraftLines]=useState<JournalLineDraft[]>([{account_id:"",debit:"",credit:"",memo:""},{account_id:"",debit:"",credit:"",memo:""}]);
 const [journalBusy,setJournalBusy]=useState(false);
 const [approvalNote,setApprovalNote]=useState("Reviewed supporting documents and balanced accounting treatment.");
 const [notice,setNotice]=useState("");
 const [loading,setLoading]=useState(true);
 const [error,setError]=useState("");
 const [refreshedAt,setRefreshedAt]=useState("");

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setCompanyId("");setAccounts([]);setPeriods([]);setEntries([]);setLines([]);setApprovals([]);setNotice("");
  try{
   const db=createClient();const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");setUserId(user.id);
   const {data:m,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!m?.length)throw new Error("No active company membership.");
   setMemberships(m);const company=selected&&m.some(x=>x.company_id===selected)?selected:m[0].company_id;setCompanyId(company);
   const results=await Promise.all([
    db.from("chart_of_accounts").select("id,code,account_name,account_type,normal_balance,active,is_control_account,is_system_account").eq("company_id",company).order("code"),
    db.from("accounting_periods").select("id,period_name,starts_on,ends_on,status,closed_at").eq("company_id",company).order("starts_on",{ascending:false}),
    db.from("journal_entries").select("id,entry_number,entry_date,description,source_module,source_reference,currency,status,created_by,posted_by,posted_at").eq("company_id",company).order("entry_date",{ascending:false}).limit(200),\n    db.from("journal_posting_approvals").select("id,journal_entry_id,maker_user_id,approver_user_id,approval_note,approved_at").eq("company_id",company).order("approved_at",{ascending:false}).limit(200),
   ]);
   for(const result of results)if(result.error)throw result.error;
   setAccounts(results[0].data||[]);setPeriods(results[1].data||[]);setEntries(results[2].data||[]);setApprovals(results[3].data||[]);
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
 const canManage=memberships.some(m=>m.company_id===companyId&&["founder_a","finance"].includes(m.role));
 const pendingDrafts=entries.filter(e=>e.status==="draft");
 async function createJournal(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(journalBusy)return;
  const data=new FormData(event.currentTarget);
  const entryNumber=String(data.get("entry_number")||"").trim();
  const entryDate=String(data.get("entry_date")||"");
  const description=String(data.get("description")||"").trim();
  const validAmount=(v:string)=>/^[0-9]{1,12}(?:\.[0-9]{1,2})?$/.test(v)&&Number(v)>0;
  if(!entryNumber||entryNumber.length>80||!entryDate||description.length<5||description.length>500||draftLines.length<2||draftLines.length>100){
   setError("Enter a valid journal number, date, description and at least two lines.");return;
  }
  let debits=0,credits=0;
  for(const line of draftLines){
   const debit=line.debit.trim(),credit=line.credit.trim();
   if(!accounts.some(a=>a.id===line.account_id&&a.active&&!a.is_control_account)||
    ((debit!==""&&Number(debit)>0)===(credit!==""&&Number(credit)>0))||
    (debit!==""&&!validAmount(debit))||(credit!==""&&!validAmount(credit))){
    setError("Each line needs an active non-control account and exactly one positive debit or credit amount.");return;
   }
   debits+=Math.round(Number(debit||0)*100);credits+=Math.round(Number(credit||0)*100);
  }
  if(debits<=0||debits!==credits){setError("Journal debits and credits must balance exactly.");return;}
  setJournalBusy(true);setError("");setNotice("");
  try{
   const db=createClient();
   const {data:journalId,error:rpcError}=await db.rpc("create_journal_entry_with_lines",{
    p_company_id:companyId,p_entry_number:entryNumber,p_entry_date:entryDate,p_description:description,
    p_lines:draftLines.map(line=>({account_id:line.account_id,debit:Number(line.debit||0),credit:Number(line.credit||0),memo:line.memo.trim()||null}))
   });
   if(rpcError)throw rpcError;if(!journalId)throw new Error("Database did not return a journal identifier.");
   setNotice("Journal draft saved. A different Founder A or Finance user must review and post it.");
   setJournalOpen(false);setDraftLines([{account_id:"",debit:"",credit:"",memo:""},{account_id:"",debit:"",credit:"",memo:""}]);
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Journal draft was not saved.");}
  finally{setJournalBusy(false);}
 }
 async function approveJournal(entryId:string){
  if(journalBusy)return;
  if(approvalNote.trim().length<5||approvalNote.trim().length>1000){setError("Approval note must contain 5 to 1,000 characters.");return;}
  setJournalBusy(true);setError("");setNotice("");
  try{
   const db=createClient();const {error:rpcError}=await db.rpc("approve_and_post_journal",{
    p_company_id:companyId,p_journal_entry_id:entryId,p_approval_note:approvalNote.trim()
   });
   if(rpcError)throw rpcError;
   setNotice("Journal approved and posted. The posted entry is immutable.");
   await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Journal was not approved or posted.");}
  finally{setJournalBusy(false);}
 }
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
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 03</p><h2>Manual journal control</h2><p>Drafts are saved atomically; posting requires a different authorised user.</p></div>{canManage&&<button className="module-primary" onClick={()=>setJournalOpen(v=>!v)}>{journalOpen?"Close draft form":"Create journal draft +"}</button>}</div>
   {notice&&<div className="module-success" role="status">{notice}</div>}
   {journalOpen&&<form className="module-form" onSubmit={createJournal}>
    <div className="module-form-grid">
     <label>Journal number<input name="entry_number" required maxLength={80} placeholder="JV-2026-001"/></label>
     <label>Journal date<input name="entry_date" type="date" required/></label>
     <label className="module-span">Description<input name="description" required minLength={5} maxLength={500} placeholder="Reason for this adjustment"/></label>
    </div>
    <div className="module-subhead"><h3>Journal lines</h3><span>{draftLines.length} / 100</span></div>
    {draftLines.map((line,index)=><div className="module-form-grid" key={index}>
     <label>Account<select required value={line.account_id} onChange={e=>setDraftLines(rows=>rows.map((r,i)=>i===index?{...r,account_id:e.target.value}:r))}><option value="">Select account</option>{accounts.filter(a=>a.active&&!a.is_control_account).map(a=><option key={a.id} value={a.id}>{a.code} · {a.account_name}</option>)}</select></label>
     <label>Debit (ETB)<input inputMode="decimal" value={line.debit} onChange={e=>setDraftLines(rows=>rows.map((r,i)=>i===index?{...r,debit:e.target.value,credit:e.target.value?"":r.credit}:r))} placeholder="0.00"/></label>
     <label>Credit (ETB)<input inputMode="decimal" value={line.credit} onChange={e=>setDraftLines(rows=>rows.map((r,i)=>i===index?{...r,credit:e.target.value,debit:e.target.value?"":r.debit}:r))} placeholder="0.00"/></label>
     <label>Memo<input value={line.memo} onChange={e=>setDraftLines(rows=>rows.map((r,i)=>i===index?{...r,memo:e.target.value}:r))} maxLength={250}/></label>
     <div className="module-form-actions"><button type="button" className="module-secondary" disabled={draftLines.length<=2} onClick={()=>setDraftLines(rows=>rows.filter((_,i)=>i!==index))}>Remove line</button></div>
    </div>)}
    <button type="button" className="module-secondary" disabled={draftLines.length>=100} onClick={()=>setDraftLines(rows=>rows.length<100?[...rows,{account_id:"",debit:"",credit:"",memo:""}]:rows)}>Add line +</button>
    <div className="module-form-actions"><button type="submit" disabled={journalBusy}>{journalBusy?"Saving…":"Save balanced draft"}</button></div>
   </form>}
   {pendingDrafts.length>0&&<div className="module-alert"><b>Pending independent approval</b><p>Only a different Founder A or Finance user may post a draft. The maker cannot approve their own entry.</p><label>Approval note<input value={approvalNote} onChange={e=>setApprovalNote(e.target.value)} minLength={5} maxLength={1000}/></label></div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 04</p><h2>Journal register</h2><p>Posted entries are immutable. Corrections require reversing entries, not editing posted history.</p></div></div>
   {entries.length?entries.map(entry=><article className="journal-card" key={entry.id}><div className="journal-card-head"><div><b>{entry.entry_number}</b><span>{entry.entry_date} · {entry.source_module}</span></div><span className="module-status">{entry.status}</span></div><p>{entry.description}</p>{entry.status==="draft"&&canManage&&entry.created_by!==userId&&<button className="module-primary" disabled={journalBusy} onClick={()=>void approveJournal(entry.id)}>Review and approve → Post</button>}<p className="module-meta">Prepared by {entry.created_by||"—"} · Posted by {entry.posted_by||"—"}</p><div className="module-table-wrap"><table><thead><tr><th>Line</th><th>Account</th><th>Memo</th><th>Debit</th><th>Credit</th></tr></thead><tbody>{lines.filter(l=>l.journal_entry_id===entry.id).map(l=><tr key={l.id}><td>{l.line_number}</td><td>{accountName(l.account_id)}</td><td>{l.memo||"—"}</td><td>{amount(l.debit)}</td><td>{amount(l.credit)}</td></tr>)}</tbody></table></div><div className="journal-totals"><span>Debits <b>{amount(totalDebits(entry.id))}</b></span><span>Credits <b>{amount(totalCredits(entry.id))}</b></span><span>Posted by <b>{entry.posted_by||"—"}</b></span></div>{approvals.filter(a=>a.journal_entry_id===entry.id).map(a=><p className="module-meta" key={a.id}>Approved by {a.approver_user_id} · {new Date(a.approved_at).toLocaleString()} · {a.approval_note}</p>)}</article>):<div className="module-empty">No journal entries exist yet. The existing finance engine can calculate and validate proposed journals, but posting requires a separately authorised server-side workflow.</div>}
  </section>
  <div className="module-boundary"><b>Financial integrity boundary</b><p>Manual journals are restricted to Founder A and Finance. The maker cannot approve their own entry; the independent approver must be an active Founder A or Finance member. Posting requires a balanced journal and an open accounting period. Direct client writes to journal tables are disabled, and posted entries and approval evidence are immutable. Control accounts are excluded from manual journals pending dedicated subledger integrations.</p></div>
  <footer className="module-footer">PALMA · ACCOUNTING CONTROL · {refreshedAt?"LAST REFRESH "+refreshedAt:""}</footer>
 </main>;
}
