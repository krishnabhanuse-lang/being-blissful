# BEING BLISSFUL™ Admin (Next.js, static export)

Full admin panel: dashboard, students + CSV import, enrollments, courses → modules → topics → lessons (Vimeo),
PDF resources, payment verification, community / messages / reports moderation, workshops + attendance,
announcements, notifications and progress reports.

```bash
npm install
npm run dev      # http://localhost:3000 (uses .env.production or .env.local)
npm run build    # static site in out/, upload anywhere
```

Deployment to app.beingblissful.co.in: see ../docs/ADMIN-DEPLOY.md.
Only users listed in `admin_users` can use it. Every check runs in the database (RLS + `is_admin()`),
so the browser never holds a service key.
