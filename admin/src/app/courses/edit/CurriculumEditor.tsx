"use client";
import { useState } from "react";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { duration } from "@/lib/format";
import { parseVimeo, vimeoDetails, vimeoEmbedUrl } from "@/lib/vimeo";
import { Check, Empty, Field, Loading, Modal, PageHeader, Pill, useAction } from "@/components/ui";
import CourseForm, { type Course } from "@/components/CourseForm";

type Mod = { id: string; title: string; description: string | null; sort_order: number; is_published: boolean };
type Topic = { id: string; module_id: string; title: string; sort_order: number; is_published: boolean };
type Lesson = { id: string; topic_id: string; title: string; description: string | null; vimeo_video_id: string | null;
  vimeo_hash: string | null; duration_seconds: number | null; is_preview: boolean; sort_order: number; is_published: boolean };
type Resource = { id: string; lesson_id: string; title: string; storage_path: string; size_bytes: number | null; sort_order: number };

type Editing =
  | { kind: "module"; row: Partial<Mod> }
  | { kind: "topic"; row: Partial<Topic> }
  | { kind: "lesson"; row: Partial<Lesson> };

export default function CurriculumEditor({ courseId }: { courseId: string }) {
  const db = supabase();
  const { data, error, loading, reload } = useLoad(async () => {
    const [course, modules, lessons] = await Promise.all([
      must<Course>(db.from("courses").select("*").eq("id", courseId).single()),
      must<Mod[]>(db.from("modules").select("*").eq("course_id", courseId).order("sort_order").order("created_at")),
      must<Lesson[]>(db.rpc("admin_course_lessons", { p_course_id: courseId })),
    ]);
    const modIds = modules.map((m) => m.id);
    const topics = modIds.length ? await must<Topic[]>(db.from("topics").select("*").in("module_id", modIds).order("sort_order").order("created_at")) : [];
    const lessonIds = lessons.map((l) => l.id);
    const resources = lessonIds.length ? await must<Resource[]>(db.from("lesson_resources").select("*").in("lesson_id", lessonIds).order("sort_order")) : [];
    return { course, modules, topics, lessons, resources };
  }, [courseId]);
  const [editing, setEditing] = useState<Editing | null>(null);
  const [courseOpen, setCourseOpen] = useState(false);
  const act = useAction();

  const table = { module: "modules", topic: "topics", lesson: "lessons" } as const;

  /** Swap sort order with the neighbour (dir -1 = up, +1 = down). */
  const move = (kind: keyof typeof table, list: { id: string; sort_order: number }[], i: number, dir: number) => act.run(async () => {
    const j = i + dir;
    if (j < 0 || j >= list.length) return;
    // Renumber the whole sibling list so equal sort_orders don't get stuck.
    const order = list.map((x) => x.id);
    [order[i], order[j]] = [order[j], order[i]];
    await Promise.all(order.map((id, idx) => must(db.from(table[kind]).update({ sort_order: idx + 1 }).eq("id", id))));
    reload();
  });
  const remove = (kind: keyof typeof table, id: string, title: string) => act.run(async () => {
    const extra = kind === "lesson" ? "" : " and everything inside it";
    if (!confirm(`Delete "${title}"${extra}? Student progress for these lessons is deleted too.`)) return;
    await must(db.from(table[kind]).delete().eq("id", id));
    reload();
  });

  if (!data) return <Loading error={error} loading={loading} />;
  const { course, modules, topics, lessons, resources } = data;
  const totalSecs = lessons.reduce((s, l) => s + (l.duration_seconds ?? 0), 0);

  return (
    <>
      <p><Link href="/courses/">← All courses</Link></p>
      <PageHeader title={course.title} sub={`${modules.length} modules · ${topics.length} topics · ${lessons.length} lessons · ${duration(totalSecs)}`}>
        {course.is_published ? <Pill tone="green">Published</Pill> : <Pill>Draft</Pill>}
        <button className="btn ghost small" onClick={() => setCourseOpen(true)}>Course details</button>
        <button className="btn small" onClick={() => setEditing({ kind: "module", row: { sort_order: modules.length + 1, is_published: true } })}>+ Module</button>
      </PageHeader>
      {act.error && <p className="error">{act.error}</p>}
      {modules.length === 0 && <Empty>Start by adding a module (for example “Week 1” or “Foundations”).</Empty>}
      <div className="tree">
        {modules.map((m, mi) => {
          const mTopics = topics.filter((t) => t.module_id === m.id);
          return (
            <div className="module" key={m.id}>
              <div className="tree-head">
                <h3>{mi + 1}. {m.title}</h3>
                {!m.is_published && <Pill>Hidden</Pill>}
                <button className="icon-btn" onClick={() => move("module", modules, mi, -1)} title="Move up">↑</button>
                <button className="icon-btn" onClick={() => move("module", modules, mi, 1)} title="Move down">↓</button>
                <button className="icon-btn" onClick={() => setEditing({ kind: "module", row: m })}>Edit</button>
                <button className="icon-btn" onClick={() => remove("module", m.id, m.title)}>Delete</button>
                <button className="btn ghost small" onClick={() => setEditing({ kind: "topic", row: { module_id: m.id, sort_order: mTopics.length + 1, is_published: true } })}>+ Topic</button>
              </div>
              {m.description && <p className="muted">{m.description}</p>}
              {mTopics.length === 0 && <p className="muted">Add a topic to hold lessons.</p>}
              {mTopics.map((t, ti) => {
                const tLessons = lessons.filter((l) => l.topic_id === t.id);
                return (
                  <div className="topic" key={t.id}>
                    <div className="tree-head">
                      <h4>{t.title}</h4>
                      {!t.is_published && <Pill>Hidden</Pill>}
                      <button className="icon-btn" onClick={() => move("topic", mTopics, ti, -1)}>↑</button>
                      <button className="icon-btn" onClick={() => move("topic", mTopics, ti, 1)}>↓</button>
                      <button className="icon-btn" onClick={() => setEditing({ kind: "topic", row: t })}>Edit</button>
                      <button className="icon-btn" onClick={() => remove("topic", t.id, t.title)}>Delete</button>
                      <button className="btn ghost small" onClick={() => setEditing({ kind: "lesson", row: { topic_id: t.id, sort_order: tLessons.length + 1, is_published: true } })}>+ Lesson</button>
                    </div>
                    {tLessons.map((l, li) => {
                      const res = resources.filter((r) => r.lesson_id === l.id);
                      return (
                        <div className="lesson" key={l.id}>
                          <span>▶</span>
                          <div className="grow">
                            <div>{l.title}</div>
                            <small className="muted">
                              {l.vimeo_video_id ? `Vimeo ${l.vimeo_video_id}` : <span className="error">No video</span>} · {duration(l.duration_seconds)}
                              {res.length > 0 && ` · ${res.length} PDF`}
                            </small>
                          </div>
                          {l.is_preview && <Pill tone="gold">Free preview</Pill>}
                          {!l.is_published && <Pill>Hidden</Pill>}
                          <button className="icon-btn" onClick={() => move("lesson", tLessons, li, -1)}>↑</button>
                          <button className="icon-btn" onClick={() => move("lesson", tLessons, li, 1)}>↓</button>
                          <button className="icon-btn" onClick={() => setEditing({ kind: "lesson", row: l })}>Edit</button>
                          <button className="icon-btn" onClick={() => remove("lesson", l.id, l.title)}>Delete</button>
                        </div>
                      );
                    })}
                  </div>
                );
              })}
            </div>
          );
        })}
      </div>
      {editing?.kind === "module" && <ModuleForm courseId={courseId} row={editing.row} onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} />}
      {editing?.kind === "topic" && <TopicForm row={editing.row} onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} />}
      {editing?.kind === "lesson" && (
        <LessonForm courseId={courseId} row={editing.row} resources={resources.filter((r) => r.lesson_id === editing.row.id)}
          onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} onResources={reload} />
      )}
      {courseOpen && <CourseForm course={course} onClose={() => setCourseOpen(false)} onSaved={() => { setCourseOpen(false); reload(); }} />}
    </>
  );
}

