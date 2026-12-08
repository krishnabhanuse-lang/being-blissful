# Architecture

## System overview
```
 Flutter app (Android) ──HTTPS──▶ Supabase
   │  supabase_flutter            ├─ Auth (phone OTP, +91)
   │  Riverpod + go_router        ├─ Postgres + Row Level Security (all access checks)
   │  WebView Vimeo player        ├─ Storage (avatars, post images, payment proofs, PDFs)
   │  FCM (firebase_messaging)    ├─ Realtime (messages, notifications)
   │                              └─ Edge Functions (secrets live here)
   │                                   ├─ lesson-playback   → checks enrollment, returns Vimeo embed only
   │                                   ├─ workshop-join     → checks access, returns meeting link
   │                                   ├─ send-push         → FCM HTTP v1
   │                                   └─ vimeo-sync        → admin: list/attach Vimeo videos
 Next.js admin ──HTTPS──▶ Supabase (admin JWT, admin_users check in RLS + server actions)
```

## Key decisions
- **Server-side security only.** Every table has RLS. Paid content (lesson video IDs, resource paths, workshop links) is never readable directly by students; it is returned by Edge Functions / `security definer` RPCs after an enrollment check.
- **Vimeo.** Videos stay in your Vimeo library. The API token stays in Edge Function secrets. Videos should be set to "Hide from Vimeo" + embed allowed only on your domain; the app loads the player with that domain as its base URL. No download links are ever requested or returned.
- **Payments.** `purchase_requests` has `provider` (`manual` now, `razorpay` later) and `provider_ref`. Approval creates an `enrollments` row via a single RPC, so Razorpay webhooks can later call the same RPC.
- **Admins.** `admin_users` table + `is_admin()` SQL function used inside RLS policies. Admin panel uses the normal user session, never the service-role key in the browser.
- **Notifications.** Rows in `notifications` are the source of truth (in-app list, Realtime); a DB webhook calls `send-push` to deliver FCM.

## Flutter app structure (feature-first clean architecture)
```
app/lib/
  main.dart                 bootstrap (Supabase init, Firebase later)
  app.dart                  MaterialApp.router + theme
  core/
    config/env.dart         --dart-define values
    theme/                  Midnight Gold colors, typography, theme
    router/                 go_router, auth redirect, 5-tab shell
    widgets/                reusable widgets (buttons, cards, empty/error states)
    errors/ utils/
  features/<feature>/
    data/                   Supabase data sources, DTOs, repository impls
    domain/                 entities, repository interfaces, use cases
    presentation/           screens, widgets, Riverpod providers
```
Features: auth, profile, home, courses, enrollment, community, messages, workshops, notifications, shell.

## Admin (Next.js, App Router, TypeScript)
`admin/app/(dashboard)/{students,courses,purchases,community,messages,workshops,notifications,announcements,reports}` — built in Step 2 (purchases only) and Step 4 (everything).

## Supabase
`supabase/migrations/` timestamped SQL, `supabase/functions/` Deno Edge Functions, `supabase/seed/` demo data. Applied with the Supabase CLI (`supabase db push`).
