import { getWorkspace } from "@/lib/workspace";
import { createRetailerInterview } from "@/app/dashboard/actions";

export const dynamic = "force-dynamic";

export default async function RetailersPage({ searchParams }) {
  const params = await searchParams;
  const { supabase, company } = await getWorkspace();
  const { data: interviews, error } = await supabase.from("retailer_interviews")
    .select("id, retailer_id, interview_date, buying_frequency, willingness_to_trial, evidence_grade, document_seen, follow_up_permission, evidence_notes")
    .eq("company_id", company.id).order("interview_date", { ascending: false }).limit(100);
  if (error) throw error;
  const ids = [...new Set((interviews ?? []).map((row) => row.retailer_id))];
  const { data: retailers } = ids.length
    ? await supabase.from("counterparties").select("id, legal_name, status").in("id", ids)
    : { data: [] };
  const retailerMap = new Map((retailers ?? []).map((row) => [row.id, row]));
  return (
    <>
      <div className="page-header"><div><div className="eyebrow">COMMERCIAL / DEMAND VALIDATION</div><h1>Retailer research.</h1><p>Record actual buying behaviour, not hypothetical enthusiasm. Use anonymous IDs and separate personal contact details from the operating register.</p></div><div className="header-meta">TARGET · 20 INTERVIEWS</div></div>
      {params?.saved ? <p className="notice success">Retailer interview recorded.</p> : null}
      <section className="panel">
        <div className="panel-heading"><h2>Record an interview</h2><span>FIELD EVIDENCE</span></div>
        <form action={createRetailerInterview} className="form-grid">
          <div className="form-field"><label>Anonymous retailer code</label><input name="retailer_code" placeholder="RET-001" pattern="RET-[0-9]{3,6}" required /></div>
          <div className="form-field"><label>Interview date</label><input type="date" name="interview_date" required /></div>
          <div className="form-field"><label>Product bought</label><input name="product_name" placeholder="Exact product / brand" required /></div>
          <div className="form-field"><label>Specification / grade / pack</label><input name="specification" placeholder="Exact grade, size and pack" required /></div>
          <div className="form-field"><label>Unit</label><input name="unit" placeholder="carton, kg, piece…" required /></div>
          <div className="form-field"><label>Buying frequency</label><input name="buying_frequency" placeholder="e.g. weekly / every 10 days" /></div>
          <div className="form-field"><label>Last 3 replenishment cycles</label><input name="cycle_1" placeholder="Cycle 1: date/period + quantity" /></div>
          <div className="form-field"><label>Cycle 2</label><input name="cycle_2" placeholder="Date/period + quantity" /></div>
          <div className="form-field"><label>Cycle 3</label><input name="cycle_3" placeholder="Date/period + quantity" /></div>
          <div className="form-field"><label>Last price (ETB / stated unit)</label><input type="number" min="0" step="0.01" name="last_price" /></div>
          <div className="form-field"><label>Delivery cost (ETB)</label><input type="number" min="0" step="0.01" name="delivery_cost" /></div>
          <div className="form-field"><label>Tax basis</label><select name="tax_basis"><option value="unknown">Unknown / not verified</option><option value="included">Included</option><option value="excluded">Excluded</option></select></div>
          <div className="form-field"><label>Current supplier (business name only)</label><input name="current_supplier" placeholder="Optional" /></div>
          <div className="form-field"><label>Evidence grade</label><select name="evidence_grade" required defaultValue="C"><option value="C">C — general interest only</option><option value="B">B — specific verbal evidence</option><option value="A">A — document verified (document required)</option></select></div>
          <div className="form-field"><label>Redacted source record reviewed?</label><select name="document_seen"><option value="no">No</option><option value="yes">Yes, with permission</option></select></div>
          <div className="form-field"><label>Permission to follow up?</label><select name="follow_up_permission"><option value="no">No / not stated</option><option value="yes">Yes</option></select></div>
          <div className="form-field"><label>Willingness to trial</label><select name="willingness_to_trial"><option value="no">No / not stated</option><option value="yes">Yes</option></select></div>
          <div className="form-field full"><label>Stockouts, quality, payment terms and pain points</label><textarea name="pain_points" placeholder="Record specific, recent examples. Avoid personal information." /></div>
          <div className="form-field full"><label>Evidence notes / unresolved questions</label><textarea name="evidence_notes" placeholder="Source, recency, reliability and gaps." /></div>
          <div className="form-actions"><button className="primary-button">Save interview</button></div>
        </form>
      </section>
      <section className="panel">
        <div className="panel-heading"><h2>Interview register</h2><span>{interviews?.length ?? 0} RECORDED</span></div>
        {interviews?.length ? <div className="data-table-wrap"><table className="data-table"><thead><tr><th>Retailer ID</th><th>Date</th><th>Frequency</th><th>Trial interest</th><th>Evidence</th><th>Document</th><th>Follow-up</th></tr></thead><tbody>{interviews.map((row)=><tr key={row.id}><td className="mono">{retailerMap.get(row.retailer_id)?.legal_name ?? "Unresolved"}</td><td>{row.interview_date}</td><td>{row.buying_frequency || "—"}</td><td>{row.willingness_to_trial ? "Yes" : "No / not stated"}</td><td><span className={row.evidence_grade==="A"?"badge":row.evidence_grade==="B"?"badge amber":"badge"}>{row.evidence_grade}</span></td><td>{row.document_seen?"Reviewed":"No"}</td><td>{row.follow_up_permission?"Yes":"No"}</td></tr>)}</tbody></table></div> : <div className="empty-state"><strong>No interviews recorded.</strong>The 20-interview target is not evidence of completed fieldwork. Start with retailers who actually replenish the product category.</div>}
      </section>
    </>
  );
}
