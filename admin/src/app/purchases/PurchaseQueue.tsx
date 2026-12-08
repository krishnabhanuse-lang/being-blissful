"use client";
import { useEffect, useState } from "react";
import { errorMessage, supabase } from "@/lib/supabase";
import { formatInr } from "@/lib/phone";

type Status = "pending" | "approved" | "rejected" | "cancelled";

type Row = {
  id: string;
  created_at: string;
  status: Status;
  amount_inr: number;
  provider: string;
  provider_ref: string | null;
  proof_path: string | null;
  student_note: string | null;
  admin_note: string | null;
  reviewed_at: string | null;
  student_name: string;
  student_phone: string | null;
  student_email: string | null;
  course_title: string;
  course_price: number;
};

const TABS: Status[] = ["pending", "approved", "rejected", "cancelled"];
const when = (s: string) =>
  new Date(s).toLocaleString("en-IN", { dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Kolkata" });

export default function PurchaseQueue() {
  const [tab, setTab] = useState<Status>("pending");
  const [rows, setRows] = useState<Row[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [proofUrl, setProofUrl] = useState<string | null>(null);

  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    let active = true;
    supabase()
      .rpc("admin_purchase_requests", { p_status: tab })
      .then(({ data, error }) => {
        if (!active) return;
        if (error) return setError(errorMessage(error));
        setError(null);
        setRows(data as Row[]);
      });
    return () => {
      active = false;
    };
  }, [tab, reloadKey]);

  const load = () => setReloadKey((k) => k + 1);

  function switchTab(t: Status) {
    setRows(null);
    setTab(t);
  }

  async function viewProof(path: string) {
    const { data, error } = await supabase().storage.from("payment-proofs").createSignedUrl(path, 300);
    if (error) return setError(errorMessage(error));
    setProofUrl(data.signedUrl);
  }

  async function approve(r: Row) {
    if (!confirm(`Approve ${formatInr(r.amount_inr)} from ${r.student_name} for "${r.course_title}"?`)) return;
    setBusyId(r.id);
    const { error } = await supabase().rpc("approve_purchase_request", {
      p_request_id: r.id,
      p_note: `Verified ${r.provider_ref ?? ""}`.trim(),
    });
    setBusyId(null);
    if (error) return setError(errorMessage(error));
    load();
  }

  async function reject(r: Row) {
    const note = prompt("Reason shown to the student (e.g. UTR not found in bank statement):");
    if (!note?.trim()) return;
    setBusyId(r.id);
    const { error } = await supabase().rpc("reject_purchase_request", { p_request_id: r.id, p_note: note.trim() });
    setBusyId(null);
    if (error) return setError(errorMessage(error));
    load();
  }

  return (
    <section>
      <h1>Payment verification</h1>
      <div className="tabs">
        {TABS.map((t) => (
          <button key={t} className={t === tab ? "tab active" : "tab"} onClick={() => switchTab(t)}>
            {t[0].toUpperCase() + t.slice(1)}
          </button>
        ))}
        <button className="btn ghost small" onClick={load}>Refresh</button>
      </div>
      {error && <p className="error">{error}</p>}
      {!rows ? (
        <p className="muted">Loading…</p>
      ) : rows.length === 0 ? (
        <p className="muted">No {tab} requests.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>Submitted</th>
              <th>Student</th>
              <th>Course</th>
              <th>Amount</th>
              <th>Reference</th>
              <th>Proof</th>
              <th>{tab === "pending" ? "Action" : "Note"}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id}>
                <td>{when(r.created_at)}</td>
                <td>
                  <strong>{r.student_name || "—"}</strong>
                  <div className="muted">{r.student_phone}</div>
                  {r.student_email && <div className="muted">{r.student_email}</div>}
                </td>
                <td>{r.course_title}</td>
                <td>
                  {formatInr(r.amount_inr)}
                  {r.amount_inr !== r.course_price && <div className="warn">Price now {formatInr(r.course_price)}</div>}
                </td>
                <td>
                  <code>{r.provider_ref ?? "—"}</code>
                  {r.student_note && <div className="muted">“{r.student_note}”</div>}
                </td>
                <td>{r.proof_path ? <button className="link" onClick={() => void viewProof(r.proof_path!)}>View</button> : "—"}</td>
                <td>
                  {tab === "pending" ? (
                    <div className="actions">
                      <button className="btn small" disabled={busyId === r.id} onClick={() => void approve(r)}>Approve</button>
                      <button className="btn danger small" disabled={busyId === r.id} onClick={() => void reject(r)}>Reject</button>
                    </div>
                  ) : (
                    <span className="muted">{r.admin_note ?? ""}{r.reviewed_at ? ` · ${when(r.reviewed_at)}` : ""}</span>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {proofUrl && (
        <div className="modal" onClick={() => setProofUrl(null)}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={proofUrl} alt="Payment proof" />
          <p className="muted">Click anywhere to close · link expires in 5 minutes</p>
        </div>
      )}
    </section>
  );
}
