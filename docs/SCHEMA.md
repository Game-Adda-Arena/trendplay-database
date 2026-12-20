# Database Security & Schema Matrix

All 23 public tables enforce **Row Level Security (`ENABLE ROW LEVEL SECURITY`)**.

| Table | Anon Read | Auth Read | Auth Direct Write | Admin Write | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `profiles` | No | Own / Admin | Update own (cannot flip `is_guest`) | Backend `service_role` | Created via `on_auth_user_created` trigger |
| `player_preferences` | No | Own | Own | Backend `service_role` | Non-sensitive UX prefs |
| `games` | Active only | Active / Admin | No | `super_admin`/`admin`/`editor` | Public catalog; `is_active` synced to `status <> 'hidden'` via trigger |
| `game_status_public` | Non-hidden | Non-hidden | No | Read-only view | Exposes `slug, title, status, maintenance_message, maintenance_until`; expired `maintenance_until` auto-treated as `live` |
| `player_stats` | No | Own / Admin | **Blocked** | Backend `service_role` | Anti-cheat: server computes stats |
| `player_streaks` | No | Own / Admin | **Blocked** | Backend `service_role` | IST-date validated server-side |
| `achievements` | Active only | Active / Admin | No | `super_admin`/`admin` | Catalog definitions |
| `player_achievements` | No | Own / Admin | **Blocked** | Backend `service_role` | Server awards only |
| `daily_puzzles` | **Blocked** | **Blocked** | No | `super_admin`/`admin`/`editor` | Use `get_public_daily_puzzle` RPC (no answers) |
| `game_sessions` | No | Own / Admin | **Blocked** | Backend `service_role` | Managed via backend API |
| `puzzle_attempts` | No | Own / Admin | **Blocked** | Backend `service_role` | Enforces attempt limits server-side |
| `game_results` | No | Own / Admin | **Blocked** | Backend `service_role` | Partial unique index prevents duplicate daily scores |
| `game_content` | **Blocked** | **Blocked** | No | `super_admin`/`admin`/`editor` | Separates `public_data` & `secret_data` |
| `multiplayer_rooms` | No | Host / Member / Admin | **Blocked** | Backend `service_role` | Server creates/transitions rooms |
| `room_players` | No | Member / Admin | **Blocked** | Backend `service_role` | Prevents spoofed scores/readiness |
| `game_rounds` | No | Admin only | **Blocked** | Backend `service_role` | Hides round `solution_payload` |
| `game_moves` | No | Member / Admin | **Blocked** | Backend `service_role` | `(round_id, seq_number)` prevents replays |
| `match_results` | No | Member / Admin | **Blocked** | Backend `service_role` | Immutable server-verified standings |
| `friend_challenges` | No | Participant / Admin | **Blocked** | Backend `service_role` | Code-gated peer challenges |
| `admin_users` | No | Self / `super_admin` | **Blocked** | **`service_role` only** | Prevents privilege escalation |
| `puzzle_schedule` | No | Admin | No | `super_admin`/`admin`/`editor` | IST scheduling |
| `game_settings` | Public keys | Public / Admin | No | `super_admin`/`admin` | Feature flags |
| `content_reports` | No | Own / Admin | Insert own | `super_admin`/`admin`/`moderator` | Scoped moderation queue |
| `admin_audit_logs` | No | `super_admin`/`admin` | **Blocked** | **`service_role` only** | Append-only audit trail |

## Free-Tier Efficiency Notes

- Partial unique index `idx_game_results_unique_daily` prevents duplicate daily submissions without extra lock tables.
- Covering leaderboard index `idx_game_results_leaderboard` avoids full table scans for daily/overall rankings.
- Storage buckets enforce `file_size_limit` (2 MB `game-assets`, 512 KB `player-avatars`) and explicitly disallow `image/svg+xml` to block stored XSS.
