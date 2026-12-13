"use client";

import Link from "next/link";
import { useActionState } from "react";
import { createCrmAccount, createCrmContact, createCrmLead, qualifyCrmLead, createCrmCase, resolveCrmCase, linkCrmContact, type CrmActionState } from "./actions";

const initial: CrmActionState = { ok: false, message: "" };

function Feedback({ state }: { state: CrmActionState }) {
  if (!state.message) return null;
  return <p className={state.ok ? "crm-feedback crm-success" : "crm-feedback crm-error"} role="status">{state.message}</p>;
}

function LeadQualification({
  companyId, leadId, version,
}: { companyId: string; leadId: string; version: number }) {
  const action = qualifyCrmLead.bind(null, companyId);
  const [state, formAction, pending] = useActionState(action, initial);
  return <form action={formAction} className="crm-qualify-form">
    <input type="hidden" name="lead_id" value={leadId} />
    <input type="hidden" name="version" value={version} />
    <input name="qualification_notes" maxLength={2000} placeholder="Qualification evidence (optional)" aria-label="Qualification evidence" />
    <button disabled={pending}>{pending ? "…" : "Qualify"}</button>
    <Feedback state={state} />
  </form>;
}

function CaseResolutionForm({
  companyId, caseId, version,
}: { companyId: string; caseId: string; version: number }) {
  const action = resolveCrmCase.bind(null, companyId);
  const [state, formAction, pending] = useActionState(action, initial);
  return <form action={formAction} className="crm-qualify-form">
    <input type="hidden" name="case_id" value={caseId} />
    <input type="hidden" name="version" value={version} />
    <input name="resolution_code" required maxLength={120} placeholder="Resolution code" aria-label="Resolution code" />
    <button disabled={pending}>{pending ? "…" : "Resolve"}</button>
    <Feedback state={state} />
  </form>;
}

