"use client";
import { supabase } from "./supabase";

/** Signed URLs for private bucket objects (paths that fail are left out). */
export async function signedUrls(bucket: string, paths: string[], seconds = 600): Promise<Record<string, string>> {
  if (!paths.length) return {};
  const { data } = await supabase().storage.from(bucket).createSignedUrls(paths, seconds);
  const out: Record<string, string> = {};
  for (const d of data ?? []) if (d.path && d.signedUrl) out[d.path] = d.signedUrl;
  return out;
}
