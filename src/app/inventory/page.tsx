"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useState } from "react";
import { createClient } from "../../lib/supabase/client";

type Membership = { company_id: string; role: string };
type Product = { id: string; sku: string; name: string; category: string | null; unit: string; reorder_level: string | number; active: boolean };
type Location = { id: string; name: string; address: string | null; active: boolean };
type Movement = { id: string; product_id: string; location_id: string; movement_type: string; quantity_delta: string | number; unit_cost: string | number | null; reference_type: string | null; reference_id: string | null; reason: string | null; created_at: string };

type Balance = { product: Product; location: Location; quantity: number; value: number };

type RangeQuery<T> = { range(from: number, to: number): PromiseLike<{ data: T[] | null; error: { message: string } | null }> };\n\nasync function readAll<T>(query: RangeQuery<T>): Promise<T[]> {
  const rows: T[] = [];
  const pageSize = 1000;
  for (let from = 0; ; from += pageSize) {
    const { data, error } = await query.range(from, from + pageSize - 1);
    if (error) throw error;
    const page = (data || []) as T[];
    rows.push(...page);
    if (page.length < pageSize) return rows;
  }
}

const number = (value: string | number | null | undefined) => Number(value || 0);
const quantity = (value: number, unit: string) =>
  new Intl.NumberFormat("en-ET", { maximumFractionDigits: 3 }).format(value) + " " + unit;
const money = (value: number) =>
  new Intl.NumberFormat("en-ET", { style: "currency", currency: "ETB", maximumFractionDigits: 2 }).format(value);

