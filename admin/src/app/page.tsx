"use client";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { formatInr } from "@/lib/phone";
import { when } from "@/lib/format";
import { Loading, PageHeader, Pill } from "@/components/ui";

type Stats = Record<string, number>;
type Pending = { id: string; student_name: string; course_title: string; amount_inr: number; created_at: string };
type Workshop = { id: string; title: string; starts_at: string };

export default function Dashboard() {
  const { data, error, loading } = useLoad(async () => {
    const db = supabase();
    const [stats, pending, workshops] = await Promise.all([
      must<Stats>(db.rpc("admin_dashboard_stats")),
      must<Pending[]>(db.rpc("admin_purchase_requests", { p_status: "pending", p_limit: 5 })),
      must<Workshop[]>(db.from("workshops").select("id,title,starts_at").gte("starts_at", new Date().toISOString())
        .order("starts_at").limit(5)),
    ]);
    return { stats, pending, workshops };
  }, []);

  const s = data?.stats;
  const cards: [string, string, string, boolean?][] = s ? [
    ["Students", String(s.students), "/students/"],
    ["New this week", String(s.new_students_7d), "/students/"],
    ["Active in last 24h", String(s.active_today ?? 0), "/activity/"],
    ["Active enrollments", String(s.active_enrollments), "/enrollments/"],
    ["Online orders (30 days)", String(s.online_orders_30d ?? 0), "/orders/"],
    ["Students with items in cart", String(s.carts_open ?? 0), "/activity/"],
    ["Bank transfers to verify", String(s.pending_payments), "/purchases/", s.pending_payments > 0],
    ["Revenue (30 days)", formatInr(s.revenue_30d), "/purchases/"],
    ["Published courses", String(s.published_courses), "/courses/"],
    ["Lessons", String(s.lessons), "/courses/"],
    ["Lessons completed (7 days)", String(s.lessons_completed_7d ?? 0), "/progress/"],
    ["Open reports", String(s.open_reports), "/reports/", s.open_reports > 0],
    ["Upcoming workshops", String(s.upcoming_workshops), "/workshops/"],
    ["Posts (7 days)", String(s.posts_7d), "/community/"],
    ["Messages (7 days)", String(s.messages_7d), "/messages/"],
    ["Invites not yet joined", String(s.pending_invites), "/students/import/"],
  ] : [];

  return (
    <>
      <PageHeader title="Dashboard" sub="Your academy at a glance" />
      <Loading error={error} loading={loading} />
      <div className="stats">
        {cards.map(([label, value, href, alert]) => (
          <Link key={label} href={href} className={`stat ${alert ? "alert" : ""}`}>
            <b>{value}</b>
            <span className="muted">{label}</span>
          </Link>
        ))}
      </div>
      {data && (
        <div className="grid2">
          <section>
            <h2>Waiting for payment verification</h2>
            {data.pending.length === 0 ? <p className="muted">Nothing waiting. 🎉</p> : (
              <table>
                <tbody>
                  {data.pending.map((p) => (
                    <tr key={p.id}>
                      <td>{p.student_name || "—"}<br /><span className="muted">{p.course_title}</span></td>
                      <td>{formatInr(p.amount_inr)}<br /><span className="muted">{when(p.created_at)}</span></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
            <p><Link href="/purchases/">Open payment queue →</Link></p>
          </section>
          <section>
            <h2>Upcoming workshops</h2>
            {data.workshops.length === 0 ? <p className="muted">No workshops scheduled.</p> : (
              <table>
                <tbody>
                  {data.workshops.map((w) => (
                    <tr key={w.id}><td>{w.title}</td><td><Pill tone="gold">{when(w.starts_at)}</Pill></td></tr>
                  ))}
                </tbody>
              </table>
            )}
            <p><Link href="/workshops/">Manage workshops →</Link></p>
          </section>
        </div>
      )}
    </>
  );
}
