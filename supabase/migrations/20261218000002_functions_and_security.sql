-- ============================================================================
-- GAMEADDA ARENA — Migration 002: Functions, Triggers, RLS & Security Policies
-- Version: 20261218000002
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Timezone Helper: Server-controlled IST (Asia/Kolkata) puzzle date
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.current_ist_date()
RETURNS date
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
  SELECT (now() AT TIME ZONE 'Asia/Kolkata')::date;
$$;

-- ----------------------------------------------------------------------------
-- Admin Helper (used by RLS policies; locked search_path)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_admin(check_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users au
    WHERE au.user_id = check_user_id
      AND au.is_active = true
  );
$$;

CREATE OR REPLACE FUNCTION public.has_admin_role(required_roles public.admin_role[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users au
    WHERE au.user_id = auth.uid()
      AND au.is_active = true
      AND au.role = ANY (required_roles)
  );
$$;

-- Helper: check room membership without recursive RLS
CREATE OR REPLACE FUNCTION public.is_room_member(target_room_id uuid, check_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.room_players rp
    WHERE rp.room_id = target_room_id
      AND rp.user_id = check_user_id
  );
$$;

-- ----------------------------------------------------------------------------
-- Safe Public RPC: fetch today's (or past) daily puzzle WITHOUT secret answers
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_daily_puzzle(
  p_game_slug text,
  p_puzzle_date date DEFAULT NULL
)
RETURNS TABLE (
  puzzle_id uuid,
  game_slug text,
  puzzle_date date,
  puzzle_number integer,
  difficulty text,
  public_payload jsonb,
  max_attempts integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  WITH target AS (
    SELECT COALESCE(p_puzzle_date, public.current_ist_date()) AS d
  )
  SELECT
    dp.id,
    g.slug,
    dp.puzzle_date,
    dp.puzzle_number,
    dp.difficulty,
    dp.public_payload,
    COALESCE(dp.max_attempts, g.max_attempts)
  FROM public.daily_puzzles dp
  JOIN public.games g ON g.id = dp.game_id
  CROSS JOIN target t
  WHERE g.slug = p_game_slug
    AND g.is_active = true
    AND dp.is_published = true
    AND dp.puzzle_date = t.d
    AND dp.puzzle_date <= public.current_ist_date()
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_public_daily_puzzle(text, date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_daily_puzzle(text, date) TO anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- Auth Hook: automatically create profile + preferences on signup / anonymous
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_is_anon boolean := COALESCE((NEW.is_anonymous)::boolean, false);
  v_display text;
BEGIN
  v_display := COALESCE(
    NULLIF(substring(trim(COALESCE(NEW.raw_user_meta_data->>'full_name', '')), 1, 32), ''),
    CASE WHEN v_is_anon THEN 'Guest ' || substring(NEW.id::text, 1, 6) ELSE 'Arena Player' END
  );

  INSERT INTO public.profiles (id, display_name, is_guest)
  VALUES (NEW.id, v_display, v_is_anon)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.player_preferences (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- ----------------------------------------------------------------------------
-- Enable RLS on ALL public tables
-- ----------------------------------------------------------------------------
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_stats ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_streaks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_puzzles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.puzzle_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_content ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.multiplayer_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.room_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_rounds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_moves ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.match_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_challenges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.puzzle_schedule ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_audit_logs ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- RLS Policies — Profiles & Preferences
-- ----------------------------------------------------------------------------
CREATE POLICY profiles_select_own_or_admin ON public.profiles
  FOR SELECT TO authenticated
  USING (id = auth.uid() OR public.is_admin());

CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (
    id = auth.uid()
    AND is_guest = (SELECT p.is_guest FROM public.profiles p WHERE p.id = auth.uid())
  );

CREATE POLICY preferences_select_own ON public.player_preferences
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY preferences_upsert_own ON public.player_preferences
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- RLS Policies — Games & Catalog
-- ----------------------------------------------------------------------------
CREATE POLICY games_public_read ON public.games
  FOR SELECT TO anon, authenticated
  USING (is_active = true OR public.is_admin());

CREATE POLICY games_admin_write ON public.games
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]));

CREATE POLICY achievements_public_read ON public.achievements
  FOR SELECT TO anon, authenticated
  USING (is_active = true OR public.is_admin());

CREATE POLICY achievements_admin_write ON public.achievements
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[]));

