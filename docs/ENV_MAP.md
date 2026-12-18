# Environment Variable Map (All 4 Repositories)

Never commit `.env` or `.env.local` files. Keep separate values for **Development**, **Staging**, and **Production**.

| Variable | Secret? | `gameadda-database` | `gameadda-backend` | `gameadda-main-website` | `gameadda-admin` | Exact Purpose & Usage |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `SUPABASE_PROJECT_REF` | No | `.env` | — | — | — | Supabase CLI linking (`supabase link --project-ref`) |
| `SUPABASE_DB_URL` | **YES** | `.env` | — | — | — | Direct PostgreSQL connection string for CLI migrations/backups |
| `NEXT_PUBLIC_SUPABASE_URL` | No | — | `src/lib/supabase.js` | `src/lib/supabase.js` | `src/lib/adminClient.js` | Project HTTPS endpoint (`https://<ref>.supabase.co`) |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | No (public, RLS-scoped) | — | `src/lib/supabase.js` | `src/lib/supabase.js` | `src/lib/adminClient.js` | Client Auth, Realtime presence, and RLS-enforced queries |
| `SUPABASE_SERVICE_ROLE_KEY` | **CRITICAL SECRET** | — | `src/lib/supabase.js` *(server-only)* | **NEVER** | **NEVER** | Bypasses RLS inside `gameadda-backend` for verified score writes, daily puzzle evaluation, multiplayer state, and admin actions |
| `ALLOWED_ORIGINS` | No | — | `src/lib/http.js` | — | — | Comma-separated CORS allowlist (e.g. `http://localhost:3000,http://localhost:3002`) |
| `TMDB_API_KEY` | **YES** | — | `src/app/api/tmdb/search/route.js` | **NEVER** | **NEVER** | Optional server-side TMDB v3 key or v4 Bearer token for Film Link metadata lookups |
| `CRON_SECRET` | **YES** | — | `src/app/api/health/route.js` | — | — | Optional Bearer token for authenticated external health/keep-alive cron checks |
| `APP_ENV` | No | — | `src/lib/logger.js`, `api/health` | — | — | Environment label (`development`, `staging`, `production`) |
| `NEXT_PUBLIC_SITE_URL` | No | — | — | SEO / canonical metadata | — | Public frontend URL (`http://localhost:3000` locally) |
| `NEXT_PUBLIC_API_URL` | No | — | — | `src/lib/api.js` | `src/lib/adminClient.js` | Backend API base URL (`http://localhost:3001` locally) |

## Security Rules Verified

- `SUPABASE_SERVICE_ROLE_KEY` and `TMDB_API_KEY` are **absent** from `gameadda-main-website` and `gameadda-admin`.
- `gameadda-backend/src/lib/supabase.js` throws immediately if imported in a browser context.
