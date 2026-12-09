// BEING BLISSFUL™ — create a Razorpay order for the signed-in student's selected courses.
// Deploy with "Verify JWT" ON. Secrets: RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET.
// SUPABASE_URL and the service key are provided by Supabase automatically.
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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const keyId = Deno.env.get("RAZORPAY_KEY_ID");
    const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
    if (!keyId || !keySecret) return json({ error: "Online payment is not configured yet." }, 503);

    const userId = await callerId(req);
    if (!userId) return json({ error: "Please sign in again." }, 401);
    const user = { id: userId };

    const body = await req.json().catch(() => ({}));
    const courseIds: unknown = body?.course_ids;
    const uuid = /^[0-9a-f-]{36}$/i;
    if (!Array.isArray(courseIds) || courseIds.length === 0 || courseIds.length > 50 ||
        !courseIds.every((c) => typeof c === "string" && uuid.test(c))) {
      return json({ error: "Choose at least one course." }, 400);
    }

    // Price is computed in the database from the courses table, never from the app.
    const admin = adminClient();
    const { data: prepared, error: prepError } = await admin.rpc("prepare_razorpay_order", {
      p_user_id: user.id, p_course_ids: courseIds,
    });
    if (prepError) return json({ error: prepError.message }, 400);
    const order = prepared[0] as { order_id: string; amount_paise: number; course_titles: string[] };

    const rp = await fetch("https://api.razorpay.com/v1/orders", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Basic " + btoa(`${keyId}:${keySecret}`) },
      body: JSON.stringify({
        amount: order.amount_paise,
        currency: "INR",
        receipt: order.order_id.replace(/-/g, "").slice(0, 40),
        notes: { user_id: user.id, internal_order_id: order.order_id },
      }),
    });
    const rpBody = await rp.json();
    if (!rp.ok) {
      console.error("Razorpay order error", rpBody);
      return json({ error: rpBody?.error?.description ?? "Could not start payment." }, 502);
    }
    await admin.rpc("attach_razorpay_order", { p_order_id: order.order_id, p_provider_order_id: rpBody.id });

    const { data: profile } = await admin.from("profiles").select("full_name, email, phone").eq("id", user.id).single();
    return json({
      key_id: keyId, // public key, safe to send to the app
      razorpay_order_id: rpBody.id,
      amount_paise: order.amount_paise,
      currency: "INR",
      description: order.course_titles.join(", ").slice(0, 250),
      name: profile?.full_name ?? "",
      email: profile?.email ?? "",
      contact: profile?.phone ?? "",
    });
  } catch (e) {
    console.error(e);
    return json({ error: "Something went wrong. Please try again." }, 500);
  }
});
