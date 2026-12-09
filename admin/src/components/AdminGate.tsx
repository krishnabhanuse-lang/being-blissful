"use client";
import { useCallback, useEffect, useState, type ReactNode } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { errorMessage, supabase } from "@/lib/supabase";
import { toIndianE164 } from "@/lib/phone";

type State = "loading" | "signedOut" | "notAdmin" | "ready";

const NAV: { group: string; items: [string, string][] }[] = [
  { group: "Overview", items: [["/", "Dashboard"], ["/activity/", "Student activity"]] },
  { group: "People", items: [["/students/", "Students"], ["/students/import/", "CSV import"], ["/enrollments/", "Enrollments"]] },
  { group: "Learning", items: [["/courses/", "Courses & lessons"], ["/progress/", "Progress reports"]] },
  { group: "Payments", items: [["/orders/", "Online orders (Razorpay)"], ["/purchases/", "Bank transfers"]] },
  { group: "Engagement", items: [["/community/", "Community"], ["/messages/", "Messages"], ["/reports/", "Reports"],
                                 ["/workshops/", "Workshops"], ["/announcements/", "Announcements"], ["/notifications/", "Push notifications"]] },
];

/** Signs the admin in with +91 OTP and only renders children for admin_users. */
export default function AdminGate({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>("loading");
  const [name, setName] = useState("");
  const [why, setWhy] = useState("");
  const [menuOpen, setMenuOpen] = useState(false);
  const path = usePathname();

  const check = useCallback(async () => {
    const { data } = await supabase().auth.getSession();
    if (!data.session) return setState("signedOut");
    const u = data.session.user;
    const who = `Signed in as ${u.email || u.phone || "unknown"} (user id ${u.id})`;
    const { data: rows, error } = await supabase().rpc("get_my_profile");
    if (error) {
      setWhy(`${who}. The database said: ${errorMessage(error)}. If it says the function does not exist, run ALL_IN_ONE_SETUP.sql in Supabase.`);
      return setState("notAdmin");
    }
    if (!rows?.length) {
      setWhy(`${who}. No profile row exists for this account. Run the admin SQL from ADMIN-DEPLOY.md (it creates the profile too).`);
      return setState("notAdmin");
    }
    setWhy(`${who}. This account is not in admin_users yet.`);
    setName(rows[0].full_name || rows[0].phone || "Admin");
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
          <p className="muted">You are signed in, but this account is not an administrator yet. The owner can add it in Supabase → SQL Editor (see ADMIN-DEPLOY.md), then reload this page.</p>
          {why && <p className="warn" style={{ wordBreak: "break-word" }}>{why}</p>}
          <button className="btn" onClick={() => location.reload()}>Reload</button>
          <button className="btn ghost" onClick={signOut}>Log out</button>
        </div>
      </main>
    );
  const norm = (p: string) => (p.endsWith("/") ? p : p + "/");
  return (
    <div className="shell">
      <aside className={`sidebar ${menuOpen ? "open" : ""}`}>
        <div className="brand">
          <span className="logo sm">BB</span>
          <div>
            <strong>BEING BLISSFUL™</strong>
            <small>Admin</small>
          </div>
        </div>
        <nav onClick={() => setMenuOpen(false)}>
          {NAV.map((g) => (
            <div key={g.group}>
              <p className="nav-group">{g.group}</p>
              {g.items.map(([href, label]) => (
                <Link key={href} href={href} className={norm(path) === href ? "active" : ""}>{label}</Link>
              ))}
            </div>
          ))}
        </nav>
        <div className="me">
          <span className="muted">{name}</span>
          <button className="btn ghost small" onClick={signOut}>Log out</button>
        </div>
      </aside>
      <div className="content">
        <button className="menu-btn" onClick={() => setMenuOpen((o) => !o)} aria-label="Menu">☰</button>
        <main className="page">{children}</main>
      </div>
    </div>
  );
}

function Login() {
  const [phone, setPhone] = useState("");
  const [sentTo, setSentTo] = useState<string | null>(null);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [mode, setMode] = useState<"email" | "phone">("email");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");

  async function emailLogin(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const { error } = await supabase().auth.signInWithPassword({ email: email.trim(), password });
    setBusy(false);
    if (error) setError(errorMessage(error));
  }

  async function send(e: React.FormEvent) {
    e.preventDefault();
    const e164 = toIndianE164(phone);
    if (!e164) return setError("Enter a valid 10-digit Indian mobile number");
    setBusy(true);
    setError(null);
    const { error } = await supabase().auth.signInWithOtp({ phone: e164, options: { shouldCreateUser: true } });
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
        <div className="tabs">
          <button type="button" className={`tab ${mode === "email" ? "active" : ""}`} onClick={() => { setMode("email"); setError(null); }}>Email</button>
          <button type="button" className={`tab ${mode === "phone" ? "active" : ""}`} onClick={() => { setMode("phone"); setError(null); }}>Mobile OTP</button>
        </div>
        {mode === "email" ? (
          <form onSubmit={emailLogin}>
            <label>Email</label>
            <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="username" required autoFocus />
            <label>Password</label>
            <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" required />
            <button className="btn" disabled={busy}>{busy ? "Signing in…" : "Sign in"}</button>
          </form>
        ) : !sentTo ? (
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
