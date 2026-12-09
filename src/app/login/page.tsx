"use client";

import { useState, type FormEvent } from "react";
import { createClient } from "../../lib/supabase/client";

export default function LoginPage() {
  const [email, setEmail] = useState("");
  const [token, setToken] = useState("");
  const [step, setStep] = useState<"email" | "code">("email");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);

  async function requestCode(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setMessage("");
    try {
      const supabase = createClient();
      const { error } = await supabase.auth.signInWithOtp({
        email: email.trim(),
        options: { shouldCreateUser: false },
      });
      if (error) {
        setMessage(error.message);
      } else {
        setStep("code");
        setMessage("A sign-in code has been sent. Enter the code from the latest Palma email.");
      }
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to send a sign-in code.");
    } finally {
      setBusy(false);
    }
  }

  async function verifyCode(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setMessage("");
    try {
      const supabase = createClient();
      const { error } = await supabase.auth.verifyOtp({
        email: email.trim(),
        token: token.trim(),
        type: "email",
      });
      if (error) {
        setMessage(error.message);
      } else {
        window.location.assign("/");
      }
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to verify the sign-in code.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="auth-shell">
      <section className="auth-card">
        <div className="logo-sheen"><img className="auth-brand" src="/brand/palma-wordmark.svg" alt="Palma" /></div>
        <p className="eyebrow">PALMA TRADE OS</p>
        <h1>{step === "email" ? "Sign in to your workspace" : "Enter your sign-in code"}</h1>
        <p className="auth-copy">
          Use your authorised company email. Palma verifies your account and company membership before showing operational data.
        </p>
        {step === "email" ? (
          <form onSubmit={requestCode}>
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
              {busy ? "Sending code…" : "Email me a sign-in code"}
            </button>
          </form>
        ) : (
          <form onSubmit={verifyCode}>
            <label htmlFor="email">Work email</label>
            <input id="email" type="email" value={email} readOnly />
            <label htmlFor="token">Email verification code</label>
            <input
              id="token"
              type="text"
              inputMode="numeric"
              autoComplete="one-time-code"
              pattern="[0-9]{6,8}"
              maxLength={8}
              required
              value={token}
              onChange={(event) => setToken(event.target.value.replace(/\D/g, "").slice(0, 8))}
              placeholder="Enter code from email"
            />
            <button type="submit" disabled={busy || token.length < 6 || token.length > 8}>
              {busy ? "Verifying…" : "Verify and sign in"}
            </button>
            <button
              type="button"
              className="quiet-button"
              disabled={busy}
              onClick={() => {
                setStep("email");
                setToken("");
                setMessage("");
              }}
            >
              Use a different email
            </button>
          </form>
        )}
        {message && <p className="auth-message" role="status">{message}</p>}
        <p className="auth-foot">Access is enforced by company membership and PostgreSQL row-level security.</p>
      </section>
    </main>
  );
}
