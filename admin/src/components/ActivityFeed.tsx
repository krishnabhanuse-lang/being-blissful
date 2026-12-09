"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { downloadCsv, when } from "@/lib/format";
import { Activity, EVENT_LABELS, eventLabel, eventTone, metaText } from "@/lib/activity";
import { Empty, Loading, Pill } from "@/components/ui";

/** Activity timeline. With userId it shows one student; otherwise everyone, with a student link. */
export default function ActivityFeed({ userId, onStudent, compact }: {
  userId?: string; onStudent?: (id: string) => void; compact?: boolean;
}) {
  const [event, setEvent] = useState("");
  const [pages, setPages] = useState<Activity[][]>([]);
  const limit = compact ? 50 : 200;
  const first = useLoad(() => must<Activity[]>(supabase().rpc("admin_activity", {
    p_user_id: userId ?? null, p_event: event || null, p_limit: limit,
  })), [userId ?? null, event, limit]);
  const [more, setMore] = useState({ busy: false, error: "" });

  const rows = [...(first.data ?? []), ...pages.flat()];
  const changeEvent = (e: string) => { setPages([]); setEvent(e); };
  const loadMore = async () => {
    const last = rows[rows.length - 1];
    if (!last) return;
    setMore({ busy: true, error: "" });
    try {
      const next = await must<Activity[]>(supabase().rpc("admin_activity", {
        p_user_id: userId ?? null, p_event: event || null, p_limit: limit, p_before: last.created_at,
      }));
      setPages((p) => [...p, next]);
      setMore({ busy: false, error: next.length ? "" : "No older activity." });
    } catch (e) {
      setMore({ busy: false, error: String((e as Error).message ?? e) });
    }
  };
  const exportCsv = () => downloadCsv(`activity${userId ? "-student" : ""}.csv`, [
    ["Time (IST)", "Student", "Email", "Event", "Item", "Details"],
    ...rows.map((a) => [when(a.created_at), a.user_name, a.user_email, eventLabel(a.event), a.entity_title, metaText(a)]),
  ]);

  return (
    <>
      <div className="toolbar">
        <select value={event} onChange={(e) => changeEvent(e.target.value)} aria-label="Filter by event">
          <option value="">All activity</option>
          {Object.entries(EVENT_LABELS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
        </select>
        <button className="btn ghost small" onClick={() => { setPages([]); first.reload(); }}>Refresh</button>
        {rows.length > 0 && <button className="btn ghost small" onClick={exportCsv}>Export CSV</button>}
      </div>
      <Loading error={first.error} loading={first.loading} />
      {first.data && rows.length === 0 && <Empty>No activity recorded yet.</Empty>}
      {rows.length > 0 && (
        <div className="table-wrap"><table>
          <thead><tr><th>When</th>{!userId && <th>Student</th>}<th>Activity</th><th>Item</th>{!compact && <th>Details</th>}</tr></thead>
          <tbody>{rows.map((a) => (
            <tr key={a.id}>
              <td style={{ whiteSpace: "nowrap" }}>{when(a.created_at)}</td>
              {!userId && <td>{onStudent
                ? <button className="link" onClick={() => onStudent(a.user_id)}>{a.user_name || "(no name)"}</button>
                : a.user_name}<br /><span className="muted">{a.user_email}</span></td>}
              <td><Pill tone={eventTone(a.event)}>{eventLabel(a.event)}</Pill></td>
              <td>{a.entity_title ?? <span className="muted">—</span>}{compact && metaText(a) && <><br /><span className="muted">{metaText(a)}</span></>}</td>
              {!compact && <td className="muted">{metaText(a)}</td>}
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {rows.length >= limit && (
        <div className="actions"><button className="btn ghost small" onClick={loadMore} disabled={more.busy}>{more.busy ? "Loading…" : "Load older"}</button>
          {more.error && <span className="muted">{more.error}</span>}</div>
      )}
    </>
  );
}
