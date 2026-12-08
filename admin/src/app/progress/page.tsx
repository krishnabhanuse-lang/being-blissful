"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses } from "@/lib/courses";
import { day, downloadCsv, when } from "@/lib/format";
import { Empty, Loading, PageHeader, Pill } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Row = { user_id: string; full_name: string; phone: string | null; enrollment_status: string; enrolled_at: string;
  completed_lessons: number; total_lessons: number; percent: number; last_watched_at: string | null };

export default function ProgressPage() {
  const courses = useLoad(listCourses, []);
  const [courseId, setCourseId] = useState("");
  const [open, setOpen] = useState<string | null>(null);
  const [now] = useState(() => Date.now());
  const selected = courseId || courses.data?.[0]?.id || "";
  const report = useLoad(async () => (selected ? must<Row[]>(supabase().rpc("admin_progress_report", { p_course_id: selected })) : []), [selected]);
  const rows = report.data ?? [];
  const active = rows.filter((r) => r.enrollment_status === "active");
  const avg = active.length ? Math.round(active.reduce((s, r) => s + Number(r.percent), 0) / active.length) : 0;
  const finished = active.filter((r) => Number(r.percent) >= 100).length;
  const idle = active.filter((r) => !r.last_watched_at || now - new Date(r.last_watched_at).getTime() > 14 * 86400000).length;
  const title = courses.data?.find((c) => c.id === selected)?.title ?? "course";

  return (
    <>
      <PageHeader title="Student progress reports" sub="Lesson completion per student">
        {rows.length > 0 && <button className="btn ghost small" onClick={() => downloadCsv(`progress-${title}.csv`,
          [["name", "phone", "status", "enrolled", "completed", "total", "percent", "last_watched"],
           ...rows.map((r) => [r.full_name, r.phone, r.enrollment_status, r.enrolled_at, r.completed_lessons, r.total_lessons, r.percent, r.last_watched_at])])}>Export CSV</button>}
      </PageHeader>
      <Loading error={courses.error} loading={courses.loading} />
      {courses.data && courses.data.length > 0 && (
        <div className="toolbar">
          <select value={selected} onChange={(e) => setCourseId(e.target.value)} style={{ maxWidth: 360 }}>
            {courses.data.map((c) => <option key={c.id} value={c.id}>{c.title}</option>)}
          </select>
        </div>
      )}
      <div className="stats">
        <div className="stat"><b>{active.length}</b><span className="muted">Active students</span></div>
        <div className="stat"><b>{avg}%</b><span className="muted">Average completion</span></div>
        <div className="stat"><b>{finished}</b><span className="muted">Finished the course</span></div>
        <div className="stat"><b>{idle}</b><span className="muted">Inactive 14+ days</span></div>
      </div>
      <Loading error={report.error} loading={report.loading} />
      {report.data && rows.length === 0 && <Empty>No students enrolled in this course yet.</Empty>}
      {rows.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>Student</th><th>Progress</th><th>Lessons</th><th>Last watched</th><th>Enrolled</th></tr></thead>
          <tbody>{rows.map((r) => (
            <tr key={r.user_id}>
              <td><button className="link" onClick={() => setOpen(r.user_id)}>{r.full_name || "(no name)"}</button><br /><span className="muted">{r.phone}</span>
                {r.enrollment_status !== "active" && <> <Pill tone="red">{r.enrollment_status}</Pill></>}</td>
              <td style={{ minWidth: 140 }}><div className="bar"><i style={{ width: `${Math.min(100, Number(r.percent))}%` }} /></div><small>{r.percent}%</small></td>
              <td>{r.completed_lessons}/{r.total_lessons}</td>
              <td>{when(r.last_watched_at)}</td>
              <td>{day(r.enrolled_at)}</td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {open && <StudentDetail userId={open} onClose={() => setOpen(null)} />}
    </>
  );
}
