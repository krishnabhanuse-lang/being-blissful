"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { when } from "@/lib/format";
import { Check, Empty, Field, ImageUpload, Loading, Modal, PageHeader, Pill, useAction } from "@/components/ui";

type Ann = { id: string; title: string; body: string; image_url: string | null; is_published: boolean; published_at: string; created_at: string };

export default function AnnouncementsPage() {
  const [editing, setEditing] = useState<Partial<Ann> | null>(null);
  const { data, error, loading, reload } = useLoad(() => must<Ann[]>(supabase().from("announcements").select("*").order("published_at", { ascending: false }).limit(200)), []);
  return (
    <>
      <PageHeader title="Announcements" sub="Shown on the Home screen. Publishing a new one notifies every student.">
        <button className="btn small" onClick={() => setEditing({ is_published: true })}>+ New announcement</button>
      </PageHeader>
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <Empty>No announcements yet.</Empty>}
      <div className="list">
        {data?.map((a) => (
          <div className="post" key={a.id}>
            <div className="tree-head">
              <h3 className="grow">{a.title}</h3>
              {a.is_published ? <Pill tone="green">Published</Pill> : <Pill>Draft</Pill>}
              <span className="muted">{when(a.published_at)}</span>
              <button className="btn ghost small" onClick={() => setEditing(a)}>Edit</button>
            </div>
            {a.image_url && <img src={a.image_url} alt="" style={{ maxWidth: 320, borderRadius: 8, marginTop: 8 }} />}
            <p style={{ whiteSpace: "pre-wrap" }}>{a.body}</p>
          </div>
        ))}
      </div>
      {editing && <AnnForm row={editing} onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload(); }} />}
    </>
  );
}

function AnnForm({ row, onClose, onSaved }: { row: Partial<Ann>; onClose: () => void; onSaved: () => void }) {
  const [a, setA] = useState(row);
  const act = useAction();
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      const v = { title: a.title?.trim(), body: a.body?.trim(), image_url: a.image_url || null, is_published: !!a.is_published };
      if (!v.title || !v.body) throw new Error("Title and message are required");
      if (a.id) await must(supabase().from("announcements").update(v).eq("id", a.id));
      else await must(supabase().from("announcements").insert({ ...v, created_by: (await supabase().auth.getUser()).data.user?.id }));
      onSaved();
    });
  };
  const remove = () => act.run(async () => {
    if (!confirm("Delete this announcement?")) return;
    await must(supabase().from("announcements").delete().eq("id", a.id!));
    onSaved();
  });
  return (
    <Modal title={a.id ? "Edit announcement" : "New announcement"} onClose={onClose} wide>
      <form className="form" onSubmit={save}>
        <Field label="Title"><input value={a.title ?? ""} onChange={(e) => setA({ ...a, title: e.target.value })} required autoFocus /></Field>
        <Field label="Message"><textarea rows={6} value={a.body ?? ""} onChange={(e) => setA({ ...a, body: e.target.value })} required /></Field>
        <Field label="Image (optional)"><ImageUpload folder="announcements" value={a.image_url ?? ""} onChange={(v) => setA({ ...a, image_url: v })} /></Field>
        <Check label={a.id ? "Published" : "Publish now and notify all students"} checked={!!a.is_published} onChange={(v) => setA({ ...a, is_published: v })} />
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions">
          <button className="btn" disabled={act.busy}>{act.busy ? "Saving…" : "Save"}</button>
          <button type="button" className="btn ghost" onClick={onClose}>Cancel</button>
          {a.id && <button type="button" className="btn danger" style={{ marginLeft: "auto" }} onClick={remove}>Delete</button>}
        </div>
      </form>
    </Modal>
  );
}
