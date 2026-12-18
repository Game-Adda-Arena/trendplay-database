# GAMEADDA ARENA — Database (`gameadda-database`)

Version-controlled Supabase PostgreSQL migrations, RLS policies, SQL functions, triggers, indexes, storage policies, and seed data for **GAMEADDA ARENA**.

## Structure

- `supabase/migrations/20261218000001_initial_schema.sql` — Core tables, enums, constraints, indexes, and updated_at triggers.
- `supabase/migrations/20261218000002_functions_and_security.sql` — IST timezone helpers, auth profile trigger, admin verification helpers, safe daily-puzzle RPC, leaderboard view, and RLS policies.
- `supabase/migrations/20261218000003_storage_buckets.sql` — Supabase Storage buckets (`game-assets`, `player-avatars`) and strict access policies.
- `supabase/seed.sql` — All 16 games, base achievements, default game settings, and starter non-secret content.
- `docs/SCHEMA.md` — Table-by-table security matrix, index map, and operational notes.
- `docs/SUPABASE_SETUP.md` — Manual Supabase Dashboard setup checklist (Auth, Anonymous Sign-Ins, Google OAuth, backups, auto-pause caveat).

## Applying Migrations

Using the Supabase CLI (recommended):

```bash
supabase link --project-ref <YOUR_PROJECT_REF>
supabase db push
```

Or run the migration files **in exact filename order** inside Supabase Dashboard → SQL Editor, followed by `supabase/seed.sql`.

## Important Security Rules

- Never commit `.env` files, service-role keys, or production database passwords.
- Never disable RLS to bypass an API error — use authenticated server-side backend endpoints for privileged writes.
- Do not modify already-applied migration files; always add a new timestamped migration.
