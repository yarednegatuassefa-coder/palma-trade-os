import { getWorkspace } from "@/lib/workspace";
import { createProduct, createSupplier, createSupplierQuote } from "@/app/dashboard/actions";

export const dynamic = "force-dynamic";

export default async function SourcingPage({ searchParams }) {
  const params = await searchParams;
  const { supabase, company } = await getWorkspace();
  const [supplierResult, productResult, quoteResult] = await Promise.all([
    supabase.from("counterparties").select("id,legal_name,trading_name,status").eq("company_id",company.id).eq("kind","supplier").order("created_at",{ascending:false}),
    supabase.from("products").select("id,sku,name,category,unit,active").eq("company_id",company.id).order("name"),
    supabase.from("supplier_quotes").select("id,supplier_id,product_id,quoted_unit_cost,currency,minimum_order_qty,lead_time_days,quote_valid_until,delivery_cost,payment_terms,verified").eq("company_id",company.id).order("created_at",{ascending:false}).limit(100)
  ]);
  if (supplierResult.error || productResult.error || quoteResult.error) throw new Error("Could not load sourcing records.");
  const suppliers=supplierResult.data??[], products=productResult.data??[], quotes=quoteResult.data??[];
  const supplierMap=new Map(suppliers.map(x=>[x.id,x.legal_name]));
  const productMap=new Map(products.map(x=>[x.id,`${x.sku} · ${x.name}`]));
  return (
    <>
      <div className="page-header"><div><div className="eyebrow">PROCUREMENT / MARKET INTELLIGENCE</div><h1>Suppliers & products.</h1><p>Build comparable sourcing evidence. A verbal price is a lead, not a verified quotation. Keep licences and sensitive supplier documents in a restricted workspace.</p></div><div className="header-meta">CURRENCY · ETB</div></div>
      {(params?.supplier_saved||params?.product_saved||params?.quote_saved)?<p className="notice success">Sourcing record saved. Verification remains separate.</p>:null}
      <div className="two-column">
        <section className="panel">
          <div className="panel-heading"><h2>Add supplier prospect</h2><span>MASTER DATA</span></div>
          <form action={createSupplier} className="form-grid">
            <div className="form-field full"><label>Legal / trading name</label><input name="legal_name" required /></div>
            <div className="form-field full"><label>Trading name (optional)</label><input name="trading_name" /></div>
            <div className="form-actions"><button className="primary-button">Add supplier</button></div>
          </form>
        </section>
        <section className="panel">
          <div className="panel-heading"><h2>Add product / SKU</h2><span>PRODUCT MASTER</span></div>
          <form action={createProduct} className="form-grid">
            <div className="form-field"><label>SKU</label><input name="sku" placeholder="PAL-001" required /></div>
            <div className="form-field"><label>Product name</label><input name="name" required /></div>
            <div className="form-field"><label>Category</label><input name="category" /></div>
            <div className="form-field"><label>Base unit</label><input name="unit" placeholder="carton, kg, piece" required /></div>
            <div className="form-field full"><label>Reorder level (quantity)</label><input type="number" min="0" step="0.01" name="reorder_level" defaultValue="0" /></div>
            <div className="form-actions"><button className="primary-button">Add product</button></div>
          </form>
        </section>
      </div>
      <section className="panel">
        <div className="panel-heading"><h2>Record supplier quotation</h2><span>COMPARABLE QUOTE</span></div>
        {suppliers.length && products.length ? <form action={createSupplierQuote} className="form-grid">
          <div className="form-field"><label>Supplier</label><select name="supplier_id" required defaultValue=""><option value="" disabled>Select supplier</option>{suppliers.map(x=><option key={x.id} value={x.id}>{x.legal_name}</option>)}</select></div>
          <div className="form-field"><label>Product</label><select name="product_id" required defaultValue=""><option value="" disabled>Select product</option>{products.map(x=><option key={x.id} value={x.id}>{x.sku} · {x.name}</option>)}</select></div>
          <div className="form-field"><label>Unit price (ETB)</label><input type="number" min="0.01" step="0.01" name="quoted_unit_cost" required /></div>
          <div className="form-field"><label>Minimum order quantity</label><input type="number" min="0" step="0.01" name="minimum_order_qty" /></div>
          <div className="form-field"><label>Delivery cost (ETB)</label><input type="number" min="0" step="0.01" name="delivery_cost" defaultValue="0" /></div>
          <div className="form-field"><label>Lead time (days)</label><input type="number" min="0" name="lead_time_days" /></div>
          <div className="form-field"><label>Quote valid until</label><input type="date" name="quote_valid_until" /></div>
          <div className="form-field"><label>Payment terms</label><input name="payment_terms" placeholder="Advance / on delivery / credit…" /></div>
          <div className="form-field full"><label>Quote reference (no sensitive documents)</label><input name="quote_reference" placeholder="Internal reference or restricted-file ID" /></div>
          <div className="form-actions"><button className="primary-button">Save quotation</button></div>
        </form> : <div className="empty-state"><strong>Create a supplier and product first.</strong>Quotes must refer to a specific supplier and exact product specification. A saved quote is not automatically verified.</div>}
      </section>
      <div className="two-column">
        <section className="panel"><div className="panel-heading"><h2>Supplier register</h2><span>{suppliers.length} RECORDS</span></div>{suppliers.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Supplier</th><th>Status</th></tr></thead><tbody>{suppliers.map(x=><tr key={x.id}><td>{x.legal_name}</td><td><span className="badge amber">{x.status}</span></td></tr>)}</tbody></table></div>:<div className="empty-state">No suppliers added.</div>}</section>
        <section className="panel"><div className="panel-heading"><h2>Product register</h2><span>{products.length} RECORDS</span></div>{products.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>SKU</th><th>Product</th><th>Unit</th></tr></thead><tbody>{products.map(x=><tr key={x.id}><td className="mono">{x.sku}</td><td>{x.name}</td><td>{x.unit}</td></tr>)}</tbody></table></div>:<div className="empty-state">No product SKUs added.</div>}</section>
      </div>
      <section className="panel"><div className="panel-heading"><h2>Quotation register</h2><span>{quotes.length} QUOTES</span></div>{quotes.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Supplier</th><th>Product</th><th>Unit price</th><th>MOQ</th><th>Lead days</th><th>Verification</th></tr></thead><tbody>{quotes.map(x=><tr key={x.id}><td>{supplierMap.get(x.supplier_id)??"Unknown"}</td><td>{productMap.get(x.product_id)??"Unknown"}</td><td className="mono">{Number(x.quoted_unit_cost).toLocaleString()} ETB</td><td>{x.minimum_order_qty??"—"}</td><td>{x.lead_time_days??"—"}</td><td><span className={x.verified?"badge":"badge amber"}>{x.verified?"Verified":"Unverified"}</span></td></tr>)}</tbody></table></div>:<div className="empty-state"><strong>No supplier quotations recorded.</strong>Request the same specification, quantity and delivery basis from each supplier.</div>}</section>
    </>
  );
}
