"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses, type CourseLite } from "@/lib/courses";
import { fromLocalInput, toLocalInput, when, downloadCsv } from "@/lib/format";
import { toIndianE164 } from "@/lib/phone";
import { Check, Empty, Field, ImageUpload, Loading, Modal, PageHeader, Pill, useAction } from "@/components/ui";

type Workshop = { id: string; title: string; description: string | null; host_name: string | null; cover_url: string | null;
  starts_at: string; ends_at: string; access: "all_registered" | "any_enrolled" | "course"; course_id: string | null;
  meeting_url: string | null; meeting_id: string | null; meeting_passcode: string | null; join_opens_minutes_before: number;
  is_published: boolean; attendee_count: number };
const ACCESS = { all_registered: "All registered students", any_enrolled: "Students enrolled in any course", course: "Students of one course" };

export default function WorkshopsPage() {
  const [tab, setTab] = useState<"upcoming" | "completed">("upcoming");
  const [editing, setEditing] = useState<Partial<Workshop> | null>(null);
  const [attendance, setAttendance] = useState<Workshop | null>(null);
  const act = useAction();
  const { data, error, loading, reload } = useLoad(async () => {
    const [workshops, courses] = await Promise.all([must<Workshop[]>(supabase().rpc("admin_list_workshops")), listCourses()]);
    return { workshops, courses };
  }, []);
  const [now] = useState(() => Date.now());
  const rows = (data?.workshops ?? []).filter((w) => (tab === "upcoming" ? new Date(w.ends_at).getTime() >= now : new Date(w.ends_at).getTime() < now));
  if (tab === "upcoming") rows.sort((a, b) => a.starts_at.localeCompare(b.starts_at));

  const remind = (w: Workshop) => act.run(async () => {
    const audience = w.access === "course" ? "course" : "all";
    const n = await must<number>(supabase().rpc("admin_send_notification", { p_audience: audience, p_course_id: w.course_id,
      p_title: `Workshop: ${w.title}`, p_body: `Starts ${when(w.starts_at)} IST. Open the Workshops tab to join.` }));
    alert(`Reminder sent to ${n} student(s).`);
  });

  return (
    <>
      <PageHeader title="Workshops" sub="Live sessions on Zoom or any meeting link. Links are only shown to allowed students.">
        <button className="btn small" onClick={() => {
          const start = new Date(Date.now() + 86400000); start.setMinutes(0, 0, 0);
          setEditing({ access: "any_enrolled", join_opens_minutes_before: 15, is_published: true, starts_at: start.toISOString(), ends_at: new Date(start.getTime() + 3600000).toISOString() });
        }}>+ New workshop</button>
      </PageHeader>
      <div className="tabs">{(["upcoming", "completed"] as const).map((t) => <button key={t} className={`tab ${tab === t ? "active" : ""}`} onClick={() => setTab(t)}>{t}</button>)}</div>
      {act.error && <p className="error">{act.error}</p>}
      <Loading error={error} loading={loading} />
      {data && rows.length === 0 && <Empty>No {tab} workshops.</Empty>}
      {rows.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>Workshop</th><th>When (IST)</th><th>Who can join</th><th>Attended</th><th /></tr></thead>
          <tbody>{rows.map((w) => (
            <tr key={w.id}>
              <td><strong>{w.title}</strong>{!w.is_published && <> <Pill>Draft</Pill></>}<br /><span className="muted">{w.host_name}</span></td>
              <td>{when(w.starts_at)}<br /><span className="muted">to {when(w.ends_at)}</span></td>
              <td>{w.access === "course" ? data!.courses.find((c) => c.id === w.course_id)?.title : ACCESS[w.access]}
                <br />{w.meeting_url ? <span className="muted">Link set</span> : <span className="error">No meeting link</span>}</td>
              <td>{w.attendee_count}</td>
              <td className="actions">
                <button className="btn ghost small" onClick={() => setEditing(w)}>Edit</button>
                <button className="btn ghost small" onClick={() => setAttendance(w)}>Attendance</button>
                {tab === "upcoming" && <button className="btn ghost small" onClick={() => remind(w)} disabled={act.busy}>Send reminder</button>}
              </td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {editing && data && <WorkshopForm row={editing} courses={data.courses} onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} />}
      {attendance && <Attendance w={attendance} onClose={() => { setAttendance(null); reload(); }} />}
    </>
  );
}

function WorkshopForm({ row, courses, onClose, onSaved }: { row: Partial<Workshop>; courses: CourseLite[]; onClose: () => void; onSaved: () => void }) {
  const [w, setW] = useState({ ...row, start: toLocalInput(row.starts_at), end: toLocalInput(row.ends_at) });
  const act = useAction();
  const set = (patch: Partial<typeof w>) => setW((p) => ({ ...p, ...patch }));
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      const v = {
        title: w.title?.trim(), description: w.description || null, host_name: w.host_name || null, cover_url: w.cover_url || null,
        starts_at: fromLocalInput(w.start), ends_at: fromLocalInput(w.end), access: w.access,
        course_id: w.access === "course" ? w.course_id || null : null, meeting_url: w.meeting_url?.trim() || null,
        meeting_id: w.meeting_id?.trim() || null, meeting_passcode: w.meeting_passcode?.trim() || null,
        join_opens_minutes_before: Number(w.join_opens_minutes_before) || 0, is_published: !!w.is_published,
      };
      if (!v.title || !v.starts_at || !v.ends_at) throw new Error("Title, start and end are required");
      if (v.ends_at <= v.starts_at) throw new Error("End must be after start");
      if (v.access === "course" && !v.course_id) throw new Error("Choose the course");
      if (v.meeting_url && !/^https:\/\//.test(v.meeting_url)) throw new Error("Meeting link must start with https://");
      await must(w.id ? supabase().from("workshops").update(v).eq("id", w.id) : supabase().from("workshops").insert(v));
      onSaved();
    });
  };
  const remove = () => act.run(async () => {
    if (!confirm("Delete this workshop and its attendance records?")) return;
    await must(supabase().from("workshops").delete().eq("id", w.id!));
    onSaved();
  });
  return (
    <Modal title={w.id ? "Edit workshop" : "New workshop"} onClose={onClose} wide>
      <form className="form" onSubmit={save}>
        <div className="row">
          <Field label="Title"><input value={w.title ?? ""} onChange={(e) => set({ title: e.target.value })} required /></Field>
          <Field label="Host"><input value={w.host_name ?? ""} onChange={(e) => set({ host_name: e.target.value })} /></Field>
        </div>
        <Field label="Description"><textarea value={w.description ?? ""} onChange={(e) => set({ description: e.target.value })} /></Field>
        <div className="row">
          <Field label="Starts (IST)"><input type="datetime-local" value={w.start} onChange={(e) => set({ start: e.target.value })} required /></Field>
          <Field label="Ends (IST)"><input type="datetime-local" value={w.end} onChange={(e) => set({ end: e.target.value })} required /></Field>
          <Field label="Join button opens (minutes before)"><input type="number" min={0} max={1440} value={w.join_opens_minutes_before ?? 15} onChange={(e) => set({ join_opens_minutes_before: Number(e.target.value) })} /></Field>
        </div>
        <div className="row">
          <Field label="Who can join">
            <select value={w.access} onChange={(e) => set({ access: e.target.value as Workshop["access"] })}>
              {Object.entries(ACCESS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            </select>
          </Field>
          {w.access === "course" && (
            <Field label="Course">
              <select value={w.course_id ?? ""} onChange={(e) => set({ course_id: e.target.value })}>
                <option value="">Choose…</option>
                {courses.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}
              </select>
            </Field>
          )}
        </div>
        <Field label="Meeting link (Zoom / Google Meet …)" hint="Never shown publicly. The app only reveals it to allowed students when the join window opens.">
          <input value={w.meeting_url ?? ""} onChange={(e) => set({ meeting_url: e.target.value })} placeholder="https://zoom.us/j/…" />
        </Field>
        <div className="row">
          <Field label="Meeting ID"><input value={w.meeting_id ?? ""} onChange={(e) => set({ meeting_id: e.target.value })} /></Field>
          <Field label="Passcode"><input value={w.meeting_passcode ?? ""} onChange={(e) => set({ meeting_passcode: e.target.value })} /></Field>
        </div>
        <Field label="Cover image"><ImageUpload folder="workshops" value={w.cover_url ?? ""} onChange={(v) => set({ cover_url: v })} /></Field>
        <Check label="Published (visible in the app)" checked={!!w.is_published} onChange={(v) => set({ is_published: v })} />
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions">
          <button className="btn" disabled={act.busy}>{act.busy ? "Saving…" : "Save workshop"}</button>
          <button type="button" className="btn ghost" onClick={onClose}>Cancel</button>
          {w.id && <button type="button" className="btn danger" style={{ marginLeft: "auto" }} onClick={remove}>Delete</button>}
        </div>
      </form>
    </Modal>
  );
}

type Att = { user_id: string; joined_at: string; join_count: number; marked_by: string | null; profiles: { full_name: string } | null };

function Attendance({ w, onClose }: { w: Workshop; onClose: () => void }) {
  const [phone, setPhone] = useState("");
  const act = useAction();
  const { data, error, loading, reload } = useLoad(() => must<Att[]>(supabase().from("workshop_attendance")
    .select("user_id,joined_at,join_count,marked_by,profiles!workshop_attendance_user_id_fkey(full_name)").eq("workshop_id", w.id).order("joined_at")), [w.id]);
  const mark = () => act.run(async () => {
    const e164 = toIndianE164(phone);
    if (!e164) throw new Error("Enter a valid mobile number");
    const found = await must<{ id: string }[]>(supabase().rpc("admin_list_students", { p_search: e164, p_limit: 1 }));
    if (!found.length) throw new Error("No student with that number");
    const me = (await supabase().auth.getUser()).data.user?.id;
    await must(supabase().from("workshop_attendance").upsert({ workshop_id: w.id, user_id: found[0].id, marked_by: me }));
    setPhone(""); reload();
  });
  const unmark = (a: Att) => act.run(async () => {
    await must(supabase().from("workshop_attendance").delete().eq("workshop_id", w.id).eq("user_id", a.user_id));
    reload();
  });
  return (
    <Modal title={`Attendance · ${w.title}`} onClose={onClose} wide>
      <div className="toolbar">
        <input className="search" placeholder="Mark present by mobile number" value={phone} onChange={(e) => setPhone(e.target.value)} />
        <button className="btn small" onClick={mark} disabled={act.busy}>Mark present</button>
        {data && data.length > 0 && <button className="btn ghost small" onClick={() => downloadCsv(`attendance-${w.title}.csv`,
          [["name", "joined_at", "join_count", "manual"], ...data.map((a) => [a.profiles?.full_name, a.joined_at, a.join_count, a.marked_by ? "yes" : "no"])])}>Export CSV</button>}
      </div>
      {act.error && <p className="error">{act.error}</p>}
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <p className="muted">Nobody has joined yet. Students are recorded automatically when they tap Join in the app.</p>}
      {data && data.length > 0 && (
        <table><tbody>{data.map((a) => (
          <tr key={a.user_id}><td>{a.profiles?.full_name || "Student"}</td><td>{when(a.joined_at)}</td><td>{a.join_count}× joined</td>
            <td>{a.marked_by ? <Pill>manual</Pill> : <Pill tone="green">app</Pill>}</td>
            <td><button className="icon-btn" onClick={() => unmark(a)}>Remove</button></td></tr>
        ))}</tbody></table>
      )}
    </Modal>
  );
}
