# Complete Supabase Setup Checklist & Step-by-Step Guide

> **Do NOT run migrations against production until you review and approve them with your target project ref.**

## Phase A — Create the Supabase Project

- [ ] Sign in to https://supabase.com/dashboard and create an organization (Free Plan allows up to **2 active projects**).
- [ ] Click **New Project**:
  - Name: `gameadda-arena-dev` (use a separate project for `prod` if desired).
  - Database Password: generate a strong password and store it in your password manager (never in Git).
  - Region: **`ap-south-1` (Mumbai)** for lowest latency in India.
- [ ] Wait ~1–2 minutes until project status is **Active / Healthy**.
- [ ] Copy from **Project Settings → API**:
  - `Project URL` → `NEXT_PUBLIC_SUPABASE_URL`
  - `anon public` key → `NEXT_PUBLIC_SUPABASE_ANON_KEY`
  - `service_role secret` key → `SUPABASE_SERVICE_ROLE_KEY` (**backend only!**)
- [ ] Copy `Reference ID` from **Project Settings → General** → `SUPABASE_PROJECT_REF`.

## Phase B — Apply Versioned SQL Migrations & Seed Data

Apply files **in exact order** (CLI recommended, or Dashboard → SQL Editor):

```bash
cd D:\Businesses\Game-Adda\Website\gameadda-database
supabase login
supabase link --project-ref <YOUR_PROJECT_REF>
supabase db push
```

Migration order:
1. `supabase/migrations/20261218000001_initial_schema.sql`
2. `supabase/migrations/20261218000002_functions_and_security.sql`
3. `supabase/migrations/20261218000003_storage_buckets.sql`
4. `supabase/migrations/20261218000004_security_hardening.sql`
5. Run `supabase/seed.sql` once via SQL Editor (idempotent; safe to re-run).

Verify in **Database → Tables**:
- [ ] All 23 public tables exist and show the green **RLS Enabled** shield.
- [ ] `public.games` contains **16 rows**.
- [ ] `public.achievements` contains **6 rows**.
- [ ] **Storage → Buckets** shows `game-assets` (2 MB limit) and `player-avatars` (512 KB limit), neither allowing `image/svg+xml`.

## Phase C — Configure Authentication

- [ ] **Authentication → Providers → Anonymous Sign-Ins:** Toggle **ON** (enables guest-first cloud sync & anonymous multiplayer).
- [ ] **Authentication → Providers → Email:** Enabled (configure confirmation email behavior).
- [ ] *(Optional)* **Authentication → Providers → Google:** Add OAuth Client ID/Secret from Google Cloud Console.
- [ ] **Authentication → URL Configuration:**
  - Site URL: `http://localhost:3000` (local) / production domain later.
  - Redirect URLs:
    - `http://localhost:3000/**`
    - `http://localhost:3002/**`
    - *(Add staging and production URLs when deployed)*

## Phase D — Bootstrap First Super Admin

1. Sign up once with your real email inside **Authentication → Users → Add user** (or via `gameadda-admin`).
2. Copy your user UUID and run in **SQL Editor**:
   ```sql
   INSERT INTO public.admin_users (user_id, role, is_active)
   VALUES ('<YOUR_AUTH_USER_UUID>', 'super_admin', true)
   ON CONFLICT (user_id) DO UPDATE SET role = 'super_admin', is_active = true;
   ```
3. Verify login at `http://localhost:3002` — the dashboard calls `GET /api/admin/overview` on `gameadda-backend`.

## Phase E — Realtime Configuration (Free-Tier Quota Discipline)

- [ ] **Database → Replication → supabase_realtime:** Enable **only** for:
  - `public.multiplayer_rooms`
  - `public.room_players`
  - `public.game_moves`
- [ ] Leave all other tables disabled for Realtime replication to conserve Free Tier message quota.
- [ ] Use Presence/Broadcast channels for transient typing/lobby indicators; keep authoritative moves & scores server-side.

## Phase F — Security & Free-Plan Operational Checks

- [ ] Run **Supabase Dashboard → Security Advisor** after migration and confirm zero critical RLS warnings.
- [ ] **7-Day Auto-Pause Caveat:** Supabase Free projects pause after ~7 days of low database activity. Never use a `setInterval()` inside Vercel serverless functions. Optionally trigger an external cron (e.g., GitHub Actions) to call `GET /api/health` with `Authorization: Bearer <CRON_SECRET>` every 2–3 days. Upgrading to Supabase Pro is the only guaranteed way to prevent pausing.
- [ ] See `docs/ENV_MAP.md` for every repo's required environment variables.
