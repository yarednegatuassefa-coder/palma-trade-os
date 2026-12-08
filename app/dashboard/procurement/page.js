import { getWorkspace } from "@/lib/workspace";
import { createPurchaseRequest } from "@/app/dashboard/actions";

export const dynamic = "force-dynamic";

export default async function ProcurementPage({ searchParams }) {
  const params=await searchParams;
  const {supabase,company}=await getWorkspace();
  const [requestsResult,ordersResult]=await Promise.all([
    supabase.from("purchase_requests").select("id,purpose,estimated_total,currency,status,created_at,approved_at").eq("company_id",company.id).order("created_at",{ascending:false}),
    supabase.from("purchase_orders").select("id,order_number,order_date,expected_date,total,currency,status,approved_at").eq("company_id",company.id).order("order_date",{ascending:false})
  ]);
  if(requestsResult.error||ordersResult.error)throw new Error("Could not load procurement records.");
  const requests=requestsResult.data??[],orders=ordersResult.data??[];
  return (
    <>
      <div className="page-header"><div><div className="eyebrow">SUPPLY CHAIN / PROCUREMENT</div><h1>Procurement control.</h1><p>Requests are budget proposals. They are not purchase orders, supplier commitments or payment authorisations.</p></div><div className="header-meta">FOUNDER APPROVAL REQUIRED</div></div>
      {params?.request_saved?<p className="notice success">Purchase request submitted for Founder A review.</p>:null}
      <section className="panel">
        <div className="panel-heading"><h2>Submit purchase request</h2><span>NO ORDER CREATED</span></div>
        <form action={createPurchaseRequest} className="form-grid">
          <div className="form-field full"><label>Purpose / product category / commercial rationale</label><textarea name="purpose" minLength="8" required placeholder="State product specification, demand evidence reference, supplier options and intended use." /></div>
          <div className="form-field"><label>Estimated total (ETB)</label><input type="number" min="0.01" step="0.01" name="estimated_total" required /></div>
          <div className="form-field"><label>Workflow</label><input value="Submitted to Founder A" readOnly /></div>
          <div className="form-actions"><button className="primary-button">Submit for approval</button></div>
        </form>
      </section>
      <section className="panel"><div className="panel-heading"><h2>Purchase requests</h2><span>{requests.length} RECORDS</span></div>{requests.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Created</th><th>Purpose</th><th>Estimate</th><th>Status</th></tr></thead><tbody>{requests.map(x=><tr key={x.id}><td>{new Date(x.created_at).toLocaleDateString("en-GB")}</td><td>{x.purpose}</td><td className="mono">{Number(x.estimated_total).toLocaleString()} ETB</td><td><span className={x.status==="approved"?"badge":"badge amber"}>{x.status}</span></td></tr>)}</tbody></table></div>:<div className="empty-state"><strong>No purchase requests.</strong>Submit a documented request only after demand and supplier evidence are attached.</div>}</section>
      <section className="panel"><div className="panel-heading"><h2>Purchase orders</h2><span>{orders.length} COMMITMENTS</span></div>{orders.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Order</th><th>Date</th><th>Expected</th><th>Total</th><th>Status</th></tr></thead><tbody>{orders.map(x=><tr key={x.id}><td className="mono">{x.order_number}</td><td>{x.order_date}</td><td>{x.expected_date??"—"}</td><td className="mono">{Number(x.total).toLocaleString()} ETB</td><td>{x.status}</td></tr>)}</tbody></table></div>:<div className="empty-state"><strong>No purchase orders.</strong>PO creation remains gated until itemised purchase-order lines and goods-receipt controls are complete.</div>}</section>
    </>
  );
}
