import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

export default async function FinancePage(){
 const {supabase,company}=await getWorkspace();
 const [accountsResult,periodsResult,journalsResult]=await Promise.all([
  supabase.from("chart_of_accounts").select("id,code,account_name,account_type,normal_balance,active").eq("company_id",company.id).order("code"),
  supabase.from("accounting_periods").select("id,period_name,starts_on,ends_on,status").eq("company_id",company.id).order("starts_on",{ascending:false}),
  supabase.from("journal_entries").select("id,entry_number,entry_date,description,status,posted_at").eq("company_id",company.id).order("entry_date",{ascending:false}).limit(100)
 ]);
 if(accountsResult.error||periodsResult.error||journalsResult.error)throw new Error("Could not load finance records.");
 const accounts=accountsResult.data??[],periods=periodsResult.data??[],journals=journalsResult.data??[];
 return (
  <>
   <div className="page-header"><div><div className="eyebrow">FINANCE / DOUBLE-ENTRY CONTROL</div><h1>Finance ledger.</h1><p>ETB-only starter ledger. No opening balances, tax rates, capital receipts or trading transactions have been assumed.</p></div><div className="header-meta">24 STARTER ACCOUNTS</div></div>
   <div className="stats-grid">
    <div className="stat-card"><div className="stat-label">Chart accounts</div><div className="stat-value">{accounts.length}</div><div className="stat-note">Starter chart, configurable</div></div>
    <div className="stat-card"><div className="stat-label">Open periods</div><div className="stat-value">{periods.filter(x=>x.status==="open").length}</div><div className="stat-note">No period pre-created</div></div>
    <div className="stat-card"><div className="stat-label">Journal entries</div><div className="stat-value">{journals.length}</div><div className="stat-note">Draft and posted entries</div></div>
    <div className="stat-card"><div className="stat-label">Currency</div><div className="stat-value">ETB</div><div className="stat-note">Foreign currency workflow not enabled</div></div>
   </div>
   <section className="panel"><div className="panel-heading"><h2>Chart of accounts</h2><span>{accounts.length} ACCOUNTS</span></div><div className="data-table-wrap"><table className="data-table"><thead><tr><th>Code</th><th>Account</th><th>Type</th><th>Normal balance</th></tr></thead><tbody>{accounts.map(x=><tr key={x.id}><td className="mono">{x.code}</td><td>{x.account_name}</td><td>{x.account_type}</td><td>{x.normal_balance}</td></tr>)}</tbody></table></div></section>
   <section className="panel"><div className="panel-heading"><h2>Accounting periods</h2><span>{periods.length} PERIODS</span></div>{periods.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Period</th><th>Start</th><th>End</th><th>Status</th></tr></thead><tbody>{periods.map(x=><tr key={x.id}><td>{x.period_name}</td><td>{x.starts_on}</td><td>{x.ends_on}</td><td>{x.status}</td></tr>)}</tbody></table></div>:<div className="empty-state"><strong>No accounting period opened.</strong>Fiscal-year and first reporting-period dates must be confirmed before posting. Do not assume a calendar-year tax period.</div>}</section>
   <section className="panel"><div className="panel-heading"><h2>Journal register</h2><span>{journals.length} ENTRIES</span></div>{journals.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Entry</th><th>Date</th><th>Description</th><th>Status</th></tr></thead><tbody>{journals.map(x=><tr key={x.id}><td className="mono">{x.entry_number}</td><td>{x.entry_date}</td><td>{x.description}</td><td>{x.status}</td></tr>)}</tbody></table></div>:<div className="empty-state">No journals. The database requires a balanced entry and an open accounting period before posting. Posted journals are immutable.</div>}</section>
  </>
 );
}
