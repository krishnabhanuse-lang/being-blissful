"use client";
import { useState } from "react";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { formatInr } from "@/lib/phone";
import { Empty, Loading, PageHeader, Pill } from "@/components/ui";
import CourseForm, { type Course } from "@/components/CourseForm";

const blank: Omit<Course, "id"> = { slug: "", title: "", subtitle: "", description: "", thumbnail_url: "", price_inr: 0, is_free: false,
  payment_instructions: "", access_days: null, is_published: false, sort_order: 0 };

export default function CoursesPage() {
  const { data, error, loading, reload } = useLoad(async () => {
    const [courses, lessons, enrolls] = await Promise.all([
      must<Course[]>(supabase().from("courses").select("*").order("sort_order").order("created_at")),
      must<{ course_id: string }[]>(supabase().from("lessons").select("course_id")),
      must<{ course_id: string }[]>(supabase().from("enrollments").select("course_id").eq("status", "active")),
    ]);
    const count = (rows: { course_id: string }[], id: string) => rows.filter((r) => r.course_id === id).length;
    return courses.map((c) => ({ ...c, lessons: count(lessons, c.id), students: count(enrolls, c.id) }));
  }, []);
  const [editing, setEditing] = useState<Partial<Course> | null>(null);

  return (
    <>
      <PageHeader title="Courses & lessons" sub="Course → Modules → Topics → Lessons">
        <button className="btn small" onClick={() => setEditing({ ...blank, sort_order: (data?.length ?? 0) + 1 })}>+ New course</button>
      </PageHeader>
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <Empty>No courses yet. Create your first course.</Empty>}
      {data && data.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th /><th>Course</th><th>Price</th><th>Lessons</th><th>Students</th><th>Status</th><th /></tr></thead>
          <tbody>{data.map((c) => (
            <tr key={c.id}>
              <td>{c.thumbnail_url ? <img src={c.thumbnail_url} alt="" className="thumb" /> : <div className="thumb" />}</td>
              <td><Link href={`/courses/edit/?id=${c.id}`}><strong>{c.title}</strong></Link><br /><code className="muted">{c.slug}</code></td>
              <td>{c.is_free ? "Free" : formatInr(c.price_inr)}<br /><span className="muted">{c.access_days ? `${c.access_days} days` : "Lifetime"}</span></td>
              <td>{c.lessons}</td><td>{c.students}</td>
              <td>{c.is_published ? <Pill tone="green">Published</Pill> : <Pill>Draft</Pill>}</td>
              <td className="actions">
                <button className="btn ghost small" onClick={() => setEditing(c)}>Details</button>
                <Link className="btn small" href={`/courses/edit/?id=${c.id}`}>Curriculum</Link>
              </td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {editing && <CourseForm course={editing} onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} />}
    </>
  );
}