-- ----------------------------------------------------------------------------
-- RLS Policies — Competitive Player Data (READ own, WRITE server-only)
-- ----------------------------------------------------------------------------
CREATE POLICY player_stats_select_own_or_admin ON public.player_stats
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY player_streaks_select_own_or_admin ON public.player_streaks
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY player_achievements_select_own_or_admin ON public.player_achievements
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY game_sessions_select_own_or_admin ON public.game_sessions
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY puzzle_attempts_select_own_or_admin ON public.puzzle_attempts
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY game_results_select_own_or_admin ON public.game_results
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

-- ----------------------------------------------------------------------------
-- RLS Policies — Daily Puzzles & Content (Secrets NEVER public)
-- ----------------------------------------------------------------------------
CREATE POLICY daily_puzzles_admin_all ON public.daily_puzzles
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]));

CREATE POLICY game_content_admin_all ON public.game_content
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]));

-- ----------------------------------------------------------------------------
-- RLS Policies — Multiplayer (Member-scoped reads; server validates mutations)
-- ----------------------------------------------------------------------------
CREATE POLICY rooms_select_member_or_admin ON public.multiplayer_rooms
  FOR SELECT TO authenticated
  USING (
    host_user_id = auth.uid()
    OR public.is_room_member(id)
    OR public.is_admin()
  );

CREATE POLICY room_players_select_member_or_admin ON public.room_players
  FOR SELECT TO authenticated
  USING (
    user_id = auth.uid()
    OR public.is_room_member(room_id)
    OR public.is_admin()
  );

CREATE POLICY game_rounds_select_admin_only ON public.game_rounds
  FOR SELECT TO authenticated
  USING (public.is_admin());

CREATE POLICY game_moves_select_member_or_admin ON public.game_moves
  FOR SELECT TO authenticated
  USING (public.is_room_member(room_id) OR public.is_admin());

CREATE POLICY match_results_select_member_or_admin ON public.match_results
  FOR SELECT TO authenticated
  USING (public.is_room_member(room_id) OR public.is_admin());

CREATE POLICY friend_challenges_select_participant ON public.friend_challenges
  FOR SELECT TO authenticated
  USING (
    creator_user_id = auth.uid()
    OR opponent_user_id = auth.uid()
    OR public.is_admin()
  );

-- ----------------------------------------------------------------------------
-- RLS Policies — Administration
-- ----------------------------------------------------------------------------
CREATE POLICY admin_users_select_self_or_super ON public.admin_users
  FOR SELECT TO authenticated
  USING (
    user_id = auth.uid()
    OR public.has_admin_role(ARRAY['super_admin']::public.admin_role[])
  );

-- No client INSERT/UPDATE/DELETE policies on admin_users (service_role only)

CREATE POLICY puzzle_schedule_admin_all ON public.puzzle_schedule
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[]));

CREATE POLICY game_settings_public_read ON public.game_settings
  FOR SELECT TO anon, authenticated
  USING (is_public = true OR public.is_admin());

CREATE POLICY game_settings_admin_write ON public.game_settings
  FOR ALL TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[]));

CREATE POLICY content_reports_insert_authenticated ON public.content_reports
  FOR INSERT TO authenticated
  WITH CHECK (reporter_user_id = auth.uid());

CREATE POLICY content_reports_select_own_or_admin ON public.content_reports
  FOR SELECT TO authenticated
  USING (reporter_user_id = auth.uid() OR public.is_admin());

CREATE POLICY content_reports_admin_update ON public.content_reports
  FOR UPDATE TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin', 'moderator']::public.admin_role[]))
  WITH CHECK (public.has_admin_role(ARRAY['super_admin', 'admin', 'moderator']::public.admin_role[]));

CREATE POLICY audit_logs_admin_read ON public.admin_audit_logs
  FOR SELECT TO authenticated
  USING (public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[]));

-- No client INSERT/UPDATE/DELETE on admin_audit_logs (service_role only)
