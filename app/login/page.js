"use client";

import { useState } from "react";
import { createClient } from "@/lib/supabase/client";

export default function LoginPage() {
  const [email, setEmail] = useState("");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  async function submit(event) {
    event.preventDefault();
    setError("");
    setMessage("");
    setLoading(true);
    try {
      const supabase = createClient();
      const { error: authError } = await supabase.auth.signInWithOtp({
        email: email.trim(),
        options: { emailRedirectTo: `${window.location.origin}/auth/callback`, shouldCreateUser: false },
      });
      if (authError) throw authError;
      setMessage("A secure sign-in link has been sent if this address is permitted by the authentication settings.");
    } catch (err) {
      setError(err.message || "Could not send the sign-in link.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <main className="login-screen">
      <section className="login-panel">
        <div className="brand-mark">P</div>
        <p className="eyebrow">PALMA · BUSINESS OPERATING SYSTEM</p>
        <h1>Control the business.<br /><span>See the numbers.</span></h1>
        <p className="muted">Secure workspace for commercial operations, procurement, inventory and finance.</p>
        <form onSubmit={submit} className="stack-form">
          <label htmlFor="email">Work email</label>
          <input id="email" type="email" autoComplete="email" required value={email}
            onChange={(event) => setEmail(event.target.value)} placeholder="you@company.com" />
          <button className="primary-button" disabled={loading || !email.trim()}>
            {loading ? "Sending link…" : "Send secure sign-in link"}
          </button>
        </form>
        {message ? <p className="notice success">{message}</p> : null}
        {error ? <p className="notice danger">{error}</p> : null}
        <p className="fine-print">Access is restricted by company membership and database permissions. Registration does not grant business access.</p>
      </section>
      <aside className="login-aside">
        <div className="aside-grid" />
        <div className="aside-copy">
          <p className="eyebrow">EVIDENCE FIRST</p>
          <h2>Capital follows proof.</h2>
          <p>Retailer demand, supplier economics and cash exposure are measured before inventory is committed.</p>
        </div>
      </aside>
    </main>
  );
}
