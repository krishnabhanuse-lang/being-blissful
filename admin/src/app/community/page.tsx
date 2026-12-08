"use client";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { must, useLoad } from "@/lib/useLoad";
import { signedUrls } from "@/lib/signed";
import { when } from "@/lib/format";
import { Check, Empty, Loading, Modal, PageHeader, Pill, useAction } from "@/components/ui";

type Post = { id: string; author_id: string; body: string; image_paths: string[]; is_announcement: boolean; is_pinned: boolean;
  status: "published" | "hidden" | "removed"; like_count: number; comment_count: number; created_at: string;
  profiles: { full_name: string; avatar_url: string | null } | null };
type Comment = { id: string; parent_id: string | null; body: string; status: string; created_at: string; profiles: { full_name: string } | null };
const STATUSES = ["published", "hidden", "removed"] as const;

export default function CommunityPage() {
  const [status, setStatus] = useState<(typeof STATUSES)[number]>("published");
  const [composer, setComposer] = useState({ body: "", announce: true, pin: false });
  const [commentsFor, setCommentsFor] = useState<Post | null>(null);
  const [zoom, setZoom] = useState<string | null>(null);
  const act = useAction();
  const { data, error, loading, reload } = useLoad(async () => {
    const posts = await must<Post[]>(supabase().from("community_posts")
      .select("*, profiles!community_posts_author_id_fkey(full_name,avatar_url)")
      .eq("status", status).order("is_pinned", { ascending: false }).order("created_at", { ascending: false }).limit(100));
    const urls = await signedUrls("community-images", posts.flatMap((p) => p.image_paths));
    return { posts, urls };
  }, [status]);

  const moderate = (p: Post, to: Post["status"]) => act.run(async () => {
    if (to === "removed" && !confirm("Remove this post? The author will no longer see it either.")) return;
    await must(supabase().rpc("admin_moderate", { p_target: "post", p_target_id: p.id, p_status: to }));
    reload();
  });
  const flag = (p: Post, patch: Partial<Post>) => act.run(async () => {
    await must(supabase().from("community_posts").update(patch).eq("id", p.id));
    reload();
  });
  const publish = () => act.run(async () => {
    if (!composer.body.trim()) throw new Error("Write something first");
    await must(supabase().from("community_posts").insert({ body: composer.body.trim(), is_announcement: composer.announce, is_pinned: composer.pin }));
    setComposer({ body: "", announce: true, pin: false });
    if (status === "published") reload(); else setStatus("published");
  });

  return (
    <>
      <PageHeader title="Community" sub="Moderate the student feed and post as the academy" />
      <div className="card" style={{ marginBottom: 20 }}>
        <textarea placeholder="Share an update with the community…" value={composer.body} onChange={(e) => setComposer({ ...composer, body: e.target.value })} />
        <div className="toolbar" style={{ marginTop: 10, marginBottom: 0 }}>
          <Check label="Mark as announcement" checked={composer.announce} onChange={(v) => setComposer({ ...composer, announce: v })} />
          <Check label="Pin to top" checked={composer.pin} onChange={(v) => setComposer({ ...composer, pin: v })} />
          <button className="btn small" style={{ marginLeft: "auto" }} onClick={publish} disabled={act.busy}>Post</button>
        </div>
      </div>
      <div className="tabs">
        {STATUSES.map((s) => <button key={s} className={`tab ${status === s ? "active" : ""}`} onClick={() => setStatus(s)}>{s}</button>)}
      </div>
      {act.error && <p className="error">{act.error}</p>}
      <Loading error={error} loading={loading} />
      {data && data.posts.length === 0 && <Empty>No {status} posts.</Empty>}
      <div className="list">
        {data?.posts.map((p) => (
          <div className="post" key={p.id}>
            <div className="tree-head">
              <strong className="grow">{p.profiles?.full_name || "Student"} <span className="muted">· {when(p.created_at)}</span></strong>
              {p.is_pinned && <Pill tone="gold">Pinned</Pill>}
              {p.is_announcement && <Pill tone="gold">Announcement</Pill>}
            </div>
            <p style={{ whiteSpace: "pre-wrap" }}>{p.body}</p>
            {p.image_paths.length > 0 && (
              <div className="post-images">
                {p.image_paths.map((path) => data.urls[path] && <img key={path} src={data.urls[path]} alt="" onClick={() => setZoom(data.urls[path])} />)}
              </div>
            )}
            <div className="toolbar" style={{ marginTop: 10, marginBottom: 0 }}>
              <span className="muted">♥ {p.like_count} · </span>
              <button className="link" onClick={() => setCommentsFor(p)}>{p.comment_count} comments</button>
              <span className="grow" />
              <button className="btn ghost small" onClick={() => flag(p, { is_pinned: !p.is_pinned })}>{p.is_pinned ? "Unpin" : "Pin"}</button>
              <button className="btn ghost small" onClick={() => flag(p, { is_announcement: !p.is_announcement })}>{p.is_announcement ? "Not announcement" : "Announcement"}</button>
              {p.status !== "published" && <button className="btn ghost small" onClick={() => moderate(p, "published")}>Restore</button>}
              {p.status === "published" && <button className="btn ghost small" onClick={() => moderate(p, "hidden")}>Hide</button>}
              {p.status !== "removed" && <button className="btn danger small" onClick={() => moderate(p, "removed")}>Remove</button>}
            </div>
          </div>
        ))}
      </div>
      {commentsFor && <Comments post={commentsFor} onClose={() => { setCommentsFor(null); reload(); }} />}
      {zoom && <div className="modal" onClick={() => setZoom(null)}><img src={zoom} alt="" /></div>}
    </>
  );
}

function Comments({ post, onClose }: { post: Post; onClose: () => void }) {
  const act = useAction();
  const { data, error, loading, reload } = useLoad(() => must<Comment[]>(supabase().from("post_comments")
    .select("id,parent_id,body,status,created_at,profiles!post_comments_author_id_fkey(full_name)").eq("post_id", post.id).order("created_at")), [post.id]);
  const moderate = (c: Comment, to: string) => act.run(async () => {
    await must(supabase().rpc("admin_moderate", { p_target: "comment", p_target_id: c.id, p_status: to }));
    reload();
  });
  const roots = data?.filter((c) => !c.parent_id) ?? [];
  const row = (c: Comment, reply = false) => (
    <div key={c.id} className="lesson" style={reply ? { marginLeft: 28 } : undefined}>
      <div className="grow">
        <strong>{c.profiles?.full_name || "Student"}</strong> <span className="muted">{when(c.created_at)}</span>
        <div style={{ whiteSpace: "pre-wrap" }}>{c.body}</div>
      </div>
      {c.status !== "published" && <Pill tone="red">{c.status}</Pill>}
      {c.status === "published"
        ? <button className="icon-btn" onClick={() => moderate(c, "removed")}>Remove</button>
        : <button className="icon-btn" onClick={() => moderate(c, "published")}>Restore</button>}
    </div>
  );
  return (
    <Modal title="Comments" onClose={onClose} wide>
      <p className="muted" style={{ whiteSpace: "pre-wrap" }}>{post.body.slice(0, 300)}</p>
      <Loading error={error ?? act.error} loading={loading} />
      {data && data.length === 0 && <p className="muted">No comments.</p>}
      {roots.map((c) => [row(c), ...(data ?? []).filter((r) => r.parent_id === c.id).map((r) => row(r, true))])}
    </Modal>
  );
}
