# Vimeo configuration guide

Your videos stay in your existing Vimeo library. Nothing is downloaded or re-uploaded.

## How playback is protected
1. The lesson row in the database stores only the Vimeo **video ID** (and the privacy hash for unlisted videos).
2. Students can't read those columns directly. The app calls `get_lesson_playback(lesson_id)`, which returns them **only** if the student is enrolled (or the lesson is a free preview).
3. The app plays the video with the official **Vimeo Player SDK** inside the app, loaded from your whitelisted domain, so Vimeo's domain lock accepts it. The player can't navigate away to vimeo.com.
4. No Vimeo API token is in the app. Tokens are used only on the server (the admin panel's video picker, Phase 10).

## 1. Settings for every course video (in Vimeo)
In each video's **Privacy** settings (or in bulk from a folder):
- **Who can watch:** *Hide from Vimeo* (or *Unlisted*). The video won't appear on vimeo.com or in search.
- **Where can this be embedded:** *Specific domains*. Add the domain you set as `VIMEO_EMBED_DOMAIN` (default `app.beingblissful.co.in`). Add your admin panel domain too.
- **Downloads:** off.
- **Comments / likes / "more from":** off.
Domain-level privacy needs a paid Vimeo plan. Check yours under Settings → Plan.

The domain doesn't need a live website. It only identifies the app to Vimeo. Using a domain you own is best.

## 2. Adding a lesson video
1. Open the video on vimeo.com. The ID is the number in the URL: `vimeo.com/123456789` → `123456789`.
2. For **unlisted** links like `vimeo.com/123456789/abcdef1234`, the second part is the **hash**.
3. In the admin panel (Phase 10), paste the ID or the full link into the lesson. Until then, use SQL:
```sql
update public.lessons set vimeo_video_id = '123456789', vimeo_hash = 'abcdef1234', duration_seconds = 1260
where id = '<lesson id>';
```

## 3. Build the app with your embed domain
```bash
flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=... \
  --dart-define=VIMEO_EMBED_DOMAIN=app.beingblissful.co.in
```

## 4. Vimeo API token (for the admin video picker, Phase 10)
Create a personal access token at developer.vimeo.com → My Apps with **Private** and **Video Files: no** scopes (read-only `private`, `public`). Store it only as a server secret (`VIMEO_ACCESS_TOKEN` in Supabase Edge Function secrets / admin server env). Never put it in the app.

## Limits to know
- Screen recording can't be fully prevented on Android. Phase 11 enables Android's secure-screen flag on the lesson page, which blocks screenshots and most recorders.
- A student who has access can see the video ID in network traffic. Domain-level privacy is what stops that ID being played elsewhere.
