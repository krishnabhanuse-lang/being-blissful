"use client";
import { useCallback, useEffect, useState, type ReactNode } from "react";
import { errorMessage, supabase } from "@/lib/supabase";
import { toIndianE164 } from "@/lib/phone";

type State = "loading" | "signedOut" | "notAdmin" | "ready";

/** Signs the admin in with +91 OTP and only renders children for admin_users. */
export default function AdminGate({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>("loading");
  const [name, setName] = useState("");

  const check = useCallback(async () => {
    const { data } = await supabase().auth.getSession();
    if (!data.session) return setState("signedOut");
    const { data: rows, error } = await supabase().rpc("get_my_profile");
    if (error || !rows?.length) return setState("notAdmin");
    setName(rows[0].full_name || "Admin");
    setState(rows[0].is_admin ? "ready" : "notAdmin");
  }, []);

  useEffect(() => {
    // Fires INITIAL_SESSION immediately, then on every sign-in / sign-out.
    const { data } = supabase().auth.onAuthStateChange(() => {
      setTimeout(() => void check(), 0); // avoid calling Supabase inside the auth callback
    });
    return () => data.subscription.unsubscribe();
  }, [check]);

  const signOut = () => supabase().auth.signOut();

  if (state === "loading") return <main className="center muted">Loading…</main>;
  if (state === "signedOut") return <Login />;
  if (state === "notAdmin")
    return (
      <main className="center">
        <div className="card narrow">
          <h2>No admin access</h2>
          <p className="muted">This account is not an administrator.</p>
          <button className="btn ghost" onClick={signOut}>Log out</button>
        </div>
      </main>
    );
  return (
    <>
      <header className="topbar">
        <span className="brand">BEING BLISSFUL™ Admin</span>
        <nav>
          <a href="/purchases">Payments</a>
        </nav>
        <span className="muted">{name}</span>
        <button className="btn ghost small" onClick={signOut}>Log out</button>
      </header>
      <main className="page">{children}</main>
    </>
  );
}

function Login() {
  const [phone, setPhone] = useState("");
  const [sentTo, setSentTo] = useState<string | null>(null);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function send(e: React.FormEvent) {
    e.preventDefault();
    const e164 = toIndianE164(phone);
    if (!e164) return setError("Enter a valid 10-digit Indian mobile number");
    setBusy(true);
    setError(null);
    const { error } = await supabase().auth.signInWithOtp({ phone: e164, options: { shouldCreateUser: false } });
    setBusy(false);
    if (error) return setError(errorMessage(error));
    setSentTo(e164);
  }

  async function verify(e: React.FormEvent) {
    e.preventDefault();
    if (!/^\d{6}$/.test(code)) return setError("Enter the 6-digit code");
    setBusy(true);
    setError(null);
    const { error } = await supabase().auth.verifyOtp({ phone: sentTo!, token: code, type: "sms" });
    setBusy(false);
    if (error) setError(errorMessage(error));
  }

  return (
    <main className="center">
      <div className="card narrow">
        <div className="logo">BB</div>
        <h2>Admin sign in</h2>
        {!sentTo ? (
          <form onSubmit={send}>
            <label>Mobile number</label>
            <div className="phone">
              <span>+91</span>
              <input value={phone} onChange={(e) => setPhone(e.target.value)} inputMode="numeric" maxLength={14} autoFocus />
            </div>
            <button className="btn" disabled={busy}>{busy ? "Sending…" : "Request OTP"}</button>
          </form>
        ) : (
          <form onSubmit={verify}>
            <label>Code sent to {sentTo}</label>
            <input value={code} onChange={(e) => setCode(e.target.value)} inputMode="numeric" maxLength={6} autoFocus />
            <button className="btn" disabled={busy}>{busy ? "Verifying…" : "Verify"}</button>
            <button type="button" className="btn ghost" onClick={() => setSentTo(null)}>Change number</button>
          </form>
        )}
        {error && <p className="error">{error}</p>}
      </div>
    </main>
  );
}
