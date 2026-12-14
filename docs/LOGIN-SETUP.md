# Sign-in setup: email + password, Google, guest browsing

The app signs students in with **email + password** or **Continue with Google**. There is no mobile
or emailed-code (OTP) login any more. **Skip** lets visitors browse the published course list.

Do these once in Supabase (about 15 minutes).

## 1. Database update (guest browsing)
SQL Editor → paste all of `supabase/UPDATE_2026-12-14_guest_browsing.sql` → **Run**. Safe to run twice.
It lets signed-out visitors read only published course titles, prices and lesson titles. Videos,
resources, enrollments and profiles stay private.

## 2. Email provider
Authentication → **Sign In / Providers → Email**: Enable Email provider **on**, keep **Confirm email on**,
and set **Minimum password length** to 8 on the same page. (The app already asks for 8+ characters with letters and numbers.)

## 3. Redirect URL (needed for Google, sign-up confirmation and password reset)
Authentication → **URL Configuration → Redirect URLs** → **Add URL**:

```
beingblissful://login-callback
```

Keep `https://app.beingblissful.co.in` as the Site URL.

## 4. Email templates
The old templates showed a code (`{{ .Token }}`). Put the default link back, for example:

- **Confirm signup**
  ```html
  <h2>Welcome to BEING BLISSFUL™</h2>
  <p><a href="{{ .ConfirmationURL }}">Confirm your email</a> on your phone to finish creating your account.</p>
  ```
- **Reset Password**
  ```html
  <h2>Reset your BEING BLISSFUL™ password</h2>
  <p><a href="{{ .ConfirmationURL }}">Choose a new password</a>. Open this on the phone that has the app.</p>
  ```

Your own SMTP sender (Authentication → Emails → SMTP Settings) is still strongly recommended.

## 5. Google sign-in
1. Google Cloud Console → APIs & Services → **OAuth consent screen**: app name BEING BLISSFUL™, your support email.
2. **Credentials → Create credentials → OAuth client ID → Web application**.
   Authorised redirect URI: `https://ujyondouaelrvvtiensf.supabase.co/auth/v1/callback`
3. Supabase → Authentication → **Sign In / Providers → Google**: turn on, paste the **Client ID** and
   **Client Secret** there (only there, never in the app or chat), Save.

Google sign-in opens the browser and comes back to the app through the redirect URL from step 3.

## Existing students
Students who signed up earlier with an emailed code have no password yet. They tap **Forgot Password?**,
open the email on their phone and choose a password. Google works straight away if their Google email matches.
