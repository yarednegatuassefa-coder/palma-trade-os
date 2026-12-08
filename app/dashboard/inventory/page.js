import { getWorkspace } from "@/lib/workspace";

export const dynamic = "force-dynamic";

export default async function InventoryPage(){
 const {supabase,company}=await getWorkspace();
 const [productsResult,movementsResult]=await Promise.all([
  supabase.from("products").select("id,sku,name,unit,reorder_level,active").eq("company_id",company.id).order("name"),
  supabase.from("inventory_movements").select("product_id,quantity_delta,movement_type,created_at").eq("company_id",company.id).order("created_at",{ascending:false}).limit(1000)
 ]);
 if(productsResult.error||movementsResult.error)throw new Error("Could not load inventory records.");
 const movements=movementsResult.data??[];
 const balances=new Map();
 for(const row of movements)balances.set(row.product_id,(balances.get(row.product_id)??0)+Number(row.quantity_delta));
 return (
  <>
   <div className="page-header"><div><div className="eyebrow">OPERATIONS / STOCK CONTROL</div><h1>Inventory ledger.</h1><p>Stock balances are derived from recorded movements. No opening stock is assumed and no stock adjustment is authorised by this screen.</p></div><div className="header-meta">VALUATION · NOT YET AUTOMATED</div></div>
   <section className="panel"><div className="panel-heading"><h2>SKU stock position</h2><span>{productsResult.data?.length??0} SKUS</span></div>
    {productsResult.data?.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>SKU</th><th>Product</th><th>Unit</th><th>Recorded quantity</th><th>Reorder level</th><th>Signal</th></tr></thead><tbody>{productsResult.data.map(p=>{const qty=balances.get(p.id)??0;return <tr key={p.id}><td className="mono">{p.sku}</td><td>{p.name}</td><td>{p.unit}</td><td className="mono">{qty.toLocaleString()}</td><td>{Number(p.reorder_level).toLocaleString()}</td><td>{qty<=Number(p.reorder_level)?<span className="badge amber">At / below level</span>:<span className="badge">Above level</span>}</td></tr>})}</tbody></table></div>:<div className="empty-state"><strong>No SKUs or stock movements.</strong>Do not create opening stock without physical count and source evidence.</div>}
   </section>
   <section className="panel"><div className="panel-heading"><h2>Recent stock movements</h2><span>{movements.length} MOVEMENTS</span></div>{movements.length?<div className="data-table-wrap"><table className="data-table"><thead><tr><th>Timestamp</th><th>SKU</th><th>Movement</th><th>Quantity change</th></tr></thead><tbody>{movements.slice(0,100).map((m,i)=>{const p=productsResult.data?.find(x=>x.id===m.product_id);return <tr key={i}><td>{new Date(m.created_at).toLocaleString("en-GB")}</td><td className="mono">{p?.sku??"Unknown"}</td><td>{m.movement_type}</td><td className="mono">{Number(m.quantity_delta)>0?"+":""}{m.quantity_delta}</td></tr>})}</tbody></table></div>:<div className="empty-state">No stock movements recorded. Goods receipt, returns and adjustments will be added after line-level inventory controls are implemented.</div>}</section>
  </>
 );
}
