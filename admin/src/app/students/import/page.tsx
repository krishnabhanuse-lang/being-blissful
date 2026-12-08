"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { listCourses } from "@/lib/courses";
import { downloadCsv, parseCsv, when } from "@/lib/format";
import { toIndianE164 } from "@/lib/phone";
import { Loading, PageHeader, Pill, useAction } from "@/components/ui";

type Parsed = { phone: string; full_name: string; email: string; courses: string[]; problem?: string };
type Result = { row_no: number; phone: string; outcome: string; detail: string };
type Invite = { phone: string; full_name: string; email: string | null; course_ids: string[]; claimed_at: string | null; created_at: string };

const TEMPLATE = [["name", "phone", "email", "courses"], ["Asha Sharma", "9876543210", "asha@example.com", "law-of-attraction;money-mindset"]];

export default function ImportPage() {
  const [rows, setRows] = useState<Parsed[] | null>(null);
  const [results, setResults] = useState<Result[] | null>(null);
  const act = useAction();
  const { data, reload, error, loading } = useLoad(async () => {
    const [courses, invites] = await Promise.all([listCourses(),
      must<Invite[]>(supabase().from("student_invites").select("*").order("created_at", { ascending: false }).limit(200))]);
    return { courses, invites };
  }, []);

  async function readFile(file: File | undefined) {
    if (!file) return;
    setResults(null);
    const table = parseCsv(await file.text());
    if (table.length < 2) return act.setError("The file has no data rows");
    const head = table[0].map((h) => h.trim().toLowerCase());
    const col = (...names: string[]) => head.findIndex((h) => names.includes(h));
    const iName = col("name", "full_name", "full name"), iPhone = col("phone", "mobile", "mobile number", "phone number"),
      iEmail = col("email", "e-mail"), iCourses = col("courses", "course", "course slugs");
    if (iPhone < 0) return act.setError('The first row must have a "phone" column');
    act.setError(null);
    setRows(table.slice(1).map((r) => {
      const phone = (r[iPhone] ?? "").trim();
      return {
        phone, full_name: iName >= 0 ? (r[iName] ?? "").trim() : "", email: iEmail >= 0 ? (r[iEmail] ?? "").trim() : "",
        courses: iCourses >= 0 ? (r[iCourses] ?? "").split(/[;|]/).map((s) => s.trim().toLowerCase()).filter(Boolean) : [],
        problem: toIndianE164(phone) ? undefined : "Invalid mobile number",
      };
    }));
  }

  const run = () => act.run(async () => {
    const res = await must<Result[]>(supabase().rpc("admin_import_students", { p_rows: rows }));
    setResults(res); setRows(null); reload();
  });

  const slugs = new Set(data?.courses.map((c) => c.slug));
  const title = (id: string) => data?.courses.find((c) => c.id === id)?.title ?? "?";

  return (
    <>
      <PageHeader title="CSV student import" sub="Add many students at once and give them course access">
        <button className="btn ghost small" onClick={() => downloadCsv("students-template.csv", TEMPLATE)}>Download template</button>
      </PageHeader>
      <div className="card" style={{ marginBottom: 20 }}>
        <p>Columns: <code>name</code>, <code>phone</code> (10-digit Indian mobile), <code>email</code>, and <code>courses</code> (course slugs separated by <code>;</code>).</p>
        <p className="muted">Students who already have an account are enrolled straight away. Everyone else gets an invite: when they sign up with that number,
          their name and email are filled in and the courses unlock automatically.</p>
        {data && <p className="muted">Course slugs: {data.courses.map((c) => <code key={c.id} style={{ marginRight: 8 }}>{c.slug}</code>)}</p>}
        <label className="btn small">Choose CSV file<input type="file" accept=".csv,text/csv" hidden onChange={(e) => readFile(e.target.files?.[0])} /></label>
        {act.error && <p className="error">{act.error}</p>}
      </div>

      {rows && (
        <section>
          <div className="toolbar">
            <strong>{rows.length} rows</strong>
            <span className="muted">{rows.filter((r) => r.problem).length} with problems will be skipped</span>
            <button className="btn small" onClick={run} disabled={act.busy}>{act.busy ? "Importing…" : "Import now"}</button>
            <button className="btn ghost small" onClick={() => setRows(null)}>Cancel</button>
          </div>
          <div className="table-wrap"><table>
            <thead><tr><th>#</th><th>Name</th><th>Phone</th><th>Email</th><th>Courses</th><th /></tr></thead>
            <tbody>{rows.slice(0, 300).map((r, i) => (
              <tr key={i}><td>{i + 1}</td><td>{r.full_name}</td><td>{r.phone}</td><td>{r.email}</td>
                <td>{r.courses.map((c) => <code key={c} style={{ marginRight: 6, color: slugs.has(c) ? undefined : "var(--error)" }}>{c}</code>)}</td>
                <td>{r.problem && <span className="error">{r.problem}</span>}</td></tr>
            ))}</tbody>
          </table></div>
        </section>
      )}

      {results && (
        <section>
          <h2>Import result</h2>
          <p>{results.filter((r) => r.outcome === "enrolled_existing").length} existing students enrolled ·{" "}
            {results.filter((r) => r.outcome === "invited").length} invited · {results.filter((r) => r.outcome === "error").length} errors</p>
          <div className="table-wrap"><table><tbody>{results.map((r) => (
            <tr key={r.row_no}><td>{r.row_no}</td><td>{r.phone}</td>
              <td><Pill tone={r.outcome === "error" ? "red" : r.outcome === "invited" ? "gold" : "green"}>{r.outcome.replace("_", " ")}</Pill></td><td>{r.detail}</td></tr>
          ))}</tbody></table></div>
        </section>
      )}

      <h2>Invites</h2>
      <Loading error={error} loading={loading} />
      {data && (data.invites.length === 0 ? <p className="muted">No invites yet.</p> : (
        <div className="table-wrap"><table>
          <thead><tr><th>Phone</th><th>Name</th><th>Courses</th><th>Invited</th><th>Status</th></tr></thead>
          <tbody>{data.invites.map((v) => (
            <tr key={v.phone}><td>{v.phone}</td><td>{v.full_name}</td><td>{v.course_ids.map(title).join(", ") || "—"}</td><td>{when(v.created_at)}</td>
              <td>{v.claimed_at ? <Pill tone="green">Joined {when(v.claimed_at)}</Pill> : <Pill tone="gold">Waiting</Pill>}</td></tr>
          ))}</tbody>
        </table></div>
      ))}
    </>
  );
}
