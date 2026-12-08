# Deploying the BEING BLISSFUL™ Admin panel to app.beingblissful.co.in

The admin panel is a **static website** (plain HTML/CSS/JS in `admin/out/`). It has no server of its own:
every action goes straight from the browser to Supabase, and the database decides what is allowed
(Row Level Security + `is_admin()`). Only numbers listed in `admin_users` can use it, and it holds no secret keys.

## 1. Update the database (once)

Supabase → **SQL Editor** → New query → paste **`supabase/UPDATE_2026-12-08_admin_panel.sql`** → Run.
(If you are setting up a new project, run `supabase/ALL_IN_ONE_SETUP.sql` instead. It already includes this.)

## 2. Make yourself an admin (once)

### Email login (no SMS needed)
1. Supabase → **Authentication → Users → Add user → Create new user**: enter your email and a strong password,
   and tick **Auto Confirm User**.
2. SQL Editor:
```sql
insert into public.admin_users (user_id, role)
select id, 'super_admin' from public.profiles where email = 'you@example.com';
```
3. On the admin site, choose **Email** and sign in.

### Or mobile OTP (needs an SMS provider, or a Supabase test number)

1. Sign in to the **app** once with your mobile number, so your account exists.
2. In the SQL Editor run, with your own number:

```sql
insert into public.admin_users (user_id, role)
select id, 'super_admin' from public.profiles where phone = '+91XXXXXXXXXX';
```

To add more staff later, repeat with `'admin'` (full access) or `'moderator'` as the role.

## 3. Upload the website

Use **`being-blissful-admin-site.zip`** (already built for your Supabase project). Pick the option that matches where
`beingblissful.co.in` is hosted.

### A. cPanel / Hostinger / GoDaddy / any Apache host (most common in India)
1. In the hosting panel, create the subdomain **app.beingblissful.co.in** (Domains → Subdomains). Note its folder,
   usually `public_html/app` or `domains/app.beingblissful.co.in/public_html`.
2. Open **File Manager** → go into that folder → **Upload** the zip → right-click → **Extract**.
   `index.html` must sit directly in the subdomain folder (not inside another folder).
3. Turn on **SSL** for the subdomain (cPanel → SSL/TLS Status → Run AutoSSL; Hostinger → SSL → Install free SSL).
4. Visit https://app.beingblissful.co.in. The `.htaccess` file in the zip forces HTTPS, blocks search engines, and adds
   security headers. In File Manager, turn on "Show hidden files" to see it.

### B. Netlify (free)
1. app.netlify.com → **Add new site → Deploy manually** → drag the *unzipped* folder in.
2. Site settings → **Domain management → Add domain** `app.beingblissful.co.in`.
3. At your domain registrar's DNS, add **CNAME** `app` → `<your-site>.netlify.app`. HTTPS is automatic.

### C. Vercel (free)
Import the GitHub repo, set **Root directory** = `admin`, then add the domain `app.beingblissful.co.in` under
Settings → Domains, and add the CNAME record it shows you (`cname.vercel-dns.com`).
Environment variables are not needed because `admin/.env.production` already holds the public URL and key.

## 4. Supabase settings to check
- **Authentication → Sign In / Providers → Phone**: enabled with your SMS provider (same as the app).
- **Authentication → URL Configuration → Site URL**: `https://app.beingblissful.co.in`.
  (Phone OTP needs no redirect URL, but this keeps emails and links correct.)

## 5. Vimeo
Your Vimeo videos should allow embedding on **app.beingblissful.co.in** (Vimeo → video → Privacy → Embed →
Specific domains). Then the lesson editor's **Preview** and **Get details** buttons work from the admin panel too.

## Rebuilding after changes
```bash
cd admin
npm install
npm run build          # writes admin/out/
cd out && zip -r ../being-blissful-admin-site.zip .
```
`admin/.env.production` holds `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (both public).
**Never** put the `sb_secret_…` / service-role key in the admin panel or the app.

## What is in the panel
| Module | Where |
|---|---|
| Dashboard overview | `/` |
| Student management (search, details, block, export) | `/students/` |
| CSV student import (invites auto-enroll on sign-up) | `/students/import/` |
| Student enrollment, assign / revoke access | `/enrollments/` and the student detail window |
| Course, module, topic, lesson management | `/courses/` → Curriculum |
| Vimeo integration (paste link → id + privacy hash, preview, duration) | Lesson editor |
| PDF resources | Lesson editor |
| Purchase requests & payment verification | `/purchases/` |
| Community management (hide/remove/pin, comments, post as academy) | `/community/` |
| Messages moderation | `/messages/` |
| Reports queue | `/reports/` |
| Workshop management, meeting links, attendance | `/workshops/` |
| Announcements | `/announcements/` |
| Notifications (all / course / one student) | `/notifications/` |
| Student progress reports + CSV | `/progress/` |

Phone push delivery for notifications is wired up in Phase 9 (Firebase). Until then they appear in the app's bell.
