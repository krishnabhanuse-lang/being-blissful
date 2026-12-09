"use client";
import ActivityFeed from "@/components/ActivityFeed";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses } from "@/lib/courses";
import { day, fromLocalInput, when } from "@/lib/format";
import { formatInr } from "@/lib/phone";
import { Field, Loading, Modal, Pill, useAction } from "./ui";

type Enrollment = { course_id: string; course_title: string; status: string; source: string; starts_at: string;
  expires_at: string | null; completed: number; total: number; last_watched_at: string | null };
type Detail = {
  profile: { id: string; full_name: string; phone: string | null; email: string | null; avatar_url: string | null;
    bio: string | null; is_blocked: boolean; onboarded: boolean; created_at: string };
  is_admin: boolean; enrollments: Enrollment[]; workshops_attended: number;
  purchases: { id: string; course_title: string; status: string; amount_inr: number; provider_ref: string | null; created_at: string }[];
};

export default function StudentDetail({ userId, onClose, onChanged }: { userId: string; onClose: () => void; onChanged?: () => void }) {
  const { data, error, loading, reload } = useLoad(async () => {
    const [detail, courses] = await Promise.all([must<Detail>(supabase().rpc("admin_get_student", { p_user_id: userId })), listCourses()]);
    return { detail, courses };
  }, [userId]);
  const act = useAction();
  const [grantCourse, setGrantCourse] = useState("");
  const [expires, setExpires] = useState("");
  const [note, setNote] = useState({ title: "", body: "" });
  const [sent, setSent] = useState(false);

  const d = data?.detail;
  const changed = () => { reload(); onChanged?.(); };

  const toggleBlock = () => d && act.run(async () => {
    if (!confirm(d.profile.is_blocked ? "Unblock this student?" : "Block this student? They will not be able to post, message or buy.")) return;
    await must(supabase().rpc("admin_moderate", { p_target: "user", p_target_id: userId, p_status: d.profile.is_blocked ? "published" : "hidden" }));
    changed();
  });
  const grant = () => act.run(async () => {
    if (!grantCourse) throw new Error("Choose a course");
    await must(supabase().rpc("admin_grant_course_access", { p_user_id: userId, p_course_id: grantCourse, p_expires_at: fromLocalInput(expires) }));
    setGrantCourse(""); setExpires(""); changed();
  });
  const revoke = (e: Enrollment) => act.run(async () => {
    if (!confirm(`Revoke access to "${e.course_title}"?`)) return;
    await must(supabase().rpc("admin_revoke_course_access", { p_user_id: userId, p_course_id: e.course_id }));
    changed();
  });
  const notify = () => act.run(async () => {
    await must(supabase().rpc("admin_send_notification", { p_audience: "user", p_title: note.title, p_body: note.body, p_user_id: userId }));
    setNote({ title: "", body: "" }); setSent(true);
  });

  return (
    <Modal title={d?.profile.full_name || "Student"} onClose={onClose} wide>
      <Loading error={error} loading={loading} />
      {d && (
        <div className="form">
          <div className="tree-head">
            {d.profile.avatar_url && <img src={d.profile.avatar_url} alt="" className="thumb" style={{ width: 48, height: 48, borderRadius: 24 }} />}
            <div className="grow">
              <div>{d.profile.phone ?? "—"} · {d.profile.email ?? "no email"}</div>
              <div className="muted">Joined {day(d.profile.created_at)} · {d.workshops_attended} workshop(s) attended
                {!d.profile.onboarded && " · registration not completed"}</div>
            </div>
            {d.is_admin && <Pill tone="gold">Admin</Pill>}
            {d.profile.is_blocked ? <Pill tone="red">Blocked</Pill> : <Pill tone="green">Active</Pill>}
            <button className={`btn small ${d.profile.is_blocked ? "ghost" : "danger"}`} onClick={toggleBlock} disabled={act.busy}>
              {d.profile.is_blocked ? "Unblock" : "Block"}
            </button>
          </div>
          {act.error && <p className="error">{act.error}</p>}

          <h3>Courses</h3>
          {d.enrollments.length === 0 ? <p className="muted">Not enrolled in any course.</p> : (
            <div className="table-wrap"><table>
              <thead><tr><th>Course</th><th>Status</th><th>Progress</th><th>Access</th><th /></tr></thead>
              <tbody>
                {d.enrollments.map((e) => (
                  <tr key={e.course_id}>
                    <td>{e.course_title}<br /><span className="muted">via {e.source.replace("_", " ")}</span></td>
                    <td><Pill tone={e.status === "active" ? "green" : "red"}>{e.status}</Pill></td>
                    <td>{e.completed}/{e.total} lessons<br /><span className="muted">Last watched {when(e.last_watched_at)}</span></td>
                    <td>{day(e.starts_at)}<br /><span className="muted">{e.expires_at ? `until ${day(e.expires_at)}` : "lifetime"}</span></td>
                    <td>{e.status === "active" && <button className="btn danger small" onClick={() => revoke(e)} disabled={act.busy}>Revoke</button>}</td>
                  </tr>
                ))}
              </tbody>
            </table></div>
          )}
          <div className="row">
            <Field label="Give access to a course">
              <select value={grantCourse} onChange={(e) => setGrantCourse(e.target.value)}>
                <option value="">Choose a course…</option>
                {data!.courses.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}
              </select>
            </Field>
            <Field label="Access until (optional)" hint="Empty = the course's default access period">
              <input type="datetime-local" value={expires} onChange={(e) => setExpires(e.target.value)} />
            </Field>
          </div>
          <div><button className="btn small" onClick={grant} disabled={act.busy || !grantCourse}>Grant access</button></div>

          {d.purchases.length > 0 && (
            <>
              <h3>Payments</h3>
              <div className="table-wrap"><table><tbody>
                {d.purchases.map((p) => (
                  <tr key={p.id}><td>{p.course_title}</td><td>{formatInr(p.amount_inr)}</td><td><code>{p.provider_ref ?? "—"}</code></td>
                    <td><Pill tone={p.status === "approved" ? "green" : p.status === "pending" ? "gold" : "grey"}>{p.status}</Pill></td><td>{when(p.created_at)}</td></tr>
                ))}
              </tbody></table></div>
            </>
          )}

          <h3>Activity</h3>
          <ActivityFeed userId={userId} compact />

          <h3>Send a notification to this student</h3>
          <input placeholder="Title" value={note.title} onChange={(e) => { setNote({ ...note, title: e.target.value }); setSent(false); }} />
          <textarea placeholder="Message (optional)" value={note.body} onChange={(e) => setNote({ ...note, body: e.target.value })} />
          <div><button className="btn small" onClick={notify} disabled={act.busy || !note.title.trim()}>Send</button> {sent && <span className="ok">Sent ✓</span>}</div>
        </div>
      )}
    </Modal>
  );
}
