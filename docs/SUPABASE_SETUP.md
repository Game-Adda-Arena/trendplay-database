# Manual Supabase Setup Checklist

1. Create a new Supabase project in the closest region to India (e.g., `ap-south-1` Mumbai).
2. Run migrations `001` → `002` → `003` via Supabase CLI (`supabase db push`) or SQL Editor, then run `supabase/seed.sql`.
3. **Authentication → Providers:**
   - Enable **Anonymous Sign-Ins** (required for guest-first cloud sync & anonymous multiplayer).
   - Enable **Email** and optionally **Google OAuth** (for account linking).
   - Add redirect URLs for local (`http://localhost:3000/**`), staging, and production domains.
4. **Authentication → Settings:**
   - Enable automatic linking only after confirming email ownership.
   - Set JWT expiry appropriately (default 3600s is recommended).
5. **Bootstrap first Super Admin (run manually once after signing up):**
   ```sql
   INSERT INTO public.admin_users (user_id, role, is_active)
   VALUES ('<YOUR_AUTH_USER_UUID>', 'super_admin', true);
   ```
6. **Realtime:**
   - Only enable Postgres Changes replication for tables that strictly need it (`room_players`, `game_moves`, `multiplayer_rooms`) to conserve Free Tier quota. Use Broadcast/Presence for non-authoritative UI indicators.
7. **7-Day Auto-Pause Caveat (Free Plan):**
   - Supabase pauses Free Plan projects after ~7 days of low database activity.
   - **Never** rely on a `setInterval()` inside Vercel serverless functions.
   - Optional operational mitigation: trigger a lightweight authenticated `GET /api/health` request (which queries PostgreSQL) via an external cron (e.g., GitHub Actions) every 2–3 days. Upgrading to Supabase Pro is the only officially guaranteed way to prevent pausing.
