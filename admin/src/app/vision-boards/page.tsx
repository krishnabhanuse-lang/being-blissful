"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { Check, Field, Loading, PageHeader, Pill, useAction } from "@/components/ui";

type Overview = { paid_mode: boolean; course_id: string | null; free_boards: number; charging: boolean;
  boards: number; students: number; boards_7d: number; downloads: number };
type Course = { id: string; title: string; price_inr: number; is_free: boolean; is_published: boolean };

export default function VisionBoardsPage() {
  const { data, error, loading, reload } = useLoad(async () => {
    const [overview, courses] = await Promise.all([
      must<Overview>(supabase().rpc("admin_vision_board_overview")),
      must<Course[]>(supabase().from("courses").select("id,title,price_inr,is_free,is_published").order("title")),
    ]);
    return { overview, courses };
  }, []);
  return (
    <>
      <PageHeader title="Vision Board Maker" sub="Choose whether students use it free or buy the full version. Boards are private, so only totals are shown." />
      <Loading error={error} loading={loading} />
      {data && (
        <>
          <div className="stats">
            {([["Boards made", data.overview.boards], ["Students with a board", data.overview.students],
               ["Made in the last 7 days", data.overview.boards_7d], ["Downloads", data.overview.downloads]] as [string, number][])
              .map(([label, n]) => <div className="stat" key={label}><b>{n}</b><span>{label}</span></div>)}
          </div>
          <Settings key={JSON.stringify(data.overview)} overview={data.overview} courses={data.courses} onSaved={reload} />
        </>
      )}
    </>
  );
}

function Settings({ overview, courses, onSaved }: { overview: Overview; courses: Course[]; onSaved: () => void }) {
  const [paid, setPaid] = useState(overview.paid_mode);
  const [course, setCourse] = useState(overview.course_id ?? "");
  const [free, setFree] = useState(overview.free_boards);
  const act = useAction();
  const sellable = courses.filter((c) => c.is_published && !c.is_free && c.price_inr > 0);
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    act.run(async () => {
      if (paid && !course) throw new Error("Choose the course that unlocks the full version");
      await must(supabase().rpc("admin_set_vision_board_access", { p_paid: paid, p_course_id: course || null, p_free_boards: free }));
      onSaved();
    });
  };
  return (
    <form className="card form" onSubmit={save}>
      <h2>Free or paid {overview.charging ? <Pill tone="gold">Paid</Pill> : <Pill tone="green">Free for everyone</Pill>}</h2>
      {overview.paid_mode && !overview.charging && (
        <p className="warn">Paid is switched on, but its course is missing, unpublished or free, so everyone has full access right now.</p>
      )}
      <Check label="Sell the full version" checked={paid} onChange={setPaid} />
      {paid && (
        <>
          <Field label="Course that unlocks it" hint="Create a course called, for example, “Vision Board Maker” and set its price. Students who own it get the full version.">
            <select value={course} onChange={(e) => setCourse(e.target.value)}>
              <option value="">Choose a published, paid course</option>
              {sellable.map((c) => <option key={c.id} value={c.id}>{c.title} (₹{c.price_inr})</option>)}
            </select>
          </Field>
          <Field label="Boards on the free plan" hint="Free students can make and view these. Downloads need the full version.">
            <input type="number" min={0} max={20} value={free} onChange={(e) => setFree(Number(e.target.value))} />
          </Field>
        </>
      )}
      {act.error && <p className="error">{act.error}</p>}
      <div className="actions"><button className="btn" disabled={act.busy}>{act.busy ? "Saving…" : "Save"}</button></div>
    </form>
  );
}
