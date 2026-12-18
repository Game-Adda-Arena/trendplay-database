# GAMEADDA ARENA — Complete Supabase Environment Setup Template

Use this guide to fill your **local** `.env.local` (Next.js repos) and `.env` (database repo) files in one pass.

> **Security Rules**
> - **Never** commit `.env` or `.env.local` files to Git (already ignored in every repo's `.gitignore`).
> - **Never** paste secret keys (`SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DB_URL`, `TMDB_API_KEY`, `CRON_SECRET`, or Google OAuth Client Secret) into chat or into frontend repos (`gameadda-main-website`, `gameadda-admin`).
> - **Never** push migrations or modify a live Supabase database until you have explicitly reviewed and approved the target project.

---

## Quick Note on Supabase API Key Labels

Newer Supabase dashboards display two tabs under **Project Settings → API Keys**:
- **API Keys (new format):** *Publishable key* (`sb_publishable_...`) and *Secret key* (`sb_secret_...`).
- **Legacy anon, service_role API keys:** `anon public` JWT and `service_role secret` JWT.

Our repositories currently expect these exact env variable names:
- `NEXT_PUBLIC_SUPABASE_ANON_KEY` → **Publishable / `anon public` key** (safe for browsers; RLS-scoped).
- `SUPABASE_SERVICE_ROLE_KEY` → **Secret / `service_role` key** (strictly backend-only; bypasses RLS).

*(If your project uses `sb_publishable_...` / `sb_secret_...` with `@supabase/supabase-js` v2.49.4, test login & service writes once connected; if you see a JWT-format error, use the `Legacy anon, service_role` tab or upgrade `@supabase/supabase-js`.)*

---

## 1. Repository: `gameadda-main-website`

Create file: `D:\Businesses\Game-Adda\Website\gameadda-main-website\.env.local`

| Variable | Status | Visibility | Where to Find / Set Value |
| :--- | :---: | :---: | :--- |
| `NEXT_PUBLIC_SUPABASE_URL` | **Mandatory** | Public | Supabase Dashboard → **Project Settings → Data API** (or **General**) → *Project URL* (`https://<ref>.supabase.co`) |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | **Mandatory** | Public *(RLS-scoped)* | Supabase Dashboard → **Project Settings → API Keys** → *Publishable key* or *Legacy `anon` public key* |
| `NEXT_PUBLIC_API_URL` | **Mandatory** | Public | Local: `http://localhost:3001` · Prod: your deployed `gameadda-backend` HTTPS URL (no trailing slash) |
| `NEXT_PUBLIC_SITE_URL` | Optional | Public | Local: `http://localhost:3000` · Prod: your public website HTTPS URL (used for canonical SEO/OG URLs) |

**Must NOT exist in this repo:** `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DB_URL`, `TMDB_API_KEY`, `CRON_SECRET`, Google OAuth Client Secret.

```env
# gameadda-main-website/.env.local
NEXT_PUBLIC_SITE_URL=http://localhost:3000
NEXT_PUBLIC_API_URL=http://localhost:3001
NEXT_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
```

---

## 2. Repository: `gameadda-backend`

Create file: `D:\Businesses\Game-Adda\Website\gameadda-backend\.env.local`

| Variable | Status | Visibility | Where to Find / Set Value |
| :--- | :---: | :---: | :--- |
| `NEXT_PUBLIC_SUPABASE_URL` | **Mandatory** | Public | Supabase Dashboard → **Project Settings → Data API** → *Project URL* |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | **Mandatory** | Public *(RLS-scoped)* | Supabase Dashboard → **Project Settings → API Keys** → *Publishable / `anon` public key* |
| `SUPABASE_SERVICE_ROLE_KEY` | **Mandatory** | **SECRET (Server-Only)** | Supabase Dashboard → **Project Settings → API Keys** → *Secret key* or *Legacy `service_role` key* |
| `ALLOWED_ORIGINS` | **Mandatory** | Public Config | Comma-separated frontend origins (no trailing slashes). Local: `http://localhost:3000,http://localhost:3002` |
| `APP_ENV` | Optional | Public Config | `development`, `staging`, or `production` (labels structured logs & health check) |
| `TMDB_API_KEY` | Optional | **SECRET (Server-Only)** | TMDB Account → **Settings → API** (v3 API key or v4 Read Access Bearer Token). Only needed for live Film Link movie search |
| `CRON_SECRET` | Optional | **SECRET (Server-Only)** | Generate a random 32+ char string yourself. Only needed if calling `GET /api/health` from an external keep-alive cron |

```env
# gameadda-backend/.env.local
NEXT_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVER_ONLY_SECRET_OR_SERVICE_ROLE_KEY

ALLOWED_ORIGINS=http://localhost:3000,http://localhost:3002
APP_ENV=development

# Optional server-only integrations
TMDB_API_KEY=
CRON_SECRET=
```

---

## 3. Repository: `gameadda-admin`

Create file: `D:\Businesses\Game-Adda\Website\gameadda-admin\.env.local`

| Variable | Status | Visibility | Where to Find / Set Value |
| :--- | :---: | :---: | :--- |
| `NEXT_PUBLIC_SUPABASE_URL` | **Mandatory** | Public | Supabase Dashboard → **Project Settings → Data API** → *Project URL* |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | **Mandatory** | Public *(RLS-scoped)* | Supabase Dashboard → **Project Settings → API Keys** → *Publishable / `anon` public key* |
| `NEXT_PUBLIC_API_URL` | **Mandatory** | Public | Local: `http://localhost:3001` · Prod: your deployed `gameadda-backend` HTTPS URL (no trailing slash) |

**Must NOT exist in this repo:** `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DB_URL`, `TMDB_API_KEY`, `CRON_SECRET`. All admin authority is verified server-side by `gameadda-backend` against `public.admin_users`.

```env
# gameadda-admin/.env.local
NEXT_PUBLIC_API_URL=http://localhost:3001
NEXT_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
```

---

## 4. Repository: `gameadda-database` (CLI / Migrations Only)

Create file: `D:\Businesses\Game-Adda\Website\gameadda-database\.env` *(only needed if running `supabase` CLI commands or `psql` backups; not needed if applying SQL manually in Supabase Dashboard SQL Editor).*

| Variable | Status | Visibility | Where to Find / Set Value |
| :--- | :---: | :---: | :--- |
| `SUPABASE_PROJECT_REF` | Optional (CLI) | Public | Supabase Dashboard → **Project Settings → General** → *Reference ID* |
| `SUPABASE_DB_URL` | Optional (CLI) | **SECRET (Server/CLI)** | Supabase Dashboard → **Connect** button (top bar) → *Direct connection* (or *Session pooler* on IPv4-only networks) → replace `[YOUR-PASSWORD]` with the database password chosen at project creation |

```env
# gameadda-database/.env (CLI / migrations only)
SUPABASE_PROJECT_REF=YOUR_PROJECT_REF
SUPABASE_DB_URL=postgresql://postgres:[YOUR-DB-PASSWORD]@db.[YOUR-PROJECT-REF].supabase.co:5432/postgres
```

---

## 5. Supabase Dashboard Settings (NOT Stored in `.env` Files)

These live directly inside the Supabase Dashboard — do **not** put Google OAuth secrets or DB passwords into frontend `.env` files.

### A. Authentication (Mandatory for Guest Cloud Sync, Multiplayer & Admin)
- **Authentication → Providers → Anonymous Sign-Ins:** Toggle **ON** *(required for guest-first cloud sync & anonymous multiplayer rooms)*.
- **Authentication → Providers → Email:** Enabled *(required for Admin login and email account linking)*.
- **Authentication → URL Configuration:**
  - *Site URL:* `http://localhost:3000` (update to production website URL later).
  - *Redirect URLs:*
    - `http://localhost:3000/**`
    - `http://localhost:3002/**`
    - *(Add staging and production URLs before deploying)*

### B. Google OAuth (Optional — for Account Linking)
- Configured **inside** Supabase Dashboard → **Authentication → Providers → Google**:
  - Create OAuth 2.0 credentials in **Google Cloud Console → APIs & Services → Credentials**.
  - Set Authorized Redirect URI in Google Cloud Console to the **Callback URL** shown in Supabase's Google provider panel (`https://<YOUR_PROJECT_REF>.supabase.co/auth/v1/callback`).
  - Paste Google **Client ID** and **Client Secret** directly into **Supabase Dashboard** *(not into any repository `.env` file)*.

### C. Realtime (Free-Tier Quota Safe Configuration)
- No extra `.env` keys required — Realtime uses `NEXT_PUBLIC_SUPABASE_URL` + `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
- In **Database → Publications → `supabase_realtime`** (or **Database → Replication**), enable Postgres Changes **only** on:
  - `public.multiplayer_rooms`
  - `public.room_players`
  - `public.game_moves`
- Keep all other tables disabled for replication to conserve Free Plan quota.

### D. Super Admin Bootstrap (Manual, After First Signup & Approved Migrations)
1. Create your admin user in **Authentication → Users → Add user**.
2. Insert that user's UUID into `public.admin_users`:
   ```sql
   INSERT INTO public.admin_users (user_id, role, is_active)
   VALUES ('<YOUR_AUTH_USER_UUID>', 'super_admin', true)
   ON CONFLICT (user_id) DO UPDATE SET role = 'super_admin', is_active = true;
   ```
