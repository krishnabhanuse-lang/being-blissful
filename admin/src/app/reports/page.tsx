"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { when } from "@/lib/format";
import { Empty, Loading, PageHeader, Pill, useAction } from "@/components/ui";
import StudentDetail from "@/components/StudentDetail";

type Report = { id: string; created_at: string; status: string; target_type: "post" | "comment" | "message" | "user"; target_id: string;
  reason: string; reporter_name: string; target_author_id: string | null; target_author_name: string | null;
  target_preview: string | null; target_status: string | null; report_count: number };
const TABS = ["open", "actioned", "dismissed"] as const;

export default function ReportsPage() {
  const [tab, setTab] = useState<(typeof TABS)[number]>("open");
  const [student, setStudent] = useState<string | null>(null);
  const act = useAction();
  const { data, error, loading, reload } = useLoad(() => must<Report[]>(supabase().rpc("admin_list_reports", { p_status: tab })), [tab]);

  const removeContent = (r: Report) => act.run(async () => {
    if (!confirm(r.target_type === "user" ? "Block this user?" : `Remove this ${r.target_type}?`)) return;
    await must(supabase().rpc("admin_moderate", { p_target: r.target_type, p_target_id: r.target_id, p_status: r.target_type === "message" ? "hidden" : "removed" }));
    reload();
  });
  const blockAuthor = (r: Report) => act.run(async () => {
    if (!r.target_author_id || !confirm(`Block ${r.target_author_name}? They will not be able to post or message.`)) return;
    await must(supabase().rpc("admin_moderate", { p_target: "user", p_target_id: r.target_author_id, p_status: "hidden" }));
    reload();
  });
  const dismiss = (r: Report) => act.run(async () => {
    await must(supabase().rpc("admin_dismiss_report", { p_report_id: r.id }));
    reload();
  });

  return (
    <>
      <PageHeader title="Reports" sub="Content and users reported by students" />
      <div className="tabs">{TABS.map((t) => <button key={t} className={`tab ${tab === t ? "active" : ""}`} onClick={() => setTab(t)}>{t}</button>)}</div>
      {act.error && <p className="error">{act.error}</p>}
      <Loading error={error} loading={loading} />
      {data && data.length === 0 && <Empty>{tab === "open" ? "No open reports. All clear." : `No ${tab} reports.`}</Empty>}
      <div className="list">
        {data?.map((r) => (
          <div className="post" key={r.id}>
            <div className="tree-head">
              <Pill tone="gold">{r.target_type}</Pill>
              <span className="grow muted">Reported by {r.reporter_name || "a student"} · {when(r.created_at)}{r.report_count > 1 && ` · ${r.report_count} reports`}</span>
              {r.target_status && <Pill tone={["published", "active"].includes(r.target_status) ? "green" : "red"}>{r.target_status}</Pill>}
            </div>
            <p><strong>Reason:</strong> {r.reason}</p>
            <blockquote className="card" style={{ padding: 12, margin: "8px 0", whiteSpace: "pre-wrap" }}>
              {r.target_author_name && <><button className="link" onClick={() => setStudent(r.target_author_id!)}>{r.target_author_name}</button>: </>}
              {r.target_preview ?? <span className="muted">(content deleted)</span>}
            </blockquote>
            {r.status === "open" && (
              <div className="actions">
                <button className="btn danger small" onClick={() => removeContent(r)} disabled={act.busy}>{r.target_type === "user" ? "Block user" : `Remove ${r.target_type}`}</button>
                {r.target_type !== "user" && r.target_author_id && <button className="btn ghost small" onClick={() => blockAuthor(r)} disabled={act.busy}>Block author</button>}
                <button className="btn ghost small" onClick={() => dismiss(r)} disabled={act.busy}>Dismiss</button>
              </div>
            )}
          </div>
        ))}
      </div>
      {student && <StudentDetail userId={student} onClose={() => setStudent(null)} onChanged={reload} />}
    </>
  );
}
