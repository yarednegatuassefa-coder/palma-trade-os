"use client";

import Link from "next/link";
import { useActionState } from "react";
import { createCrmAccount, createCrmContact, type CrmActionState } from "./actions";

const initial: CrmActionState = { ok: false, message: "" };

function Feedback({ state }: { state: CrmActionState }) {
  if (!state.message) return null;
  return <p className={state.ok ? "crm-feedback crm-success" : "crm-feedback crm-error"} role="status">{state.message}</p>;
}

export function CrmWorkspace({
  companyId,
  accounts,
  contacts,
  schemaReady,
}: {
  companyId: string;
  accounts: Array<{ id: string; display_name: string; account_type: string; lifecycle_status: string; created_at: string }>;
  contacts: Array<{ id: string; full_name: string; email: string | null; phone: string | null; job_title: string | null }>;
  schemaReady: boolean;
}) {
  const accountAction = createCrmAccount.bind(null, companyId);
  const contactAction = createCrmContact.bind(null, companyId);
  const [accountState, accountFormAction, accountPending] = useActionState(accountAction, initial);
  const [contactState, contactFormAction, contactPending] = useActionState(contactAction, initial);

  return <main className="crm-shell">
    <header className="crm-header">
      <Link href="/" className="crm-brand">PALMA <span>/ CRM</span></Link>
      <nav><Link href="/os">PALMA OS</Link><Link href="/accounting">Finance</Link><Link href="/">ERP</Link></nav>
    </header>
    <section className="crm-hero">
      <p className="crm-eyebrow">CUSTOMER RELATIONSHIP MANAGEMENT · COMPANY SCOPED</p>
      <h1>Relationships,<br /><em>under control.</em></h1>
      <p>One governed customer record across accounts, contacts and relationship history. Quotations, orders and accounting remain authoritative in their own domains.</p>
      <div className="crm-hero-meta"><span>CRM FOUNDATION</span><span>COMPANY {companyId.slice(0, 8).toUpperCase()}</span></div>
    </section>
    {!schemaReady && <section className="crm-boundary" role="status">
      <b>Database release gate not yet cleared</b>
      <p>The customer 360 schema is currently a reviewed proposal, not a production migration. The workspace and authenticated commands are implemented, but data entry remains unavailable until the schema is replay-tested, approved and deliberately released.</p>
    </section>}
    <section className="crm-metrics">
      <article><small>Customer accounts</small><b>{accounts.length}</b><span>CRM-owned relationship records</span></article>
      <article><small>Contacts</small><b>{contacts.length}</b><span>People linked to customer organisations</span></article>
      <article><small>Leads & opportunities</small><b>—</b><span>Next delivery phase</span></article>
      <article><small>Service cases</small><b>—</b><span>Next delivery phase</span></article>
    </section>
    <div className="crm-grid">
      <section className="crm-panel">
        <div className="crm-section-head"><div><p className="crm-eyebrow">CUSTOMER 360 / 01</p><h2>Customer accounts</h2></div><span>{accounts.length} records</span></div>
        <form action={accountFormAction} className="crm-form">
          <label>Account type<select name="account_type" defaultValue="organization"><option value="organization">Organisation</option><option value="individual">Individual</option></select></label>
          <label>Display name<input name="display_name" minLength={2} maxLength={240} required placeholder="Customer or organisation name" /></label>
          <label>Legal name<input name="legal_name" maxLength={240} placeholder="Registered legal name" /></label>
          <button disabled={accountPending || !schemaReady}>{accountPending ? "Saving…" : "Create customer account"}</button>
          <Feedback state={accountState} />
        </form>
        <div className="crm-record-list">
          {accounts.length ? accounts.map(account => <article key={account.id}><div><b>{account.display_name}</b><small>{account.account_type} · {account.lifecycle_status}</small></div><time>{new Date(account.created_at).toLocaleDateString()}</time></article>) : <p className="crm-empty">No customer accounts are available in this company scope.</p>}
        </div>
      </section>
      <section className="crm-panel">
        <div className="crm-section-head"><div><p className="crm-eyebrow">CUSTOMER 360 / 02</p><h2>Contacts</h2></div><span>{contacts.length} records</span></div>
        <form action={contactFormAction} className="crm-form">
          <label>Full name<input name="full_name" minLength={2} maxLength={240} required placeholder="Contact's full name" /></label>
          <label>Job title<input name="job_title" maxLength={160} placeholder="Role or position" /></label>
          <div className="crm-form-row"><label>Email<input name="email" type="email" maxLength={320} placeholder="name@example.com" /></label><label>Phone<input name="phone" maxLength={80} placeholder="+..." /></label></div>
          <label>Preferred channel<select name="preferred_channel" defaultValue=""><option value="">Not specified</option><option value="email">Email</option><option value="phone">Phone</option><option value="sms">SMS</option><option value="whatsapp">WhatsApp</option><option value="none">Do not contact</option></select></label>
          <button disabled={contactPending || !schemaReady}>{contactPending ? "Saving…" : "Create contact"}</button>
          <Feedback state={contactState} />
        </form>
        <div className="crm-record-list">
          {contacts.length ? contacts.map(contact => <article key={contact.id}><div><b>{contact.full_name}</b><small>{contact.job_title || "Contact"} · {contact.email || contact.phone || "No channel recorded"}</small></div></article>) : <p className="crm-empty">No contacts are available in this company scope.</p>}
        </div>
      </section>
    </div>
    <section className="crm-roadmap">
      <p className="crm-eyebrow">BOUNDED CONTEXTS</p><h2>CRM is not the transaction ledger.</h2>
      <div><article><b>CRM</b><span>Accounts, contacts, leads, opportunities, activities, consent and service history.</span></article><article><b>Commerce</b><span>Priced quotations, revisions, accepted orders, fulfilment and returns.</span></article><article><b>Finance</b><span>Invoices, receivables, credit, receipts and accounting entries.</span></article></div>
    </section>
    <footer className="crm-footer">PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. · CRM DOMAIN FOUNDATION</footer>
  </main>;
}
