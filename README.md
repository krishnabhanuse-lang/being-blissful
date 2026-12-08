# BEING BLISSFUL™
*Transform Your Life. Unlock Your Potential.*

Monorepo for the BEING BLISSFUL™ Android learning app.

| Folder | What it is |
|---|---|
| `app/` | Flutter (Dart) Android app for students |
| `admin/` | Next.js admin web dashboard |
| `supabase/` | Database migrations, Row Level Security, Edge Functions, seed data |
| `docs/` | Plan, architecture, and setup/deployment guides |

Start with [`docs/PLAN.md`](docs/PLAN.md) and [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Running the app (once Flutter is installed)
```bash
cd app
flutter create . --platforms=android --org com.beingblissful   # first time only: generates android/
flutter pub get
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
```
Secrets are never committed. See `.env.example`.
