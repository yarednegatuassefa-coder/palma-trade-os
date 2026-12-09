"use client";

import { useEffect, useState, type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

export default function LoginPage() {
  const [email, setEmail] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    if (params.get("error") === "link") {
      setMessage("This sign-in link is invalid, expired, or already used. Request a fresh link and open it only once.");
    }
  }, []);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setMessage("");
    try {
      const supabase = createClient();
      const configuredSiteUrl = process.env.NEXT_PUBLIC_SITE_URL?.trim().replace(/\\/+$/, "");
      const redirectBase = configuredSiteUrl || window.location.origin;
      const { error } = await supabase.auth.signInWithOtp({
        email: email.trim(),
        options: {
          emailRedirectTo: `${redirectBase}/auth/callback?next=/`,
          shouldCreateUser: false,
        },
      });
      setMessage(error ? error.message : "Check your email for a secure sign-in link.");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to start sign-in.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="auth-shell">
      <section className="auth-card">
        <div className="auth-mark">P.</div>
        <p className="eyebrow">PALMA TRADE OS</p>
        <h1>Sign in to your workspace</h1>
        <p className="auth-copy">
          Use your authorised company email. Palma verifies your account and company membership before showing operational data.
        </p>
        <form onSubmit={submit}>
          <label htmlFor="email">Work email</label>
          <input
            id="email"
            type="email"
            autoComplete="email"
            required
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            placeholder="you@company.com"
          />
          <button type="submit" disabled={busy}>
            {busy ? "Sending secure link…" : "Email me a sign-in link"}
          </button>
        </form>
        {message && <p className="auth-message" role="status">{message}</p>}
        <p className="auth-foot">
          Access is enforced by company membership and PostgreSQL row-level security.
        </p>
      </section>
    </main>
  );
}
