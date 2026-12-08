"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses } from "@/lib/courses";
import { when } from "@/lib/format";
import { toIndianE164 } from "@/lib/phone";
import { Field, Loading, PageHeader, useAction } from "@/components/ui";

type N = { title: string; body: string | null; created_at: string; pushed_at: string | null };

export default function NotificationsPage() {
  const [form, setForm] = useState({ audience: "all", course: "", phone: "", title: "", body: "" });
  const [result, setResult] = useState<string | null>(null);
  const act = useAction();
  const { data, error, loading, reload } = useLoad(async () => {
    const [courses, recent] = await Promise.all([listCourses(),
      must<N[]>(supabase().from("notifications").select("title,body,created_at,pushed_at").eq("type", "admin").order("created_at", { ascending: false }).limit(1000))]);
    // One broadcast = many rows (one per student); group them by title + minute.
    const groups = new Map<string, N & { count: number; pushed: number }>();
    for (const n of recent) {
      const k = `${n.title}|${n.created_at.slice(0, 16)}`;
      const g = groups.get(k) ?? { ...n, count: 0, pushed: 0 };
      g.count++; if (n.pushed_at) g.pushed++;
      groups.set(k, g);
    }
    return { courses, sent: [...groups.values()].slice(0, 30) };
  }, []);

  const send = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      let userId: string | null = null;
      if (form.audience === "user") {
        const e164 = toIndianE164(form.phone);
        if (!e164) throw new Error("Enter a valid mobile number");
        const found = await must<{ id: string }[]>(supabase().rpc("admin_list_students", { p_search: e164, p_limit: 1 }));
        if (!found.length) throw new Error("No student with that number");
        userId = found[0].id;
      }
      if (form.audience === "course" && !form.course) throw new Error("Choose a course");
      const label = form.audience === "all" ? "all students" : form.audience === "course" ? "this course's students" : "this student";
      if (!confirm(`Send "${form.title}" to ${label}?`)) return;
      const n = await must<number>(supabase().rpc("admin_send_notification", { p_audience: form.audience, p_title: form.title, p_body: form.body,
        p_course_id: form.audience === "course" ? form.course : null, p_user_id: userId }));
      setResult(`Sent to ${n} student${n === 1 ? "" : "s"}.`);
      setForm({ ...form, title: "", body: "" });
      reload();
    });
  };

  return (
    <>
      <PageHeader title="Push notifications" sub="Appears in the app's notification bell. Phone push delivery starts once Firebase is connected (Phase 9)." />
      <form className="card form" onSubmit={send} style={{ marginBottom: 24, maxWidth: 720 }}>
        <div className="row">
          <Field label="Send to">
            <select value={form.audience} onChange={(e) => setForm({ ...form, audience: e.target.value })}>
              <option value="all">All students</option>
              <option value="course">Students of a course</option>
              <option value="user">One student</option>
            </select>
          </Field>
          {form.audience === "course" && (
            <Field label="Course">
              <select value={form.course} onChange={(e) => setForm({ ...form, course: e.target.value })}>
                <option value="">Choose…</option>
                {data?.courses.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}
              </select>
            </Field>
          )}
          {form.audience === "user" && <Field label="Mobile number"><input value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} /></Field>}
        </div>
        <Field label="Title"><input value={form.title} maxLength={200} onChange={(e) => { setForm({ ...form, title: e.target.value }); setResult(null); }} required /></Field>
        <Field label="Message"><textarea value={form.body} onChange={(e) => setForm({ ...form, body: e.target.value })} /></Field>
        {act.error && <p className="error">{act.error}</p>}
        {result && <p className="ok">{result}</p>}
        <div><button className="btn" disabled={act.busy || !form.title.trim()}>{act.busy ? "Sending…" : "Send notification"}</button></div>
      </form>
      <h2>Recently sent</h2>
      <Loading error={error} loading={loading} />
      {data && (data.sent.length === 0 ? <p className="muted">Nothing sent yet.</p> : (
        <div className="table-wrap"><table>
          <thead><tr><th>Title</th><th>Message</th><th>Recipients</th><th>Sent</th></tr></thead>
          <tbody>{data.sent.map((n, i) => (
            <tr key={i}><td>{n.title}</td><td className="muted">{n.body}</td><td>{n.count}{n.pushed > 0 && <span className="muted"> ({n.pushed} pushed)</span>}</td><td>{when(n.created_at)}</td></tr>
          ))}</tbody>
        </table></div>
      ))}
    </>
  );
}
