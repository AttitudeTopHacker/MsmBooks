# Supabase Backend Setup for MsmBooks

MsmBooks connects **directly** to Supabase from Flutter (Android & Desktop) with **strict Row Level Security (RLS)** and **Google Sign-In only** (no separate backend server, no hardcoded secrets or OAuth client IDs in the app).

## 1. Apply Database Migration

1. Open your Supabase project -> **SQL Editor**.
2. Paste and run the contents of `supabase/migrations/202612180001_initial_schema.sql`.
3. (Optional) To seed a demo Urdu-to-Hindi book and glossary entries, run `supabase/seed_sample.sql` (replace the placeholder owner UUID or insert via the app after signing in).

## 2. Configure Google Sign-In Only (Supabase Dashboard)

1. Go to **Authentication -> Providers -> Google** and enable Google.
2. Enter your **Google OAuth Web Client ID** and **Client Secret** inside the Supabase Dashboard (never put these in the Flutter source code).
3. Disable Email/Password and all other providers if you only want Google Sign-In.
4. Go to **Authentication -> URL Configuration -> Redirect URLs** and add:
   - Mobile (Android / iOS deep link): `io.msm.msmbooks://login-callback`
   - Desktop loopback (Linux / Windows / macOS): `http://127.0.0.1:*/auth/callback` (and/or `http://127.0.0.1:54321/auth/callback`)

## 3. Configure Build-Time Defines (Zero Hardcoded Secrets)

Copy `config/env.example.json` to `config/env.json` (which is gitignored) and fill in your project URL and public anon/publishable key:

```json
{
  "SUPABASE_URL": "https://your-project-ref.supabase.co",
  "SUPABASE_ANON_KEY": "your-supabase-anon-or-publishable-key",
  "GOOGLE_WEB_CLIENT_ID": "your-google-web-client-id.apps.googleusercontent.com"
}
```

Never commit `config/env.json` or embed `service_role` secrets in the client app.
