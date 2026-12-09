// BEING BLISSFUL™ — Razorpay webhook (backup path: unlocks courses even if the app closed mid-payment).
// Deploy with "Verify JWT" OFF. Secret: RAZORPAY_WEBHOOK_SECRET (the one you type when creating the webhook).
// Razorpay Dashboard → Settings → Webhooks → URL: https://<project>.supabase.co/functions/v1/razorpay-webhook
// Events: payment.captured, order.paid, payment.failed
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
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = Deno.env.get("RAZORPAY_WEBHOOK_SECRET");
  if (!secret) return new Response("Not configured", { status: 503 });

  const raw = await req.text();
  const signature = req.headers.get("x-razorpay-signature") ?? "";
  if (!safeEqual(await hmacHex(secret, raw), signature)) return new Response("Bad signature", { status: 400 });

  const event = JSON.parse(raw);
  const payment = event?.payload?.payment?.entity;
  const orderId: string | undefined = payment?.order_id ?? event?.payload?.order?.entity?.id;
  if (!orderId) return new Response("ignored");

  const admin = adminClient();
  if (event.event === "payment.captured" || event.event === "order.paid") {
    const { error } = await admin.rpc("complete_razorpay_order", { p_provider_order_id: orderId, p_payment_id: payment?.id ?? orderId });
    if (error && !/Unknown order/.test(error.message)) {
      console.error(error);
      return new Response("retry", { status: 500 }); // Razorpay retries
    }
  } else if (event.event === "payment.failed") {
    await admin.rpc("fail_razorpay_order", { p_provider_order_id: orderId, p_reason: payment?.error_description ?? "Payment failed" });
  }
  return new Response("ok");
});
