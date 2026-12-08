/** Accepts a Vimeo URL or numeric id and returns { id, hash }.
 *  Handles vimeo.com/123, vimeo.com/123/abcdef (unlisted), player.vimeo.com/video/123?h=abcdef,
 *  vimeo.com/channels/x/123 and vimeo.com/manage/videos/123. */
export function parseVimeo(input: string): { id: string; hash: string | null } | null {
  const s = input.trim();
  if (/^\d+$/.test(s)) return { id: s, hash: null };
  let url: URL;
  try {
    url = new URL(s.startsWith("http") ? s : `https://${s}`);
  } catch {
    return null;
  }
  if (!/(^|\.)vimeo\.com$/.test(url.hostname)) return null;
  const parts = url.pathname.split("/").filter(Boolean);
  const idx = parts.findIndex((p) => /^\d+$/.test(p));
  if (idx < 0) return null;
  const next = parts[idx + 1];
  const hash = url.searchParams.get("h") ?? (next && /^[0-9a-f]{6,}$/i.test(next) ? next : null);
  return { id: parts[idx], hash };
}

export function vimeoEmbedUrl(id: string, hash?: string | null): string {
  const q = new URLSearchParams({ dnt: "1", title: "0", byline: "0", portrait: "0" });
  if (hash) q.set("h", hash);
  return `https://player.vimeo.com/video/${id}?${q}`;
}

/** Reads title/duration/thumbnail through Vimeo oEmbed. Works for videos whose embed privacy
 *  allows this admin site's domain. Returns null when Vimeo refuses. */
export async function vimeoDetails(id: string, hash?: string | null) {
  const target = `https://vimeo.com/${id}${hash ? `/${hash}` : ""}`;
  try {
    const r = await fetch(`https://vimeo.com/api/oembed.json?url=${encodeURIComponent(target)}`);
    if (!r.ok) return null;
    const j = await r.json();
    return { title: j.title as string, duration: j.duration as number, thumbnail: j.thumbnail_url as string };
  } catch {
    return null;
  }
}