function ModuleForm({ courseId, row, onClose, onSaved }: { courseId: string; row: Partial<Mod>; onClose: () => void; onSaved: () => void }) {
  const [m, setM] = useState(row);
  const act = useAction();
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      const v = { title: m.title?.trim(), description: m.description || null, sort_order: m.sort_order ?? 0, is_published: !!m.is_published };
      await must(m.id ? supabase().from("modules").update(v).eq("id", m.id) : supabase().from("modules").insert({ ...v, course_id: courseId }));
      onSaved();
    });
  };
  return (
    <Modal title={m.id ? "Edit module" : "New module"} onClose={onClose}>
      <form className="form" onSubmit={save}>
        <Field label="Title"><input value={m.title ?? ""} onChange={(e) => setM({ ...m, title: e.target.value })} required autoFocus /></Field>
        <Field label="Description"><textarea value={m.description ?? ""} onChange={(e) => setM({ ...m, description: e.target.value })} /></Field>
        <Check label="Visible to students" checked={!!m.is_published} onChange={(v) => setM({ ...m, is_published: v })} />
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions"><button className="btn" disabled={act.busy}>Save</button><button type="button" className="btn ghost" onClick={onClose}>Cancel</button></div>
      </form>
    </Modal>
  );
}

function TopicForm({ row, onClose, onSaved }: { row: Partial<Topic>; onClose: () => void; onSaved: () => void }) {
  const [t, setT] = useState(row);
  const act = useAction();
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      const v = { title: t.title?.trim(), sort_order: t.sort_order ?? 0, is_published: !!t.is_published };
      await must(t.id ? supabase().from("topics").update(v).eq("id", t.id) : supabase().from("topics").insert({ ...v, module_id: t.module_id }));
      onSaved();
    });
  };
  return (
    <Modal title={t.id ? "Edit topic" : "New topic"} onClose={onClose}>
      <form className="form" onSubmit={save}>
        <Field label="Title"><input value={t.title ?? ""} onChange={(e) => setT({ ...t, title: e.target.value })} required autoFocus /></Field>
        <Check label="Visible to students" checked={!!t.is_published} onChange={(v) => setT({ ...t, is_published: v })} />
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions"><button className="btn" disabled={act.busy}>Save</button><button type="button" className="btn ghost" onClick={onClose}>Cancel</button></div>
      </form>
    </Modal>
  );
}

