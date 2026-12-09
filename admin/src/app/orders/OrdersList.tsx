"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { downloadCsv, when } from "@/lib/format";
import { formatInr } from "@/lib/phone";
import { Empty, Loading, PageHeader, Pill } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Order = { id: string; created_at: string; paid_at: string | null; status: "created" | "paid" | "failed"; amount_inr: number;
  provider_order_id: string | null; provider_payment_id: string | null; failure_reason: string | null; user_id: string;
  student_name: string | null; student_email: string | null; student_phone: string | null; course_titles: string[] | null };
const TABS = [["paid", "Paid"], ["created", "Not completed"], ["failed", "Failed"], ["", "All"]] as const;

export default function OrdersList() {
  const [tab, setTab] = useState<string>("paid");
  const [student, setStudent] = useState<string | null>(null);
  const { data, error, loading, reload } = useLoad(() => must<Order[]>(supabase().rpc("admin_list_orders", { p_status: tab || null, p_limit: 500 })), [tab]);
  const total = (data ?? []).filter((o) => o.status === "paid").reduce((s, o) => s + Number(o.amount_inr), 0);

  const exportCsv = () => downloadCsv(`razorpay-orders-${tab || "all"}.csv`, [
    ["Created (IST)", "Paid (IST)", "Status", "Amount (INR)", "Student", "Email", "Mobile", "Courses", "Razorpay order", "Razorpay payment", "Failure"],
    ...(data ?? []).map((o) => [when(o.created_at), o.paid_at ? when(o.paid_at) : "", o.status, o.amount_inr, o.student_name, o.student_email,
      o.student_phone, (o.course_titles ?? []).join("; "), o.provider_order_id, o.provider_payment_id, o.failure_reason]),
  ]);

  return (
    <>
      <PageHeader title="Online orders" sub="Razorpay payments. Paid orders enroll the student automatically." />
      <div className="tabs">{TABS.map(([k, label]) => <button key={k} className={`tab ${tab === k ? "active" : ""}`} onClick={() => setTab(k)}>{label}</button>)}</div>
      <div className="toolbar">
        <button className="btn ghost small" onClick={reload}>Refresh</button>
        {data && data.length > 0 && <button className="btn ghost small" onClick={exportCsv}>Export CSV</button>}
        {data && total > 0 && <span className="muted">Paid total in this list: <strong>{formatInr(total)}</strong></span>}
      </div>
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <Empty>No orders here yet.</Empty>}
      {data && data.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>Date</th><th>Student</th><th>Courses</th><th>Amount</th><th>Status</th><th>Razorpay</th></tr></thead>
          <tbody>{data.map((o) => (
            <tr key={o.id}>
              <td style={{ whiteSpace: "nowrap" }}>{when(o.paid_at ?? o.created_at)}</td>
              <td><button className="link" onClick={() => setStudent(o.user_id)}>{o.student_name || "(no name)"}</button><br />
                <span className="muted">{o.student_email ?? o.student_phone}</span></td>
              <td>{(o.course_titles ?? []).join(", ")}</td>
              <td>{formatInr(Number(o.amount_inr))}</td>
              <td><Pill tone={o.status === "paid" ? "green" : o.status === "failed" ? "red" : "gold"}>{o.status === "created" ? "not completed" : o.status}</Pill>
                {o.failure_reason && <><br /><span className="muted">{o.failure_reason}</span></>}</td>
              <td><code>{o.provider_payment_id ?? o.provider_order_id ?? "—"}</code></td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {student && <StudentDetail userId={student} onClose={() => setStudent(null)} />}
    </>
  );
}