export default function InventoryPage() {
  const [memberships, setMemberships] = useState<Membership[]>([]);
  const [companyId, setCompanyId] = useState("");
  const [products, setProducts] = useState<Product[]>([]);
  const [locations, setLocations] = useState<Location[]>([]);
  const [movements, setMovements] = useState<Movement[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [refreshedAt, setRefreshedAt] = useState("");

  const load = useCallback(async (selected?: string) => {
    setLoading(true);
    setError("");
    setProducts([]);
    setLocations([]);
    setMovements([]);
    try {
      const db = createClient();
      const { data: { user }, error: userError } = await db.auth.getUser();
      if (userError || !user) throw new Error("Session expired. Sign in again.");
      const { data: memberRows, error: memberError } = await db
        .from("company_memberships").select("company_id,role")
        .eq("user_id", user.id).eq("active", true);
      if (memberError) throw memberError;
      if (!memberRows?.length) throw new Error("No active company membership.");
      const activeMemberships = memberRows as Membership[];
      setMemberships(activeMemberships);
      const company = selected && activeMemberships.some(m => m.company_id === selected)
        ? selected : activeMemberships[0].company_id;
      setCompanyId(company);

      const [productRows, locationRows, movementRows] = await Promise.all([
        readAll<Product>(db.from("products").select("id,sku,name,category,unit,reorder_level,active")
          .eq("company_id", company).order("name")),
        readAll<Location>(db.from("locations").select("id,name,address,active")
          .eq("company_id", company).order("name")),
        readAll<Movement>(db.from("inventory_movements")
          .select("id,product_id,location_id,movement_type,quantity_delta,unit_cost,reference_type,reference_id,reason,created_at")
          .eq("company_id", company).order("created_at", { ascending: true })),
      ]);
      setProducts(productRows);
      setLocations(locationRows);
      setMovements(movementRows);
      setRefreshedAt(new Date().toLocaleTimeString());
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to load inventory records.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { void load(); }, [load]);

  const balances = useMemo(() => {
    const productById = new Map(products.map(p => [p.id, p]));
    const locationById = new Map(locations.map(l => [l.id, l]));
    const totals = new Map<string, { quantity: number; value: number }>();
    for (const movement of movements) {
      const key = movement.product_id + ":" + movement.location_id;
      const current = totals.get(key) || { quantity: 0, value: 0 };
      const delta = number(movement.quantity_delta);
      const cost = number(movement.unit_cost);
      current.quantity += delta;
      current.value += delta * cost;
      totals.set(key, current);
    }
    return [...totals.entries()].map(([key, total]) => {
      const [productId, locationId] = key.split(":");
      const product = productById.get(productId);
      const location = locationById.get(locationId);
      return product && location ? { product, location, ...total } : null;
    }).filter((row): row is Balance => row !== null)
      .sort((a, b) => a.product.name.localeCompare(b.product.name) || a.location.name.localeCompare(b.location.name));
  }, [products, locations, movements]);

  const activeProducts = products.filter(p => p.active).length;
  const activeLocations = locations.filter(l => l.active).length;
  const lowStock = balances.filter(b => b.product.active && b.quantity <= number(b.product.reorder_level));
  const totalUnits = balances.reduce((sum, b) => sum + b.quantity, 0);
  const inventoryValue = balances.reduce((sum, b) => sum + b.value, 0);

  if (loading) return <main className="module-shell"><section className="module-card"><p className="eyebrow">PALMA / INVENTORY</p><h1>Loading stock ledger…</h1></section></main>;
  if (error && !companyId) return <main className="module-shell"><section className="module-card"><h1>Inventory workspace unavailable</h1><p>{error}</p><a href="/login">Sign in</a></section></main>;

  return <main className="module-shell">
    <header className="module-header">
      <Link className="module-brand" href="/"><img src="/brand/palma-wordmark.svg" alt="Palma" /><span> / INVENTORY</span></Link>
      <div className="module-header-actions">
        {memberships.length > 1 && <select value={companyId} onChange={e => void load(e.target.value)}>
          {memberships.map(m => <option key={m.company_id} value={m.company_id}>{m.company_id.slice(0, 8)} · {m.role}</option>)}
        </select>}
        <Link href="/procurement">Procurement →</Link>
        <Link href="/accounting">Accounting</Link>
        <button className="module-secondary" onClick={() => void load(companyId)}>Refresh ↻</button>
      </div>
    </header>
    <section className="module-hero">
      <p className="eyebrow">AUTHENTICATED · COMPANY-SCOPED STOCK LEDGER</p>
      <h1>Inventory control</h1>
      <p>On-hand quantities are calculated from recorded inventory movements. This release is read-only: it does not receive goods, transfer stock or adjust balances.</p>
    </section>
    {error && <div className="module-alert" role="alert">{error}</div>}
    <section className="module-kpis">
      <div><small>Active SKUs</small><b>{activeProducts}</b></div>
      <div><small>Active locations</small><b>{activeLocations}</b></div>
      <div><small>Low / reorder-level balances</small><b>{lowStock.length}</b></div>
      <div><small>Recorded movements</small><b>{movements.length}</b></div>
    </section>
    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">INVENTORY / 01</p><h2>Stock position</h2><p>Balances are the sum of movement quantities by product and location.</p></div></div>
      {balances.length ? <div className="module-table-wrap"><table><thead><tr><th>SKU / Product</th><th>Location</th><th>On hand</th><th>Reorder level</th><th>Indicative value</th><th>Control</th></tr></thead><tbody>
        {balances.map(b => <tr key={b.product.id + b.location.id}>
          <td><b>{b.product.sku}</b><br />{b.product.name}</td><td>{b.location.name}</td>
          <td>{quantity(b.quantity, b.product.unit)}</td><td>{quantity(number(b.product.reorder_level), b.product.unit)}</td>
          <td>{money(b.value)}</td><td><span className="module-status">{b.quantity <= number(b.product.reorder_level) ? "reorder review" : "recorded balance"}</span></td>
        </tr>)}
      </tbody></table></div> : <div className="module-empty">No stock movements have been recorded for this company. A product catalogue or purchase order does not count as stock on hand.</div>}
    </section>
    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">INVENTORY / 02</p><h2>Movement ledger</h2><p>Every row is a source movement. No synthetic opening balance or stock quantity is assumed.</p></div></div>
      {movements.length ? <div className="module-table-wrap"><table><thead><tr><th>Recorded</th><th>Product</th><th>Location</th><th>Movement</th><th>Quantity delta</th><th>Reference / reason</th></tr></thead><tbody>
        {[...movements].reverse().slice(0, 250).map(m => {
          const product = products.find(p => p.id === m.product_id);
          const location = locations.find(l => l.id === m.location_id);
          return <tr key={m.id}><td>{new Date(m.created_at).toLocaleString()}</td><td>{product?.name || "Unknown product"}</td><td>{location?.name || "Unknown location"}</td><td>{m.movement_type.replaceAll("_", " ")}</td><td>{number(m.quantity_delta) > 0 ? "+" : ""}{quantity(number(m.quantity_delta), product?.unit || "units")}</td><td>{[m.reference_type, m.reference_id, m.reason].filter(Boolean).join(" · ") || "—"}</td></tr>;
        })}
      </tbody></table></div> : <div className="module-empty">The movement ledger is empty. Goods receiving and stock adjustments are not enabled in this release.</div>}
      <p className="module-muted">Showing the latest 250 movements. Refreshed {refreshedAt || "—"}.</p>
    </section>
    <section className="module-empty"><b>Accounting boundary</b><p>Inventory valuation is indicative only, based on movement quantity × recorded unit cost. It is not a posted general-ledger balance. Goods receipt, costing method, write-offs and automatic journal generation remain future controlled workflows.</p></section>
  </main>;
}
