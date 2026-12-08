"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { signedUrls } from "@/lib/signed";
import { when } from "@/lib/format";
import { Empty, Loading, PageHeader, Pill, useAction } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Msg = { id: string; created_at: string; conversation_id: string; conversation_type: string; sender_id: string; sender_name: string;
  body: string | null; image_path: string | null; status: string; report_count: number };

export default function MessagesPage() {
  const [query, setQuery] = useState("");
  const [search, setSearch] = useState("");
  const [reportedOnly, setReportedOnly] = useState(false);
  const [student, setStudent] = useState<string | null>(null);
  const act = useAction();
  const { data, error, loading, reload } = useLoad(async () => {
    const msgs = await must<Msg[]>(supabase().rpc("admin_recent_messages", { p_search: search || null, p_limit: 300 }));
    const urls = await signedUrls("message-attachments", msgs.flatMap((m) => (m.image_path ? [m.image_path] : [])));
    return { msgs, urls };
  }, [search]);
  const rows = data?.msgs.filter((m) => !reportedOnly || m.report_count > 0) ?? [];

  const moderate = (m: Msg, to: string) => act.run(async () => {
    await must(supabase().rpc("admin_moderate", { p_target: "message", p_target_id: m.id, p_status: to }));
    reload();
  });

  return (
    <>
      <PageHeader title="Messages moderation" sub="Recent private messages across the app. Hidden messages disappear for the other person." />
      <form className="toolbar" onSubmit={(e) => { e.preventDefault(); setSearch(query.trim()); }}>
        <input className="search" placeholder="Search text or sender" value={query} onChange={(e) => setQuery(e.target.value)} />
        <button className="btn ghost small">Search</button>
        <button type="button" className={`tab ${reportedOnly ? "active" : ""}`} onClick={() => setReportedOnly(!reportedOnly)}>Reported only</button>
      </form>
      {act.error && <p className="error">{act.error}</p>}
      <Loading error={error} loading={loading} />
      {data && rows.length === 0 && <Empty>No messages.</Empty>}
      {rows.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>When</th><th>From</th><th>Message</th><th>Chat</th><th>Status</th><th /></tr></thead>
          <tbody>{rows.map((m) => (
            <tr key={m.id}>
              <td>{when(m.created_at)}</td>
              <td><button className="link" onClick={() => setStudent(m.sender_id)}>{m.sender_name || "Student"}</button></td>
              <td style={{ maxWidth: 420, whiteSpace: "pre-wrap" }}>
                {m.body}
                {m.image_path && data!.urls[m.image_path] && <div><a href={data!.urls[m.image_path]} target="_blank" rel="noreferrer">View image</a></div>}
              </td>
              <td><Pill>{m.conversation_type.replace("_", " ")}</Pill></td>
              <td>{m.status !== "published" ? <Pill tone="red">{m.status}</Pill> : <Pill tone="green">visible</Pill>}
                {m.report_count > 0 && <> <Pill tone="gold">{m.report_count} report(s)</Pill></>}</td>
              <td>{m.status === "published"
                ? <button className="btn danger small" onClick={() => moderate(m, "hidden")}>Hide</button>
                : <button className="btn ghost small" onClick={() => moderate(m, "published")}>Restore</button>}</td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {student && <StudentDetail userId={student} onClose={() => setStudent(null)} />}
    </>
  );
}
