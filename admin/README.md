# BEING BLISSFUL™ Admin (Next.js)

Current scope (Phase 6): admin sign-in with +91 OTP and the **payment verification** queue
(view proof, approve → student is enrolled and notified, reject with a reason).
The full dashboard (students, courses, community, workshops, reports…) arrives in Phase 10.

```bash
cp .env.example .env.local   # fill in your Supabase URL and publishable key
npm install
npm run dev                  # http://localhost:3000
```
Only users listed in `admin_users` can use it. All checks run in the database (RLS + `is_admin()`),
so the browser never holds a service key.
