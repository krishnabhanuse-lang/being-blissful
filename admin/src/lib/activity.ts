/** Labels for every event written to activity_log (by triggers or by the app). */
export const EVENT_LABELS: Record<string, string> = {
  signed_up: "Signed up",
  login: "Logged in",
  logout: "Logged out",
  app_open: "Opened the app",
  settings_changed: "Changed settings",
  search: "Searched",
  view_course: "Viewed course",
  view_lesson: "Opened lesson",
  open_resource: "Opened PDF",
  lesson_started: "Started lesson",
  lesson_completed: "Completed lesson",
  added_to_cart: "Added to cart",
  removed_from_cart: "Removed from cart",
  checkout_started: "Started checkout",
  checkout_cancelled: "Cancelled checkout",
  checkout_failed: "Checkout failed",
  payment_succeeded: "Paid online",
  payment_failed: "Payment failed",
  payment_submitted: "Submitted bank transfer",
  enrolled: "Enrolled",
  posted: "Posted in community",
  commented: "Commented",
  joined_workshop: "Joined workshop",
  vision_board_created: "Made a vision board",
  vision_board_downloaded: "Downloaded vision board",
  vision_board_deleted: "Deleted vision board",
};

export const eventLabel = (e: string) => EVENT_LABELS[e] ?? e.replace(/_/g, " ");

export const eventTone = (e: string): "gold" | "green" | "red" | "grey" =>
  ["payment_succeeded", "enrolled", "lesson_completed", "signed_up", "vision_board_created"].includes(e) ? "green"
  : ["payment_failed", "checkout_failed"].includes(e) ? "red"
  : ["added_to_cart", "checkout_started", "payment_submitted"].includes(e) ? "gold" : "grey";

export type Activity = { id: number; created_at: string; user_id: string; user_name: string | null; user_email: string | null;
  event: string; entity_type: string | null; entity_id: string | null; entity_title: string | null; meta: Record<string, unknown> | null };

/** Short human summary of the extra details stored with an event. */
export function metaText(a: Activity): string {
  const m = a.meta ?? {};
  const parts: string[] = [];
  if (typeof m.amount_inr === "number") parts.push(`₹${m.amount_inr}`);
  if (typeof m.query === "string") parts.push(`“${m.query}”`);
  if (typeof m.reason === "string") parts.push(m.reason);
  if (typeof m.source === "string") parts.push(`via ${m.source}`);
  if (typeof m.format === "string") parts.push(m.format);
  if (typeof m.payment_id === "string") parts.push(m.payment_id);
  return parts.join(" · ");
}
