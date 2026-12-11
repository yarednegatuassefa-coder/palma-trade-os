"use client";

import Link from "next/link";

import { useCallback,useEffect,useState,type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership={company_id:string;role:string};
type Account={id:string;code:string;account_name:string;account_type:string;normal_balance:string;active:boolean;is_control_account:boolean;is_system_account:boolean};
type Period={id:string;period_name:string;starts_on:string;ends_on:string;status:string;closed_at:string|null;closed_by:string|null};
type Entry={id:string;entry_number:string;entry_date:string;description:string;source_module:string;source_reference:string|null;currency:string;status:string;created_by:string|null;approved_by:string|null;approved_at:string|null;posted_by:string|null;posted_at:string|null};
type JournalLineDraft={account_id:string;debit:string;credit:string;memo:string};
type Line={id:string;journal_entry_id:string;line_number:number;account_id:string;debit:string|number;credit:string|number;memo:string|null};
type TrialBalanceRow={account_id:string;account_code:string;account_name:string;account_type:string;normal_balance:string;debit_balance:string|number;credit_balance:string|number};
const amount=(v:string|number)=>new Intl.NumberFormat("en-ET",{style:"currency",currency:"ETB",maximumFractionDigits:2}).format(Number(v)||0);
const ethiopiaToday=()=>new Intl.DateTimeFormat("en-CA",{timeZone:"Africa/Addis_Ababa",year:"numeric",month:"2-digit",day:"2-digit"}).format(new Date());

export default function AccountingPage(){
 const [memberships,setMemberships]=useState<Membership[]>([]);
 const [userId,setUserId]=useState("");
 const [companyId,setCompanyId]=useState("");
 const [accounts,setAccounts]=useState<Account[]>([]);
 const [periods,setPeriods]=useState<Period[]>([]);
 const [entries,setEntries]=useState<Entry[]>([]);
 const [lines,setLines]=useState<Line[]>([]);
 const [trialBalance,setTrialBalance]=useState<TrialBalanceRow[]>([]);
 const [trialBalanceDate,setTrialBalanceDate]=useState(ethiopiaToday());
 const [trialBalanceLoading,setTrialBalanceLoading]=useState(false);
 const [trialBalanceError,setTrialBalanceError]=useState("");
 const [loading,setLoading]=useState(true);
 const [error,setError]=useState("");
 const [refreshedAt,setRefreshedAt]=useState("");
 const [busy,setBusy]=useState(false);
 const [notice,setNotice]=useState("");
 const [periodOpen,setPeriodOpen]=useState(false);
 const [journalOpen,setJournalOpen]=useState(false);
 const [journalLinesDraft,setJournalLinesDraft]=useState<JournalLineDraft[]>([{account_id:"",debit:"",credit:"",memo:""},{account_id:"",debit:"",credit:"",memo:""}]);

 const load=useCallback(async(selected?:string)=>{
  setLoading(true);setError("");setCompanyId("");setAccounts([]);setPeriods([]);setEntries([]);setLines([]);setTrialBalance([]);setTrialBalanceError("");
  try{
   const db=createClient();const {data:{user},error:userError}=await db.auth.getUser();
   if(userError||!user)throw new Error("Session expired. Sign in again.");
   setUserId(user.id);
   const {data:m,error:memberError}=await db.from("company_memberships").select("company_id,role").eq("user_id",user.id).eq("active",true);
   if(memberError)throw memberError;if(!m?.length)throw new Error("No active company membership.");
   setMemberships(m);const company=selected&&m.some(x=>x.company_id===selected)?selected:m[0].company_id;setCompanyId(company);
   const results=await Promise.all([
    db.from("chart_of_accounts").select("id,code,account_name,account_type,normal_balance,active,is_control_account,is_system_account").eq("company_id",company).order("code"),
    db.from("accounting_periods").select("id,period_name,starts_on,ends_on,status,closed_at,closed_by").eq("company_id",company).order("starts_on",{ascending:false}),
    db.from("journal_entries").select("id,entry_number,entry_date,description,source_module,source_reference,currency,status,created_by,approved_by,approved_at,posted_by,posted_at").eq("company_id",company).order("entry_date",{ascending:false}).limit(200),
   ]);
   for(const result of results)if(result.error)throw result.error;
   setAccounts(results[0].data||[]);setPeriods(results[1].data||[]);setEntries(results[2].data||[]);
   const selectedRole=m.find(x=>x.company_id===company)?.role;
   const asOf=ethiopiaToday();setTrialBalanceDate(asOf);
   if(selectedRole==="founder_a"||selectedRole==="finance"){
    const {data:tb,error:tbError}=await db.rpc("get_trial_balance",{p_company_id:company,p_as_of:asOf});
    if(tbError){setTrialBalanceError("Trial balance is unavailable until the accounting reporting migration is active: "+tbError.message);setTrialBalance([]);}
    else setTrialBalance((tb||[]) as TrialBalanceRow[]);
   }else{setTrialBalance([]);setTrialBalanceError("Trial balance is restricted to Founder A and Finance.");}

   const entryIds=(results[2].data||[]).map(x=>x.id);
   if(entryIds.length){const {data:journalLines,error:lineError}=await db.from("journal_lines").select("id,journal_entry_id,line_number,account_id,debit,credit,memo").eq("company_id",company).in("journal_entry_id",entryIds).order("line_number");if(lineError)throw lineError;setLines(journalLines||[]);}else setLines([]);
   setRefreshedAt(new Date().toLocaleTimeString());
  }catch(e){setError(e instanceof Error?e.message:"Unable to load accounting records.");}
  finally{setLoading(false);}
 },[]);
 useEffect(()=>{void load();},[load]);

 async function refreshTrialBalance(){
  if(trialBalanceLoading||!companyId)return;
  const selectedRole=memberships.find(m=>m.company_id===companyId)?.role;
  if(selectedRole!=="founder_a"&&selectedRole!=="finance"){setTrialBalanceError("Only Founder A or Finance may view the trial balance.");return;}
  if(!trialBalanceDate){setTrialBalanceError("Choose an as-of date.");return;}
  setTrialBalanceLoading(true);setTrialBalanceError("");
  try{
   const db=createClient();
   const {data,error:rpcError}=await db.rpc("get_trial_balance",{p_company_id:companyId,p_as_of:trialBalanceDate});
   if(rpcError)throw rpcError;
   setTrialBalance((data||[]) as TrialBalanceRow[]);
  }catch(e){setTrialBalanceError(e instanceof Error?e.message:"Trial balance could not be loaded.");}
  finally{setTrialBalanceLoading(false);}
 }
 async function createPeriod(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy)return;
  const form=event.currentTarget;const data=new FormData(form);
  const name=String(data.get("period_name")||"").trim();
  const start=String(data.get("starts_on")||"");
  const end=String(data.get("ends_on")||"");
  if(name.length<3||name.length>80||!start||!end||end<start){setError("Enter a period name and a valid start/end date range.");return;}
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {error:insertError}=await db.from("accounting_periods").insert({company_id:companyId,period_name:name,starts_on:start,ends_on:end,status:"open"});if(insertError)throw insertError;
   setNotice("Accounting period opened. Overlap and authority checks were enforced by PostgreSQL.");form.reset();setPeriodOpen(false);await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Accounting period could not be opened.");}
  finally{setBusy(false);}
 }
 async function closePeriod(id:string){
  if(busy)return;
  const period=periods.find(p=>p.id===id);
  if(!period||period.status!=="open"){setError("Only an open accounting period can be closed.");return;}
  if(!window.confirm("Close accounting period "+period.period_name+"? The database will block closure while any draft or approved journals remain."))return;
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("accounting_periods").update({status:"closed"}).eq("id",id).eq("company_id",companyId).eq("status","open").select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Period was not closed. Refresh and check its status and outstanding journals.");
   setNotice("Accounting period closed. Its date range is now locked.");await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Accounting period could not be closed.");}
  finally{setBusy(false);}
 }
 async function createJournal(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy)return;
  const form=event.currentTarget;const data=new FormData(form);
  const entryNumber=String(data.get("entry_number")||"").trim();
  const entryDate=String(data.get("entry_date")||"");
  const description=String(data.get("description")||"").trim();
  const sourceReference=String(data.get("source_reference")||"").trim()||null;
  const openPeriod=periods.some(p=>p.status==="open"&&entryDate>=p.starts_on&&entryDate<=p.ends_on);
  const valid=journalLinesDraft.length>=2&&journalLinesDraft.length<=200&&journalLinesDraft.every(line=>{
   const debit=line.debit.trim()===""?0:Number(line.debit);
   const credit=line.credit.trim()===""?0:Number(line.credit);
   return accounts.some(a=>a.id===line.account_id&&a.active&&!a.is_control_account)&&
    (line.debit.trim()===""||/^\d{1,14}(?:\.\d{1,2})?$/.test(line.debit))&&
    (line.credit.trim()===""||/^\d{1,14}(?:\.\d{1,2})?$/.test(line.credit))&&
    debit>=0&&credit>=0&&((debit>0&&credit===0)||(credit>0&&debit===0));
  });
  const debitTotalCents=journalLinesDraft.reduce((sum,l)=>sum+Math.round(Number(l.debit||0)*100),0);
  const creditTotalCents=journalLinesDraft.reduce((sum,l)=>sum+Math.round(Number(l.credit||0)*100),0);
  if(entryNumber.length<1||entryNumber.length>80||!entryDate||description.length<3||description.length>500||
    (sourceReference!==null&&sourceReference.length>200)||!openPeriod||!valid||debitTotalCents<=0||debitTotalCents!==creditTotalCents){
    setError("Check the journal header, open period, active non-control accounts, line amounts and exact debit/credit balance.");return;
  }
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data:entryId,error:rpcError}=await db.rpc("create_journal_draft",{
    p_company_id:companyId,p_entry_number:entryNumber,p_entry_date:entryDate,p_description:description,
    p_source_module:"manual",p_source_reference:sourceReference,
    p_lines:journalLinesDraft.map(l=>({account_id:l.account_id,debit:Number(l.debit||0),credit:Number(l.credit||0),memo:l.memo||null}))
   });if(rpcError)throw rpcError;if(!entryId)throw new Error("The database did not return a journal entry ID.");
   setNotice("Balanced manual journal saved as a draft. A different authorised user must approve it before posting.");
   setJournalOpen(false);setJournalLinesDraft([{account_id:"",debit:"",credit:"",memo:""},{account_id:"",debit:"",credit:"",memo:""}]);form.reset();await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Journal draft was not saved.");}
  finally{setBusy(false);}
 }
 async function approveJournal(id:string){
  if(busy)return;const entry=entries.find(e=>e.id===id);
  if(!entry||entry.status!=="draft"||!entry.created_by||entry.created_by===userId){setError("The journal preparer cannot approve their own entry.");return;}
  const role=memberships.find(m=>m.company_id===companyId)?.role;
  if(role!=="founder_a"&&role!=="finance"){setError("Only Founder A or Finance may approve journals.");return;}
  if(!window.confirm("Approve journal "+entry.entry_number+"? It will become immutable and await posting."))return;
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("journal_entries").update({status:"approved"}).eq("id",id).eq("company_id",companyId).eq("status","draft").select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Journal was not approved. Refresh and check the entry and period.");
   setNotice("Journal approved by an independent reviewer. Its lines are now immutable.");await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Journal approval failed.");}
  finally{setBusy(false);}
 }
 async function postJournal(id:string){
  if(busy)return;const entry=entries.find(e=>e.id===id);
  if(!entry||entry.status!=="approved"||!entry.created_by||entry.created_by===userId){setError("Only an approved journal may be posted, and its preparer cannot post it.");return;}
  const role=memberships.find(m=>m.company_id===companyId)?.role;
  if(role!=="founder_a"&&role!=="finance"){setError("Only Founder A or Finance may post journals.");return;}
  if(!window.confirm("Post journal "+entry.entry_number+" to the general ledger? Posted entries are immutable."))return;
  setBusy(true);setError("");setNotice("");
  try{const db=createClient();const {data,error:updateError}=await db.from("journal_entries").update({status:"posted"}).eq("id",id).eq("company_id",companyId).eq("status","approved").select("id").maybeSingle();
   if(updateError)throw updateError;if(!data)throw new Error("Journal was not posted. Refresh and check its approval and accounting period.");
   setNotice("Journal posted to the immutable general ledger. Corrections require a reversing journal.");await load(companyId);
  }catch(e){setError(e instanceof Error?e.message:"Journal posting failed.");}
  finally{setBusy(false);}
 }
 const accountName=(id:string)=>{const a=accounts.find(x=>x.id===id);return a?a.code+" · "+a.account_name:"Unknown account";};
 const posted=entries.filter(e=>e.status==="posted").length,drafts=entries.filter(e=>e.status==="draft").length,approved=entries.filter(e=>e.status==="approved").length;
 const role=memberships.find(m=>m.company_id===companyId)?.role;
 const canManage=role==="founder_a"||role==="finance";
 const activeManualAccounts=accounts.filter(a=>a.active&&!a.is_control_account);
 const totalDebits=(entryId:string)=>lines.filter(l=>l.journal_entry_id===entryId).reduce((s,l)=>s+Number(l.debit||0),0);
 const totalCredits=(entryId:string)=>lines.filter(l=>l.journal_entry_id===entryId).reduce((s,l)=>s+Number(l.credit||0),0);
 if(loading)return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / ACCOUNTING</p><h1>Loading company accounting records…</h1></section></main>;
 if(error&&!companyId)return <main className="module-shell"><section className="module-card"><h1>Accounting workspace unavailable</h1><p>{error}</p><a href="/login">Sign in</a></section></main>;
 return <main className="module-shell">
  <header className="module-header"><Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span> / ACCOUNTING</span></Link><div className="module-header-actions">{memberships.length>1&&<select value={companyId} onChange={e=>void load(e.target.value)}>{memberships.map(m=><option key={m.company_id} value={m.company_id}>{m.company_id.slice(0,8)} · {m.role}</option>)}</select>}<a href="/procurement">Procurement →</a><a href="/receiving">Warehouse →</a><a href="/payables">Payables →</a><button className="module-secondary" onClick={()=>void load(companyId)}>Refresh ↻</button></div></header>
  <section className="module-hero"><p className="eyebrow">GENERAL LEDGER · MAKER-CHECKER CONTROL</p><h1>Accounting control</h1><p>Manual journals are prepared as balanced drafts, approved by a different authorised user and then posted to the immutable ledger. Control accounts remain reserved for integrated subledgers.</p></section>
  {error&&<div className="module-alert" role="alert">{error}</div>}{notice&&<div className="module-notice" role="status">{notice}</div>}
  <section className="module-kpis"><div><small>Chart accounts</small><b>{accounts.length}</b></div><div><small>Accounting periods</small><b>{periods.length}</b></div><div><small>Posted journals</small><b>{posted}</b></div><div><small>Awaiting review</small><b>{drafts}</b></div><div><small>Approved / unposted</small><b>{approved}</b></div></section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 01</p><h2>Accounting periods</h2><p>Periods cannot overlap. A period cannot close while draft or approved journals remain.</p></div><button onClick={()=>setPeriodOpen(v=>!v)} disabled={!canManage}>{periodOpen?"Close":"Open period +"}</button></div>
   {periodOpen&&<form className="module-form module-form-grid" onSubmit={createPeriod}><label>Period name<input name="period_name" required minLength={3} maxLength={80} placeholder="FY2027 Q1"/></label><label>Starts on<input name="starts_on" type="date" required/></label><label>Ends on<input name="ends_on" type="date" required/></label><div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Open accounting period"}</button><button type="button" className="module-secondary" onClick={()=>setPeriodOpen(false)}>Cancel</button></div></form>}
   {periods.length?<div className="module-table-wrap"><table><thead><tr><th>Period</th><th>Start</th><th>End</th><th>Status</th><th>Closed at</th><th>Action</th></tr></thead><tbody>{periods.map(p=><tr key={p.id}><td>{p.period_name}</td><td>{p.starts_on}</td><td>{p.ends_on}</td><td><span className="module-status">{p.status}</span></td><td>{p.closed_at?new Date(p.closed_at).toLocaleString():"—"}</td><td>{p.status==="open"&&canManage?<button className="module-inline" disabled={busy} onClick={()=>void closePeriod(p.id)}>Close period</button>: "—"}</td></tr>)}</tbody></table></div>:<div className="module-empty">No accounting periods have been opened. Journal posting must remain blocked until a valid period is created and authorised.</div>}
  </section>
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 02</p><h2>Chart of accounts</h2><p>Tenant-scoped account definitions from the existing production database.</p></div></div>
   {accounts.length?<div className="module-table-wrap"><table><thead><tr><th>Code</th><th>Account</th><th>Type</th><th>Normal balance</th><th>Control</th><th>Status</th></tr></thead><tbody>{accounts.map(a=><tr key={a.id}><td>{a.code}</td><td>{a.account_name}{a.is_system_account&&<small className="module-tag">SYSTEM</small>}</td><td>{a.account_type.replaceAll("_"," ")}</td><td>{a.normal_balance}</td><td>{a.is_control_account?"Yes":"—"}</td><td><span className="module-status">{a.active?"Active":"Inactive"}</span></td></tr>)}</tbody></table></div>:<div className="module-empty">No chart-of-accounts records are available to this company.</div>}
  </section>

  {canManage&&<section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 03</p><h2>Trial balance</h2><p>All posted journal lines through the selected date. Debit and credit totals must reconcile.</p></div><div className="module-form-actions"><label>As of<input type="date" value={trialBalanceDate} onChange={e=>setTrialBalanceDate(e.target.value)}/></label><button className="module-secondary" disabled={trialBalanceLoading} onClick={()=>void refreshTrialBalance()}>{trialBalanceLoading?"Loading…":"Refresh report"}</button></div></div>
   {trialBalanceError&&<div className="module-alert" role="status">{trialBalanceError}</div>}
   {trialBalance.length?<div className="module-table-wrap"><table><thead><tr><th>Code</th><th>Account</th><th>Type</th><th>Normal balance</th><th>Debit balance</th><th>Credit balance</th></tr></thead><tbody>{trialBalance.map(row=><tr key={row.account_id}><td>{row.account_code}</td><td>{row.account_name}</td><td>{row.account_type.replaceAll("_"," ")}</td><td>{row.normal_balance}</td><td>{amount(row.debit_balance)}</td><td>{amount(row.credit_balance)}</td></tr>)}</tbody><tfoot><tr><th colSpan={4}>Total</th><th>{amount(trialBalance.reduce((sum,row)=>sum+Number(row.debit_balance||0),0))}</th><th>{amount(trialBalance.reduce((sum,row)=>sum+Number(row.credit_balance||0),0))}</th></tr></tfoot></table></div>:!trialBalanceError&&<div className="module-empty">No posted balances are available for this date.</div>}
  </section>}
  <section className="module-section"><div className="module-section-head"><div><p className="eyebrow">ACCOUNTING / 03</p><h2>Journal register</h2><p>Draft → independent approval → posting. Manual entries cannot target control accounts; those require the originating subledger.</p></div><button onClick={()=>setJournalOpen(v=>!v)} disabled={!canManage||!periods.some(p=>p.status==="open")||activeManualAccounts.length<2}>{journalOpen?"Close":"New manual journal +"}</button></div>
   {journalOpen&&<form className="module-form module-form-grid" onSubmit={createJournal}><label>Entry number<input name="entry_number" required maxLength={80}/></label><label>Entry date<input name="entry_date" type="date" required/></label><label className="module-span">Description<input name="description" required minLength={3} maxLength={500}/></label><label className="module-span">Source reference (optional)<input name="source_reference" maxLength={200}/></label>
    <div className="module-span"><div className="module-subhead"><h3>Journal lines</h3><p>Each line has either a debit or a credit. Control accounts are handled by integrated subledgers.</p></div>
     {journalLinesDraft.map((line,index)=><div className="module-form module-form-grid" key={index}>
      <label>Ledger account<select required value={line.account_id} onChange={e=>setJournalLinesDraft(rows=>rows.map((r,i)=>i===index?{...r,account_id:e.target.value}:r))}><option value="">Select account…</option>{activeManualAccounts.map(a=><option key={a.id} value={a.id}>{a.code} · {a.account_name}</option>)}</select></label>
      <label>Debit (ETB)<input inputMode="decimal" value={line.debit} onChange={e=>setJournalLinesDraft(rows=>rows.map((r,i)=>i===index?{...r,debit:e.target.value,credit:e.target.value?"0":r.credit}:r))} placeholder="0.00"/></label>
      <label>Credit (ETB)<input inputMode="decimal" value={line.credit} onChange={e=>setJournalLinesDraft(rows=>rows.map((r,i)=>i===index?{...r,credit:e.target.value,debit:e.target.value?"0":r.debit}:r))} placeholder="0.00"/></label>
      <label>Memo<input value={line.memo} onChange={e=>setJournalLinesDraft(rows=>rows.map((r,i)=>i===index?{...r,memo:e.target.value}:r))} maxLength={200}/></label>
      <div className="module-form-actions"><button type="button" className="module-secondary" disabled={journalLinesDraft.length<=2} onClick={()=>setJournalLinesDraft(rows=>rows.filter((_,i)=>i!==index))}>Remove line</button></div>
     </div>)}
     <button type="button" className="module-secondary" onClick={()=>setJournalLinesDraft(rows=>rows.length<200?[...rows,{account_id:"",debit:"",credit:"",memo:""}]:rows)} disabled={journalLinesDraft.length>=200}>Add journal line +</button>
    </div>
    <div className="module-form-actions module-span"><button disabled={busy}>{busy?"Saving…":"Save balanced draft"}</button><button type="button" className="module-secondary" onClick={()=>setJournalOpen(false)}>Cancel</button></div>
   </form>}
   {entries.length?entries.map(entry=><article className="journal-card" key={entry.id}><div className="journal-card-head"><div><b>{entry.entry_number}</b><span>{entry.entry_date} · {entry.source_module}</span></div><span className="module-status">{entry.status}</span></div><p>{entry.description}</p><div className="module-button-row">{entry.status==="draft"&&canManage&&entry.created_by!==userId&&<button className="module-inline" disabled={busy} onClick={()=>void approveJournal(entry.id)}>Approve journal</button>}{entry.status==="draft"&&entry.created_by===userId&&<span className="module-muted">Awaiting independent reviewer</span>}{entry.status==="approved"&&canManage&&entry.created_by!==userId&&<button className="module-inline" disabled={busy} onClick={()=>void postJournal(entry.id)}>Post to ledger</button>}</div><div className="module-table-wrap"><table><thead><tr><th>Line</th><th>Account</th><th>Memo</th><th>Debit</th><th>Credit</th></tr></thead><tbody>{lines.filter(l=>l.journal_entry_id===entry.id).map(l=><tr key={l.id}><td>{l.line_number}</td><td>{accountName(l.account_id)}</td><td>{l.memo||"—"}</td><td>{amount(l.debit)}</td><td>{amount(l.credit)}</td></tr>)}</tbody></table></div><div className="journal-totals"><span>Debits <b>{amount(totalDebits(entry.id))}</b></span><span>Credits <b>{amount(totalCredits(entry.id))}</b></span><span>Prepared by <b>{entry.created_by||"—"}</b></span><span>Approved by <b>{entry.approved_by||"—"}</b></span><span>Posted by <b>{entry.posted_by||"—"}</b></span></div></article>):<div className="module-empty">No journal entries exist yet. Create a balanced manual journal draft when an open period is available.</div>}
  </section>
  <div className="module-boundary"><b>Financial integrity boundary</b><p>Manual journals are restricted to active non-control accounts. The database enforces exact balance, an open accounting period, distinct preparer and approver, immutable approved lines, and immutable posted entries. AP, AR, inventory valuation, tax and cash-control journals must be generated by their originating subledger integrations; this manual screen cannot post to those control accounts.</p></div>
  <footer className="module-footer">PALMA · ACCOUNTING CONTROL · {refreshedAt?"LAST REFRESH "+refreshedAt:""}</footer>
 </main>;
}
