# MsmBooks

**MsmBooks** is an offline-first **Urdu-to-Hindi (Devanagari) Transliteration Book Reader & Book Builder** built with **Flutter** (Android + Linux/Windows/macOS Desktop), **Drift (SQLite)**, and **Supabase** directly (no separate backend server).

## Key Architecture Highlights

- **Direct Supabase Access + Strict RLS:** `books`, `pages`, and `word_meanings` live in Supabase PostgreSQL (`supabase/migrations/202612180001_initial_schema.sql`) with Row Level Security (`status = 'published' OR owner_id = auth.uid()`).
- **Google-Only Sign-In (PKCE):** Creators authenticate exclusively via Google OAuth (`SupabaseAuthService`), using deep links (`io.msm.msmbooks://login-callback`) on mobile and a local loopback HTTP callback on desktop.
- **Zero Hardcoded Secrets:** `SUPABASE_URL` and `SUPABASE_ANON_KEY` are supplied only at build time via `--dart-define-from-file=config/env.json` (gitignored) and are never hardcoded in source files or displayed in the UI. No Google OAuth client ID or service-role secret is embedded in the client app.
- **Offline-First & 890+ Page Ready:**
  - Bundled offline fonts (`NotoNastaliqUrdu` + `NotoSansDevanagari` + `NotoSans`).
  - Lazy `PageView.builder` rendering one page at a time from indexed local SQLite.
  - Incremental sync by `updated_at` for pages and glossary.
  - <1ms 3-level offline word lookup popup (2-word phrase -> exact word -> nukta-normalized `search_key`).

## Setup & Build

### 1. Supabase Setup
1. Run `supabase/migrations/202612180001_initial_schema.sql` in your Supabase SQL Editor.
2. Enable **Google** under **Authentication -> Providers** in Supabase Dashboard.
3. Add Redirect URLs in **Authentication -> URL Configuration**:
   - `io.msm.msmbooks://login-callback`
   - `http://127.0.0.1:*/auth/callback` (or `http://127.0.0.1:54321/auth/callback`)
4. Copy `config/env.example.json` to `config/env.json` and fill in `SUPABASE_URL` and `SUPABASE_ANON_KEY`:
   ```bash
   cp config/env.example.json config/env.json
   ```

### 2. Build Desktop App (Linux)
```bash
./scripts/build_desktop_linux.sh
# Binary output: build/linux/x64/release/bundle/msm_books
```

### 3. Build Mobile App (Android APK)
```bash
./scripts/build_android_apk.sh
# APK output: build/app/outputs/flutter-apk/app-release.apk
```
