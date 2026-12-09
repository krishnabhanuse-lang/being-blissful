// BEING BLISSFUL™ — verify Razorpay Checkout's signature, then enroll the student.
// Deploy with "Verify JWT" ON. Secret: RAZORPAY_KEY_SECRET.
import { createClient } from "npm:@supabase/supabase-js@2";

// Service key: legacy name, or the new secret-keys JSON that Supabase also injects.
function serviceKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    return keys.default ?? Object.values(keys)[0] as string;
  } catch {
    throw new Error("No service key available");
  }
}
const adminClient = () => createClient(Deno.env.get("SUPABASE_URL")!, serviceKey(), { auth: { persistSession: false } });
async function callerId(req: Request): Promise<string | null> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return null;
  const { data } = await adminClient().auth.getUser(token);
  return data.user?.id ?? null;
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function hmacHex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const secret = Deno.env.get("RAZORPAY_KEY_SECRET");
    if (!secret) return json({ error: "Online payment is not configured yet." }, 503);

    const userId = await callerId(req);
    if (!userId) return json({ error: "Please sign in again." }, 401);

    const { razorpay_order_id, razorpay_payment_id, razorpay_signature } = await req.json().catch(() => ({}));
    if (![razorpay_order_id, razorpay_payment_id, razorpay_signature].every((v) => typeof v === "string" && v.length < 200)) {
      return json({ error: "Missing payment details." }, 400);
    }
    const expected = await hmacHex(secret, `${razorpay_order_id}|${razorpay_payment_id}`);
    if (!safeEqual(expected, razorpay_signature)) return json({ error: "Payment could not be verified." }, 400);

    const admin = adminClient();
    const { data: order } = await admin.from("payment_orders").select("user_id").eq("provider_order_id", razorpay_order_id).single();
    if (!order || order.user_id !== userId) return json({ error: "This payment belongs to another account." }, 403);

    const { data, error } = await admin.rpc("complete_razorpay_order", {
      p_provider_order_id: razorpay_order_id, p_payment_id: razorpay_payment_id,
    });
    if (error) return json({ error: error.message }, 400);
    return json(data);
  } catch (e) {
    console.error(e);
    return json({ error: "Something went wrong. If money was deducted, your access will unlock automatically within minutes." }, 500);
  }
});
