# Email login, Razorpay checkout and activity tracking: setup

Do these steps once, in this order. They take about 20 minutes.

## 1. Update the database
Supabase → **SQL Editor** → New query → paste all of `supabase/UPDATE_2026-12-09_email_cart_razorpay.sql` → **Run**.
It is safe to run twice. (New projects: `ALL_IN_ONE_SETUP.sql` already includes it.)

It adds: student settings, the cart, Razorpay orders, and the `activity_log` that the admin panel's **Student activity** page reads.

## 2. Turn on email login with a code
1. Supabase → **Authentication → Sign In / Providers → Email**: turn **Enable Email provider** on. Keep "Confirm email" on.
   Set **Email OTP length** to 6 (the app accepts 6 to 10 digits).
2. Supabase → **Authentication → Email Templates → Magic Link**: the email must contain the code.
   Replace the body with, for example:
   ```html
   <h2>Your BEING BLISSFUL™ login code</h2>
   <p>Enter this code in the app: <strong style="font-size:24px">{{ .Token }}</strong></p>
   <p>It expires in 1 hour. If you didn't ask for it, ignore this email.</p>
   ```
   Do the same in the **Confirm signup** template (first-time sign-ups get that one).
3. **Strongly recommended:** Supabase's built-in mailer only sends a few emails per hour. Go to
   **Authentication → Emails → SMTP Settings** and connect your own sender (Zoho Mail, Gmail Workspace,
   Brevo, Amazon SES, Resend…). Use a sender like `no-reply@beingblissful.co.in`.

## 3. Put the Razorpay keys in Supabase (never in the app, GitHub or chat)
Razorpay Dashboard → **Account & Settings → API Keys** gives a **Key ID** (`rzp_live_…` or `rzp_test_…`) and a **Key Secret**.
Start with **Test mode** keys, then switch to Live keys when testing is done.

Supabase → **Edge Functions → Secrets** (or Project Settings → Edge Functions) → add:

| Name | Value |
|---|---|
| `RAZORPAY_KEY_ID` | your Key ID |
| `RAZORPAY_KEY_SECRET` | your Key Secret |
| `RAZORPAY_WEBHOOK_SECRET` | any long random text you make up (used again in step 5) |

`SUPABASE_URL` and the service key are provided to Edge Functions automatically; do not add them.

## 4. Deploy the three Edge Functions
Supabase → **Edge Functions → Deploy a new function → Via Editor**. Create each one with exactly this name,
paste the matching file, and click **Deploy**:

| Function name | File | "Verify JWT" setting |
|---|---|---|
| `razorpay-create-order` | `supabase/functions/razorpay-create-order/index.ts` | ON |
| `razorpay-verify-payment` | `supabase/functions/razorpay-verify-payment/index.ts` | ON |
| `razorpay-webhook` | `supabase/functions/razorpay-webhook/index.ts` | **OFF** (Razorpay calls it) |

Each function also checks who is calling by itself, so if the app ever shows "Invalid JWT" when paying, you can turn
Verify JWT off for the first two as well without opening a hole.

Developers with the Supabase CLI can instead run `supabase functions deploy razorpay-create-order` (and the other two;
add `--no-verify-jwt` for the webhook).

## 5. Add the Razorpay webhook (safety net)
If a student's phone dies right after paying, the webhook still enrolls them.
Razorpay Dashboard → **Account & Settings → Webhooks → Add New Webhook**:
- URL: `https://ujyondouaelrvvtiensf.supabase.co/functions/v1/razorpay-webhook`
- Secret: the same text you used for `RAZORPAY_WEBHOOK_SECRET`
- Active events: `payment.captured`, `order.paid`, `payment.failed`

## 6. Test it
1. Install the connected APK (`being-blissful.apk` from GitHub Actions).
2. Sign up with your email, enter the code, fill in your name.
3. **Courses** → **Add to cart** on a paid, published course → cart icon → **Pay now**.
4. In test mode pay with UPI `success@razorpay`, or card `4111 1111 1111 1111`, any future date, any CVV.
5. You should see **Payment successful**, and the course opens. In the admin panel check **Online orders** and **Student activity**.

## How it stays secure
- The price is always read from the database on the server; the app only sends course ids.
- The payment is confirmed on the server by checking Razorpay's HMAC-SHA256 signature with the Key Secret
  (and again by the webhook). Only then does `complete_razorpay_order()` enroll the student. It is idempotent,
  so the app and the webhook can both report the same payment without double-enrolling.
- Students cannot write `payment_orders`, `activity_log` or enrollments directly (Row Level Security).
- Bank transfer (manual verification) still works as a fallback: course page → "Pay by bank transfer instead".

## What the admin panel tracks
**Student activity** (and each student's detail window) shows: sign-ups, logins and logouts, app opens, course and lesson
views, lessons started and completed, PDFs opened, searches, settings changes, cart adds and removals, checkout started,
cancelled or failed, online payments, bank-transfer submissions, enrollments, community posts and comments, and
workshop joins. Filter by type and export to CSV.