export function CrmWorkspace({
  companyId,
  accounts,
  contacts,
  leads,
  cases,
  relationships,
  schemaReady,
  pipelineReady,
  serviceReady,
}: {
  companyId: string;
  accounts: Array<{ id: string; display_name: string; account_type: string; lifecycle_status: string; created_at: string }>;
  contacts: Array<{ id: string; full_name: string; email: string | null; phone: string | null; job_title: string | null }>;
  leads: Array<{ id: string; full_name: string; organisation_name: string | null; email: string | null; phone: string | null; source: string; status: string; version: number }>;
  cases: Array<{ id: string; case_number: string; subject: string; priority: string; status: string; version: number; created_at: string }>;
  relationships: Array<{ id: string; account_id: string; contact_id: string; relationship_role: string | null; is_primary: boolean }>;
  schemaReady: boolean;
  pipelineReady: boolean;
  serviceReady: boolean;
}) {
  const accountAction = createCrmAccount.bind(null, companyId);
  const contactAction = createCrmContact.bind(null, companyId);
  const leadAction = createCrmLead.bind(null, companyId);
  const caseAction = createCrmCase.bind(null, companyId);
  const relationshipAction = linkCrmContact.bind(null, companyId);
  const [accountState, accountFormAction, accountPending] = useActionState(accountAction, initial);
  const [contactState, contactFormAction, contactPending] = useActionState(contactAction, initial);
  const [leadState, leadFormAction, leadPending] = useActionState(leadAction, initial);
  const [caseState, caseFormAction, casePending] = useActionState(caseAction, initial);
  const [relationshipState, relationshipFormAction, relationshipPending] = useActionState(relationshipAction, initial);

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
      <article><small>Leads</small><b>{leads.length}</b><span>Captured prospects</span></article>
      <article><small>Service cases</small><b>{cases.length}</b><span>Customer support records</span></article>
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
    <section className="crm-panel crm-lead-panel">
      <div className="crm-section-head"><div><p className="crm-eyebrow">CUSTOMER 360 / 03</p><h2>Account relationships</h2></div><span>{relationships.length} links</span></div>
      <form action={relationshipFormAction} className="crm-form crm-form-row">
        <label>Customer account<select name="account_id" required defaultValue=""><option value="">Choose account…</option>{accounts.map(account => <option key={account.id} value={account.id}>{account.display_name}</option>)}</select></label>
        <label>Contact<select name="contact_id" required defaultValue=""><option value="">Choose contact…</option>{contacts.map(contact => <option key={contact.id} value={contact.id}>{contact.full_name}</option>)}</select></label>
        <label>Relationship role<input name="relationship_role" maxLength={120} placeholder="Decision-maker, billing, etc." /></label>
        <label className="crm-primary-check"><span>Primary contact</span><input name="is_primary" type="checkbox" /></label>
        <button disabled={relationshipPending || !schemaReady || !accounts.length || !contacts.length}>{relationshipPending ? "Linking…" : "Link contact to account"}</button>
        <Feedback state={relationshipState} />
      </form>
      <div className="crm-record-list">
        {relationships.length ? relationships.map(link => <article key={link.id}><div><b>{accounts.find(account => account.id === link.account_id)?.display_name || "Customer account"}</b><small>{contacts.find(contact => contact.id === link.contact_id)?.full_name || "Contact"} · {link.relationship_role || "Relationship"}{link.is_primary ? " · Primary" : ""}</small></div></article>) : <p className="crm-empty">No account-contact relationships are visible in this company scope.</p>}
      </div>
    </section>
    <section className="crm-panel crm-lead-panel">
      <div className="crm-section-head"><div><p className="crm-eyebrow">SALES / 01</p><h2>Lead capture & qualification</h2></div><span>{leads.length} leads</span></div>
      {!pipelineReady && <p className="crm-empty">Lead and pipeline database proposal is not yet released.</p>}
      <form action={leadFormAction} className="crm-form crm-lead-form">
        <label>Lead / contact name<input name="full_name" minLength={2} maxLength={240} required placeholder="Prospect's name" /></label>
        <label>Organisation<input name="organisation_name" maxLength={240} placeholder="Organisation" /></label>
        <div className="crm-form-row"><label>Email<input name="email" type="email" maxLength={320} placeholder="name@example.com" /></label><label>Phone<input name="phone" maxLength={80} placeholder="+..." /></label></div>
        <label>Source<select name="source" defaultValue="manual"><option value="manual">Manual</option><option value="referral">Referral</option><option value="event">Event</option><option value="web_form">Web form</option><option value="import">Import</option><option value="integration">Integration</option></select></label>
        <button disabled={leadPending || !pipelineReady}>{leadPending ? "Capturing…" : "Capture lead"}</button>
        <Feedback state={leadState} />
      </form>
      <div className="crm-record-list">
        {leads.length ? leads.map(lead => <article key={lead.id}><div><b>{lead.full_name}</b><small>{lead.organisation_name || "Individual prospect"} · {lead.status} · {lead.source}</small></div><div className="crm-lead-actions"><time>v{lead.version}</time>{["new", "working"].includes(lead.status) && <LeadQualification companyId={companyId} leadId={lead.id} version={lead.version} />}</div></article>) : <p className="crm-empty">No leads available in this company scope.</p>}
      </div>
      <p className="crm-lead-note">Qualification is a separately permissioned command. A qualified lead does not automatically create an opportunity, quotation or order.</p>
    </section>
    <section className="crm-panel crm-lead-panel">
      <div className="crm-section-head"><div><p className="crm-eyebrow">SERVICE / 01</p><h2>Customer service cases</h2></div><span>{cases.length} cases</span></div>
      {!serviceReady && <p className="crm-empty">Service-case database proposal is not yet released.</p>}
      <form action={caseFormAction} className="crm-form crm-lead-form">
        <label>Case subject<input name="subject" minLength={2} maxLength={240} required placeholder="Customer issue or request" /></label>
        <div className="crm-form-row"><label>Related account<select name="account_id" defaultValue=""><option value="">No account selected</option>{accounts.map(account => <option key={account.id} value={account.id}>{account.display_name}</option>)}</select></label><label>Related contact<select name="contact_id" defaultValue=""><option value="">No contact selected</option>{contacts.map(contact => <option key={contact.id} value={contact.id}>{contact.full_name}</option>)}</select></label></div>
        <div className="crm-form-row"><label>Priority<select name="priority" defaultValue="normal"><option value="low">Low</option><option value="normal">Normal</option><option value="high">High</option><option value="urgent">Urgent</option></select></label><label>Category<input name="category" maxLength={80} defaultValue="general" /></label></div>
        <label>Description<input name="description" maxLength={5000} placeholder="Issue details and customer expectation" /></label>
        <button disabled={casePending || !serviceReady}>{casePending ? "Opening…" : "Open service case"}</button>
        <Feedback state={caseState} />
      </form>
      <div className="crm-record-list">
        {cases.length ? cases.map(item => <article key={item.id}><div><b>{item.case_number} · {item.subject}</b><small>{item.priority} · {item.status}</small></div><div className="crm-lead-actions"><time>v{item.version}</time>{!["resolved","closed"].includes(item.status) && <CaseResolutionForm companyId={companyId} caseId={item.id} version={item.version} />}</div></article>) : <p className="crm-empty">No service cases available in this company scope.</p>}
      </div>
    </section>
    <section className="crm-roadmap">
      <p className="crm-eyebrow">BOUNDED CONTEXTS</p><h2>CRM is not the transaction ledger.</h2>
      <div><article><b>CRM</b><span>Accounts, contacts, leads, opportunities, activities, consent and service history.</span></article><article><b>Commerce</b><span>Priced quotations, revisions, accepted orders, fulfilment and returns.</span></article><article><b>Finance</b><span>Invoices, receivables, credit, receipts and accounting entries.</span></article></div>
    </section>
    <footer className="crm-footer">PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. · CRM DOMAIN FOUNDATION</footer>
  </main>;
}
