"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses } from "@/lib/courses";
import { day, fromLocalInput } from "@/lib/format";
import { toIndianE164 } from "@/lib/phone";
import { Empty, Field, Loading, PageHeader, Pill, useAction } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Row = { id: string; user_id: string; status: string; source: string; starts_at: string; expires_at: string | null;
  profiles: { full_name: string } | null };

export default function EnrollmentsPage() {
  const courses = useLoad(listCourses, []);
  const [courseId, setCourseId] = useState("");
  const [status, setStatus] = useState("active");
  const [open, setOpen] = useState<string | null>(null);
  const [phone, setPhone] = useState("");
  const [expires, setExpires] = useState("");
  const act = useAction();
  const selected = courseId || courses.data?.[0]?.id || "";

  const list = useLoad(async () => {
    if (!selected) return [];
    return must<Row[]>(supabase().from("enrollments").select("id,user_id,status,source,starts_at,expires_at,profiles!enrollments_user_id_fkey(full_name)")
      .eq("course_id", selected).eq("status", status).order("starts_at", { ascending: false }).limit(1000));
  }, [selected, status]);

  const grant = () => act.run(async () => {
    const e164 = toIndianE164(phone);
    if (!e164) throw new Error("Enter a valid 10-digit mobile number");
    const found = await must<{ id: string }[]>(supabase().rpc("admin_list_students", { p_search: e164, p_limit: 1 }));
    if (!found.length) throw new Error("No student with that number has signed up yet. Use CSV import to invite them.");
    await must(supabase().rpc("admin_grant_course_access", { p_user_id: found[0].id, p_course_id: selected, p_expires_at: fromLocalInput(expires) }));
    setPhone(""); setExpires(""); list.reload();
  });
  const revoke = (r: Row) => act.run(async () => {
    if (!confirm(`Revoke ${r.profiles?.full_name || "this student"}'s access?`)) return;
    await must(supabase().rpc("admin_revoke_course_access", { p_user_id: r.user_id, p_course_id: selected }));
    list.reload();
  });

  return (
    <>
      <PageHeader title="Enrollments" sub="Who can open each course. Assign or revoke access here." />
      <Loading error={courses.error} loading={courses.loading} />
      {courses.data && (courses.data.length === 0 ? <Empty>Create a course first.</Empty> : (
        <>
          <div className="toolbar">
            <select value={selected} onChange={(e) => setCourseId(e.target.value)} style={{ maxWidth: 360 }}>
              {courses.data.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}
            </select>
            {["active", "revoked", "expired"].map((s) => (
              <button key={s} className={`tab ${status === s ? "active" : ""}`} onClick={() => setStatus(s)}>{s}</button>
            ))}
          </div>
          <div className="card" style={{ marginBottom: 20 }}>
            <div className="row form" style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(200px,1fr))", alignItems: "end" }}>
              <Field label="Student mobile number"><input value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="98765 43210" /></Field>
              <Field label="Access until (optional)"><input type="datetime-local" value={expires} onChange={(e) => setExpires(e.target.value)} /></Field>
              <button className="btn" onClick={grant} disabled={act.busy}>Assign access</button>
            </div>
            {act.error && <p className="error">{act.error}</p>}
          </div>
          <Loading error={list.error} loading={list.loading} />
          {list.data && (list.data.length === 0 ? <Empty>No {status} enrollments.</Empty> : (
            <div className="table-wrap"><table>
              <thead><tr><th>Student</th><th>Source</th><th>Since</th><th>Until</th><th /></tr></thead>
              <tbody>{list.data.map((r) => (
                <tr key={r.id}>
                  <td><button className="link" onClick={() => setOpen(r.user_id)}>{r.profiles?.full_name || "(no name)"}</button></td>
                  <td><Pill>{r.source.replace("_", " ")}</Pill></td>
                  <td>{day(r.starts_at)}</td><td>{r.expires_at ? day(r.expires_at) : "Lifetime"}</td>
                  <td>{r.status === "active" && <button className="btn danger small" onClick={() => revoke(r)} disabled={act.busy}>Revoke</button>}</td>
                </tr>
              ))}</tbody>
            </table></div>
          ))}
        </>
      ))}
      {open && <StudentDetail userId={open} onClose={() => setOpen(null)} onChanged={list.reload} />}
    </>
  );
}
