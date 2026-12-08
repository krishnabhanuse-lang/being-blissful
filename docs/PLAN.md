# BEING BLISSFUL™ — Delivery plan (draft, for your edits)

The 11 phases in the brief are grouped into 4 steps. Each step ends with something you can try.

## Step 1 — Foundation (Phases 1–2)
- Architecture, monorepo folder structure, Flutter skeleton with Midnight Gold theme and 5-tab navigation.
- Full Supabase schema (all 19 tables), indexes, constraints, Row Level Security, storage buckets, migrations.
- **You get:** source skeleton + SQL you can apply to a Supabase project.
- **Needs from you:** a Supabase project (free tier is fine to start).

## Step 2 — Student core, first test APK (Phases 3–6)
- +91 OTP login, registration (name, email, photo), session, logout.
- Home dashboard; course catalogue → modules → topics → lessons; Vimeo playback through a server check of enrollment; PDFs; progress and resume.
- Manual payment flow (price + UPI/bank instructions → reference + proof upload) with a minimal admin page to approve/reject, so the loop works end to end. Razorpay-ready design.
- **You get:** a test APK for a few students.
- **Needs from you:** SMS OTP provider (e.g. MSG91/Twilio), Vimeo access token, course list + prices, payment instructions, logo.

## Step 3 — Community, messaging, workshops, push (Phases 7–9)
- Community feed (posts, images, likes, comments, replies, reports, announcements).
- Private messaging with Supabase Realtime, read status, unread counts, block/report.
- Workshops with protected join links, attendance; Firebase push for all listed events.
- **Needs from you:** a Firebase project.

## Step 4 — Full admin dashboard and release (Phases 10–11)
- All 16 admin modules, CSV student import, assign/revoke access, progress reports.
- Tests on several screen sizes, signed AAB instructions, all configuration and deployment guides.
- **Needs from you:** Google Play Console account, hosting for admin (e.g. Vercel).