function LessonForm({ courseId, row, resources, onClose, onSaved, onResources }: {
  courseId: string; row: Partial<Lesson>; resources: Resource[]; onClose: () => void; onSaved: () => void; onResources: () => void }) {
  const [l, setL] = useState(row);
  const [vimeoInput, setVimeoInput] = useState(row.vimeo_video_id ? `https://vimeo.com/${row.vimeo_video_id}${row.vimeo_hash ? "/" + row.vimeo_hash : ""}` : "");
  const [info, setInfo] = useState<string | null>(null);
  const [preview, setPreview] = useState(false);
  const act = useAction();
  const parsed = vimeoInput.trim() ? parseVimeo(vimeoInput) : null;

  const lookup = () => act.run(async () => {
    if (!parsed) throw new Error("Paste a Vimeo link or video number first");
    const d = await vimeoDetails(parsed.id, parsed.hash);
    if (!d) { setInfo("Vimeo didn't return details (the video may be restricted to your app domain). Enter the title and duration yourself."); return; }
    setL((p) => ({ ...p, title: p.title || d.title, duration_seconds: d.duration }));
    setInfo(`Found “${d.title}” · ${duration(d.duration)}`);
  });

  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      if (vimeoInput.trim() && !parsed) throw new Error("That doesn't look like a Vimeo link or video number");
      const v = {
        title: l.title?.trim(), description: l.description || null, vimeo_video_id: parsed?.id ?? null, vimeo_hash: parsed?.hash ?? null,
        duration_seconds: l.duration_seconds ? Number(l.duration_seconds) : null, is_preview: !!l.is_preview,
        is_published: !!l.is_published, sort_order: l.sort_order ?? 0,
      };
      if (!v.title) throw new Error("Title is required");
      await must(l.id ? supabase().from("lessons").update(v).eq("id", l.id) : supabase().from("lessons").insert({ ...v, topic_id: l.topic_id }));
      onSaved();
    });
  };

  const upload = (file: File | undefined) => file && act.run(async () => {
    if (!l.id) throw new Error("Save the lesson first, then add PDFs");
    if (file.type !== "application/pdf") throw new Error("Only PDF files");
    if (file.size > 50 * 1024 * 1024) throw new Error("PDF must be under 50 MB");
    const path = `${courseId}/${l.id}/${crypto.randomUUID()}.pdf`;
    const db = supabase();
    const up = await db.storage.from("course-resources").upload(path, file, { contentType: "application/pdf" });
    if (up.error) throw up.error;
    await must(db.from("lesson_resources").insert({ lesson_id: l.id, title: file.name.replace(/\.pdf$/i, ""), storage_path: path,
      size_bytes: file.size, sort_order: resources.length + 1 }));
    onResources();
  });
  const removeResource = (r: Resource) => act.run(async () => {
    if (!confirm(`Remove "${r.title}"?`)) return;
    await must(supabase().from("lesson_resources").delete().eq("id", r.id));
    await supabase().storage.from("course-resources").remove([r.storage_path]);
    onResources();
  });
  const openResource = (r: Resource) => act.run(async () => {
    const { data, error } = await supabase().storage.from("course-resources").createSignedUrl(r.storage_path, 120);
    if (error) throw error;
    window.open(data.signedUrl, "_blank", "noopener");
  });

  return (
    <Modal title={l.id ? "Edit lesson" : "New lesson"} onClose={onClose} wide>
      <form className="form" onSubmit={save}>
        <Field label="Vimeo video" hint="Paste the link from your Vimeo library (unlisted links with a hash work too), or just the video number">
          <div className="toolbar" style={{ margin: 0 }}>
            <input className="grow" value={vimeoInput} onChange={(e) => { setVimeoInput(e.target.value); setPreview(false); setInfo(null); }} placeholder="https://vimeo.com/123456789/abcdef1234" />
            <button type="button" className="btn ghost small" onClick={lookup} disabled={!parsed || act.busy}>Get details</button>
            <button type="button" className="btn ghost small" onClick={() => setPreview((p) => !p)} disabled={!parsed}>{preview ? "Hide" : "Preview"}</button>
          </div>
        </Field>
        {parsed && <small className="muted">Video <code>{parsed.id}</code>{parsed.hash && <> · privacy hash <code>{parsed.hash}</code></>}</small>}
        {vimeoInput.trim() && !parsed && <small className="error">Not a Vimeo link</small>}
        {info && <small className="muted">{info}</small>}
        {preview && parsed && <div className="video-preview"><iframe src={vimeoEmbedUrl(parsed.id, parsed.hash)} allow="fullscreen; picture-in-picture" title="Preview" /></div>}
        <Field label="Title"><input value={l.title ?? ""} onChange={(e) => setL({ ...l, title: e.target.value })} required /></Field>
        <Field label="Description"><textarea value={l.description ?? ""} onChange={(e) => setL({ ...l, description: e.target.value })} /></Field>
        <div className="row">
          <Field label="Duration (seconds)"><input type="number" min={0} value={l.duration_seconds ?? ""} onChange={(e) => setL({ ...l, duration_seconds: e.target.value ? Number(e.target.value) : null })} /></Field>
        </div>
        <div className="toolbar">
          <Check label="Free preview (anyone can watch)" checked={!!l.is_preview} onChange={(v) => setL({ ...l, is_preview: v })} />
          <Check label="Visible to students" checked={!!l.is_published} onChange={(v) => setL({ ...l, is_published: v })} />
        </div>
        <small className="muted">Publishing a new lesson notifies every enrolled student.</small>

        <h3>PDF resources</h3>
        {!l.id ? <p className="muted">Save the lesson first, then add PDFs.</p> : (
          <>
            {resources.length === 0 && <p className="muted">No PDFs yet.</p>}
            {resources.map((r) => (
              <div key={r.id} className="lesson">
                <span>📄</span><span className="grow">{r.title}</span>
                <small className="muted">{r.size_bytes ? `${(r.size_bytes / 1048576).toFixed(1)} MB` : ""}</small>
                <button type="button" className="icon-btn" onClick={() => openResource(r)}>Open</button>
                <button type="button" className="icon-btn" onClick={() => removeResource(r)}>Remove</button>
              </div>
            ))}
            <label className="btn ghost small" style={{ alignSelf: "flex-start" }}>Upload PDF<input type="file" accept="application/pdf" hidden onChange={(e) => upload(e.target.files?.[0])} /></label>
          </>
        )}
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions">
          <button className="btn" disabled={act.busy}>{act.busy ? "Saving…" : "Save lesson"}</button>
          <button type="button" className="btn ghost" onClick={onClose}>Cancel</button>
        </div>
      </form>
    </Modal>
  );
}
