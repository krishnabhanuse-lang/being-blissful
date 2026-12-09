# Supabase configuration guide

## 1. Create the project
1. Sign in at supabase.com → **New project**. Pick region **Mumbai (ap-south-1)** for Indian students.
2. Save the database password somewhere safe.
3. **Project Settings → API**: copy the *Project URL* and *anon public key* (these go into the app). The *service_role* key is secret: it never goes into the app or the browser.

## 2. Apply the database
Install the Supabase CLI, then from the repository root:
```bash
supabase login
supabase link --project-ref <your-project-ref>
supabase db push            # applies supabase/migrations/*.sql in order
psql "<connection string>" -f supabase/seed/seed.sql   # optional demo courses
```
Migrations:
| File | Contents |
|---|---|
| `..._schema.sql` | 19 required tables + `announcements`, `content_reports`, `user_blocks`, `device_tokens`; keys, constraints, indexes |
| `..._functions.sql` | access helpers, triggers, secure RPCs (payment approval, lesson playback, progress, messaging, workshop join, moderation) |
| `..._rls.sql` | Row Level Security on every table + column-level privileges |
| `..._storage.sql` | 5 storage buckets and their access policies |
| `..._realtime.sql` | Realtime for messages, notifications, feed |
| `..._saved_courses.sql` | Students' saved (bookmarked) courses |
| `..._admin_purchase_queue.sql` | Admin payment verification queue |

Do **not** run anything in `supabase/tests/` on a real project; it is a local test harness.

## 3. Login
The student app signs in with **email + one-time code** (see [RAZORPAY-AND-EMAIL-SETUP.md](RAZORPAY-AND-EMAIL-SETUP.md) step 2). Students can add a mobile number later in Settings.
Phone OTP below is optional (the admin panel can still use it).

### Optional: phone OTP login (+91)
**Authentication → Sign In / Providers → Phone**: enable it and choose an SMS provider.
- Built-in options: Twilio, Twilio Verify, MessageBird, Textlocal, Vonage.
- Indian providers such as MSG91 work through the **Send SMS Hook** (an Edge Function we can add).
- India requires **DLT registration** of your sender ID and OTP template with the provider before SMS is delivered.
- Set OTP expiry (e.g. 300 s) and the OTP length (6).
- For testing without SMS cost: **Phone → Test phone numbers**, e.g. `919999999999=123456`.

## 4. Make yourself the first admin
1. Sign in once from the app (this creates your profile).
2. In **SQL Editor** run:
```sql
insert into public.admin_users (user_id, role)
select id, 'super_admin' from public.profiles where phone = '+91XXXXXXXXXX';
```
Further admins can then be added from the admin panel.

## 5. Security model (what is enforced on the server)
- The app is login-only; signed-out (anon) requests see nothing.
- Students cannot read Vimeo IDs, workshop meeting links, or other students' phone/email at all. Videos are returned by `get_lesson_playback()` only after an enrollment check; meeting links by `get_workshop_join()` only to authorized students inside the join window (attendance is recorded).
- Students cannot enroll themselves or approve payments; prices always come from the course row.
- Payment proofs are visible only to the student and admins. Course PDFs only to enrolled students.
- Blocked students cannot post, comment or message; user-to-user blocks stop direct messages.

## 6. Verify locally (optional, for developers)
The test suite applies every migration to plain PostgreSQL 16 and checks 55 security rules:
```bash
supabase/tests/run.sh "-h localhost -U postgres"
```
