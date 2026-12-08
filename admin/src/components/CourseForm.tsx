"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must } from "@/lib/useLoad";
import { slugify } from "@/lib/format";
import { Check, Field, ImageUpload, Modal, useAction } from "./ui";

export type Course = { id: string; slug: string; title: string; subtitle: string | null; description: string | null;
  thumbnail_url: string | null; price_inr: number; is_free: boolean; payment_instructions: string | null;
  access_days: number | null; is_published: boolean; sort_order: number };

export default function CourseForm({ course, onClose, onSaved }: { course: Partial<Course>; onClose: () => void; onSaved: () => void }) {
  const [c, setC] = useState(course);
  const act = useAction();
  const set = <K extends keyof Course>(k: K, v: Course[K]) => setC((p) => ({ ...p, [k]: v }));

  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      const row = {
        slug: c.slug || slugify(c.title ?? ""), title: c.title?.trim(), subtitle: c.subtitle || null, description: c.description || null,
        thumbnail_url: c.thumbnail_url || null, price_inr: c.is_free ? 0 : Number(c.price_inr) || 0, is_free: !!c.is_free,
        payment_instructions: c.payment_instructions || null, access_days: c.access_days ? Number(c.access_days) : null,
        is_published: !!c.is_published, sort_order: Number(c.sort_order) || 0,
      };
      if (!row.title) throw new Error("Title is required");
      if (!row.is_free && row.price_inr <= 0) throw new Error("Set a price, or mark the course as free");
      await must(c.id ? supabase().from("courses").update(row).eq("id", c.id) : supabase().from("courses").insert(row));
      onSaved();
    });
  };
  const remove = () => act.run(async () => {
    if (!confirm(`Delete "${c.title}" with all its modules, lessons and progress? This cannot be undone.`)) return;
    await must(supabase().from("courses").delete().eq("id", c.id!));
    onSaved();
  });

  return (
    <Modal title={c.id ? "Edit course" : "New course"} onClose={onClose} wide>
      <form className="form" onSubmit={save}>
        <div className="row">
          <Field label="Title"><input value={c.title ?? ""} onChange={(e) => { set("title", e.target.value); if (!course.id) set("slug", slugify(e.target.value)); }} required /></Field>
          <Field label="Slug" hint="Used in links and CSV import"><input value={c.slug ?? ""} onChange={(e) => set("slug", slugify(e.target.value))} /></Field>
        </div>
        <Field label="Subtitle"><input value={c.subtitle ?? ""} onChange={(e) => set("subtitle", e.target.value)} /></Field>
        <Field label="Description"><textarea value={c.description ?? ""} onChange={(e) => set("description", e.target.value)} rows={5} /></Field>
        <Field label="Thumbnail (16:9)"><ImageUpload folder="courses" value={c.thumbnail_url ?? ""} onChange={(v) => set("thumbnail_url", v)} /></Field>
        <div className="row">
          <Field label="Price (₹)"><input type="number" min={0} step="1" value={c.price_inr ?? 0} disabled={c.is_free} onChange={(e) => set("price_inr", Number(e.target.value))} /></Field>
          <Field label="Access period (days)" hint="Empty = lifetime access"><input type="number" min={1} value={c.access_days ?? ""} onChange={(e) => set("access_days", e.target.value ? Number(e.target.value) : null)} /></Field>
          <Field label="Display order"><input type="number" value={c.sort_order ?? 0} onChange={(e) => set("sort_order", Number(e.target.value))} /></Field>
        </div>
        <Field label="Payment instructions" hint="Shown to students before they pay: UPI ID, bank details, QR note, WhatsApp number…">
          <textarea value={c.payment_instructions ?? ""} onChange={(e) => set("payment_instructions", e.target.value)} placeholder={"Pay via UPI to: yourname@upi\nOr bank transfer: A/C …, IFSC …\nThen submit the UTR number below."} />
        </Field>
        <div className="toolbar">
          <Check label="Free course" checked={!!c.is_free} onChange={(v) => set("is_free", v)} />
          <Check label="Published (visible in the app)" checked={!!c.is_published} onChange={(v) => set("is_published", v)} />
        </div>
        {act.error && <p className="error">{act.error}</p>}
        <div className="actions">
          <button className="btn" disabled={act.busy}>{act.busy ? "Saving…" : "Save course"}</button>
          <button type="button" className="btn ghost" onClick={onClose}>Cancel</button>
          {c.id && <button type="button" className="btn danger" style={{ marginLeft: "auto" }} onClick={remove} disabled={act.busy}>Delete course</button>}
        </div>
      </form>
    </Modal>
  );
}
