"use client";
import { useState } from "react";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { day, downloadCsv } from "@/lib/format";
import { Empty, Loading, PageHeader, Pill } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Student = { id: string; full_name: string; phone: string | null; email: string | null; avatar_url: string | null;
  is_blocked: boolean; created_at: string; active_enrollments: number; total_count: number };
const PAGE = 50;

export default function StudentsPage() {
  const [query, setQuery] = useState("");
  const [search, setSearch] = useState("");
  const [page, setPage] = useState(0);
  const [open, setOpen] = useState<string | null>(null);
  const { data, error, loading, reload } = useLoad(
    () => must<Student[]>(supabase().rpc("admin_list_students", { p_search: search || null, p_limit: PAGE, p_offset: page * PAGE })),
    [search, page]);
  const total = data?.[0]?.total_count ?? 0;

  async function exportAll() {
    const rows = await must<Student[]>(supabase().rpc("admin_list_students", { p_search: search || null, p_limit: 500, p_offset: 0 }));
    downloadCsv("students.csv", [["name", "phone", "email", "joined", "active_courses", "blocked"],
      ...rows.map((r) => [r.full_name, r.phone, r.email, r.created_at, r.active_enrollments, r.is_blocked ? "yes" : "no"])]);
  }

  return (
    <>
      <PageHeader title="Students" sub={`${total} student${total === 1 ? "" : "s"}${search ? " matching" : ""}`}>
        <button className="btn ghost small" onClick={exportAll}>Export CSV</button>
        <Link href="/students/import/" className="btn small">Import CSV</Link>
      </PageHeader>
      <form className="toolbar" onSubmit={(e) => { e.preventDefault(); setPage(0); setSearch(query.trim()); }}>
        <input className="search" placeholder="Search name, phone or email" value={query} onChange={(e) => setQuery(e.target.value)} />
        <button className="btn ghost small">Search</button>
        {search && <button type="button" className="link" onClick={() => { setQuery(""); setSearch(""); setPage(0); }}>Clear</button>}
      </form>
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <Empty>No students found.</Empty>}
      {data && data.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>Name</th><th>Phone</th><th>Email</th><th>Courses</th><th>Joined</th><th>Status</th></tr></thead>
          <tbody>
            {data.map((s) => (
              <tr key={s.id} onClick={() => setOpen(s.id)} style={{ cursor: "pointer" }}>
                <td><button className="link">{s.full_name || "(not registered yet)"}</button></td>
                <td>{s.phone ?? "—"}</td>
                <td>{s.email ?? "—"}</td>
                <td>{s.active_enrollments}</td>
                <td>{day(s.created_at)}</td>
                <td>{s.is_blocked ? <Pill tone="red">Blocked</Pill> : <Pill tone="green">Active</Pill>}</td>
              </tr>
            ))}
          </tbody>
        </table></div>
      )}
      {total > PAGE && (
        <div className="toolbar" style={{ marginTop: 16 }}>
          <button className="btn ghost small" disabled={page === 0} onClick={() => setPage(page - 1)}>← Previous</button>
          <span className="muted">Page {page + 1} of {Math.ceil(total / PAGE)}</span>
          <button className="btn ghost small" disabled={(page + 1) * PAGE >= total} onClick={() => setPage(page + 1)}>Next →</button>
        </div>
      )}
      {open && <StudentDetail userId={open} onClose={() => setOpen(null)} onChanged={reload} />}
    </>
  );
}
