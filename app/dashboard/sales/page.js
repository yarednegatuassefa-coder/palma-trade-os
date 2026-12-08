import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

export default async function SalesPage(){
 const {supabase,company}=await getWorkspace();
 const [ordersResult,invoicesResult,cashResult]=await Promise.all([
  supabase.from("sales_orders").select("id,order_number,order_date,total,status").eq("company_id",company.id).order("order_date",{ascending:false}),
  supabase.from("invoices").select("id,invoice_number,invoice_date,total,status,due_date").eq("company_id",company.id).order("invoice_date",{ascending:false}),
  supabase.from("cash_transactions").select("id,transaction_date,direction,category,amount,currency,payment_method,reconciled").eq("company_id",company.id).order("transaction_date",{ascending:false})
 ]);
 if(ordersResult.error||invoicesResult.error||cashResult.error)throw new Error("Could not load sales and cash records.");
 const orders=ordersResult.data??[],invoices=invoicesResult.data??[],cash=cashResult.data??[];
 const inflows=cash.filter(x=>x.direction==="inflow").reduce((s,x)=>s+Number(x.amount),0);
 const outflows=cash.filter(x=>x.direction==="outflow").reduce((s,x)=>s+Number(x.amount),0);
 return (
  <>
   <div className="page-header"><div><div className="eyebrow">COMMERCIAL / SALES & COLLECTIONS</div><h1>Sales and cash.</h1><p>Sales orders, issued invoices and recorded cash are separate events. Recorded payments are not independently reconciled bank or mobile-money settlements.</p></div><div className="header-meta">BASE CURRENCY · ETB</div></div>
   <div className="stats-grid">
    <div className="stat-card"><div className="stat-label">Sales orders</div><div className="stat-value">{orders.length}</div><div className="stat-note">Order headers recorded</div></div>
    <div className="stat-card"><div className="stat-label">Invoices</div><div className="stat-value">{invoices.length}</div><div className="stat-note">Invoice headers recorded</div></div>
    <div className="stat-card"><div className="stat-label">Cash inflows</div><div className="stat-value">{inflows.toLocaleString()}</div><div className="stat-note">Recorded, not bank-verified · ETB</div></div>
    <div className="stat-card"><div className="stat-label">Cash outflows</div><div className="stat-value">{outflows.toLocaleString()}</div><div className="stat-note">Recorded, not bank-verified · ETB</div></div>
   </div>
   <section className="panel"><div className="panel-heading"><h2>Sales orders</h2><span>{orders.length} RECORDS</span></div>{orders.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Order</th><th>Date</th><th>Total</th><th>Status</th></tr></thead><tbody>{orders.map(x=><tr key={x.id}><td className="mono">{x.order_number}</td><td>{x.order_date}</td><td className="mono">{Number(x.total).toLocaleString()} ETB</td><td>{x.status}</td></tr>)}</tbody></table></div>:<div className="empty-state"><strong>No sales orders.</strong>Order-line and fulfilment controls are being built before this module accepts live sales.</div>}</section>
   <section className="panel"><div className="panel-heading"><h2>Invoices</h2><span>{invoices.length} RECORDS</span></div>{invoices.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Invoice</th><th>Date</th><th>Due</th><th>Total</th><th>Status</th></tr></thead><tbody>{invoices.map(x=><tr key={x.id}><td className="mono">{x.invoice_number}</td><td>{x.invoice_date}</td><td>{x.due_date??"—"}</td><td className="mono">{Number(x.total).toLocaleString()} ETB</td><td>{x.status}</td></tr>)}</tbody></table></div>:<div className="empty-state">No invoices recorded.</div>}</section>
   <section className="panel"><div className="panel-heading"><h2>Cash transactions</h2><span>{cash.length} RECORDS</span></div>{cash.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Date</th><th>Direction</th><th>Category</th><th>Amount</th><th>Method</th><th>Reconciled</th></tr></thead><tbody>{cash.map(x=><tr key={x.id}><td>{x.transaction_date}</td><td>{x.direction}</td><td>{x.category}</td><td className="mono">{Number(x.amount).toLocaleString()} {x.currency}</td><td>{x.payment_method}</td><td>{x.reconciled?"Yes":"No"}</td></tr>)}</tbody></table></div>:<div className="empty-state">No cash transactions recorded. Do not enter expected receipts as collected cash.</div>}</section>
  </>
 );
}
