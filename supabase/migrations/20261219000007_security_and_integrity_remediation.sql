-- ============================================================================
-- TRENDPLAY — Migration 007: Security & Integrity Remediation (P0 + P1)
-- Version: 20261219000007
-- LOCAL REVIEW ONLY — DO NOT PUSH OR EXECUTE AGAINST SUPABASE UNTIL APPROVED
-- ============================================================================

-- ============================================================================
-- P0.1: Eliminate arbitrary-UUID probing via is_admin(uuid) & is_room_member(uuid, uuid)
-- Provide safe auth.uid()-only helpers and rebind all RLS policies to them.
-- ============================================================================

-- Drop existing policies first so ambiguous DEFAULT-arg overloads can be dropped cleanly
DROP POLICY IF EXISTS profiles_select_own_or_admin ON public.profiles;
DROP POLICY IF EXISTS games_public_read ON public.games;
DROP POLICY IF EXISTS games_anon_read ON public.games;
DROP POLICY IF EXISTS achievements_public_read ON public.achievements;
DROP POLICY IF EXISTS achievements_anon_read ON public.achievements;
DROP POLICY IF EXISTS player_stats_select_own_or_admin ON public.player_stats;
DROP POLICY IF EXISTS player_streaks_select_own_or_admin ON public.player_streaks;
DROP POLICY IF EXISTS player_achievements_select_own_or_admin ON public.player_achievements;
DROP POLICY IF EXISTS game_sessions_select_own_or_admin ON public.game_sessions;
DROP POLICY IF EXISTS puzzle_attempts_select_own_or_admin ON public.puzzle_attempts;
DROP POLICY IF EXISTS game_results_select_own_or_admin ON public.game_results;
DROP POLICY IF EXISTS rooms_select_member_or_admin ON public.multiplayer_rooms;
DROP POLICY IF EXISTS room_players_select_member_or_admin ON public.room_players;
DROP POLICY IF EXISTS game_rounds_select_admin_only ON public.game_rounds;
DROP POLICY IF EXISTS game_moves_select_member_or_admin ON public.game_moves;
DROP POLICY IF EXISTS match_results_select_member_or_admin ON public.match_results;
DROP POLICY IF EXISTS friend_challenges_select_participant ON public.friend_challenges;
DROP POLICY IF EXISTS game_settings_public_read ON public.game_settings;
DROP POLICY IF EXISTS game_settings_anon_read ON public.game_settings;
DROP POLICY IF EXISTS content_reports_select_own_or_admin ON public.content_reports;
DROP POLICY IF EXISTS matchmaking_queue_select_own_or_admin ON public.matchmaking_queue;

-- Remove arbitrary-UUID probing signatures completely so 0-arg / 1-arg helpers are unambiguous
DROP FUNCTION IF EXISTS public.is_admin(uuid);
DROP FUNCTION IF EXISTS public.is_room_member(uuid, uuid);

CREATE OR REPLACE FUNCTION public.is_admin()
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
  );
$$;

CREATE OR REPLACE FUNCTION public.is_room_member(target_room_id uuid)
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
      AND rp.user_id = auth.uid()
  );
$$;

REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.is_room_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_room_member(uuid) TO authenticated, service_role;

-- Rebind every RLS policy that previously resolved to the parameterized signatures
DROP POLICY IF EXISTS profiles_select_own_or_admin ON public.profiles;
CREATE POLICY profiles_select_own_or_admin ON public.profiles
  FOR SELECT TO authenticated
  USING (id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS games_public_read ON public.games;
DROP POLICY IF EXISTS games_anon_read ON public.games;
CREATE POLICY games_anon_read ON public.games
  FOR SELECT TO anon
  USING (is_active = true);
CREATE POLICY games_public_read ON public.games
  FOR SELECT TO authenticated
  USING (is_active = true OR public.is_admin());

DROP POLICY IF EXISTS achievements_public_read ON public.achievements;
DROP POLICY IF EXISTS achievements_anon_read ON public.achievements;
CREATE POLICY achievements_anon_read ON public.achievements
  FOR SELECT TO anon
  USING (is_active = true);
CREATE POLICY achievements_public_read ON public.achievements
  FOR SELECT TO authenticated
  USING (is_active = true OR public.is_admin());

DROP POLICY IF EXISTS player_stats_select_own_or_admin ON public.player_stats;
CREATE POLICY player_stats_select_own_or_admin ON public.player_stats
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS player_streaks_select_own_or_admin ON public.player_streaks;
CREATE POLICY player_streaks_select_own_or_admin ON public.player_streaks
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS player_achievements_select_own_or_admin ON public.player_achievements;
CREATE POLICY player_achievements_select_own_or_admin ON public.player_achievements
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS game_sessions_select_own_or_admin ON public.game_sessions;
CREATE POLICY game_sessions_select_own_or_admin ON public.game_sessions
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS puzzle_attempts_select_own_or_admin ON public.puzzle_attempts;
CREATE POLICY puzzle_attempts_select_own_or_admin ON public.puzzle_attempts
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS game_results_select_own_or_admin ON public.game_results;
CREATE POLICY game_results_select_own_or_admin ON public.game_results
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS rooms_select_member_or_admin ON public.multiplayer_rooms;
CREATE POLICY rooms_select_member_or_admin ON public.multiplayer_rooms
  FOR SELECT TO authenticated
  USING (
    host_user_id = auth.uid()
    OR public.is_room_member(id)
    OR public.is_admin()
  );

DROP POLICY IF EXISTS room_players_select_member_or_admin ON public.room_players;
CREATE POLICY room_players_select_member_or_admin ON public.room_players
  FOR SELECT TO authenticated
  USING (
    user_id = auth.uid()
    OR public.is_room_member(room_id)
    OR public.is_admin()
  );

DROP POLICY IF EXISTS game_rounds_select_admin_only ON public.game_rounds;
CREATE POLICY game_rounds_select_admin_only ON public.game_rounds
  FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS game_moves_select_member_or_admin ON public.game_moves;
CREATE POLICY game_moves_select_member_or_admin ON public.game_moves
  FOR SELECT TO authenticated
  USING (public.is_room_member(room_id) OR public.is_admin());

DROP POLICY IF EXISTS match_results_select_member_or_admin ON public.match_results;
CREATE POLICY match_results_select_member_or_admin ON public.match_results
  FOR SELECT TO authenticated
  USING (public.is_room_member(room_id) OR public.is_admin());

DROP POLICY IF EXISTS friend_challenges_select_participant ON public.friend_challenges;
CREATE POLICY friend_challenges_select_participant ON public.friend_challenges
  FOR SELECT TO authenticated
  USING (
    creator_user_id = auth.uid()
    OR opponent_user_id = auth.uid()
    OR public.is_admin()
  );

DROP POLICY IF EXISTS game_settings_public_read ON public.game_settings;
DROP POLICY IF EXISTS game_settings_anon_read ON public.game_settings;
CREATE POLICY game_settings_anon_read ON public.game_settings
  FOR SELECT TO anon
  USING (is_public = true);
CREATE POLICY game_settings_public_read ON public.game_settings
  FOR SELECT TO authenticated
  USING (is_public = true OR public.is_admin());

DROP POLICY IF EXISTS content_reports_select_own_or_admin ON public.content_reports;
CREATE POLICY content_reports_select_own_or_admin ON public.content_reports
  FOR SELECT TO authenticated
  USING (reporter_user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS matchmaking_queue_select_own_or_admin ON public.matchmaking_queue;
CREATE POLICY matchmaking_queue_select_own_or_admin ON public.matchmaking_queue
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

-- Arbitrary-UUID overloads were dropped above; no anon/authenticated probing possible.

-- ============================================================================
-- P0.2: Non-recursive profiles_update_own + column-level grants + trigger guard
-- ============================================================================

DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- Enforce column-level UPDATE privileges on public.profiles
REVOKE INSERT, UPDATE, DELETE ON public.profiles FROM anon, authenticated;
GRANT UPDATE (username, display_name, avatar_url, country_code, bio) ON public.profiles TO authenticated;

-- Defense-in-depth BEFORE UPDATE trigger blocking client mutation of id / is_guest
CREATE OR REPLACE FUNCTION public.protect_profile_immutable_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF (NEW.id IS DISTINCT FROM OLD.id OR NEW.is_guest IS DISTINCT FROM OLD.is_guest) THEN
    -- Allow trusted system triggers (pg_trigger_depth > 1) or service_role/postgres
    IF pg_trigger_depth() <= 1
       AND COALESCE(current_setting('role', true), '') NOT IN ('service_role', 'postgres', 'supabase_admin') THEN
      RAISE EXCEPTION 'Cannot modify immutable profile fields (id, is_guest)'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_protect_immutable ON public.profiles;
CREATE TRIGGER trg_profiles_protect_immutable
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_profile_immutable_columns();

REVOKE ALL ON FUNCTION public.protect_profile_immutable_columns() FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- P0.3: Harden join_multiplayer_room_atomic
-- New players may ONLY join 'waiting' rooms.
-- Existing members may reconnect during 'waiting' or 'active' without altering
-- their score, is_host, is_ready, or display_name.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.join_multiplayer_room_atomic(
  p_room_code text,
  p_user_id uuid,
  p_display_name text
)
RETURNS TABLE (
  ok boolean,
  error_code text,
  room_id uuid,
  room_code char(6),
  room_status public.room_status,
  max_players integer,
  current_players integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_room public.multiplayer_rooms%ROWTYPE;
  v_count integer;
  v_exists boolean;
BEGIN
  IF p_user_id IS NULL OR p_room_code IS NULL OR length(trim(p_room_code)) <> 6 THEN
    RETURN QUERY SELECT false, 'INVALID_INPUT', NULL::uuid, NULL::char(6), NULL::public.room_status, NULL::integer, 0;
    RETURN;
  END IF;

  SELECT * INTO v_room
  FROM public.multiplayer_rooms
  WHERE multiplayer_rooms.room_code = upper(trim(p_room_code))
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN QUERY SELECT false, 'ROOM_NOT_FOUND', NULL::uuid, NULL::char(6), NULL::public.room_status, NULL::integer, 0;
    RETURN;
  END IF;

  IF v_room.expires_at < now() THEN
    UPDATE public.multiplayer_rooms
    SET status = 'cancelled', ended_at = now()
    WHERE id = v_room.id AND status IN ('waiting', 'active');
    RETURN QUERY SELECT false, 'ROOM_EXPIRED', v_room.id, v_room.room_code, 'cancelled'::public.room_status, v_room.max_players, 0;
    RETURN;
  END IF;

  IF v_room.status NOT IN ('waiting', 'active') THEN
    RETURN QUERY SELECT false, 'ROOM_CLOSED', v_room.id, v_room.room_code, v_room.status, v_room.max_players, 0;
    RETURN;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.room_players rp WHERE rp.room_id = v_room.id AND rp.user_id = p_user_id
  ) INTO v_exists;

  SELECT count(*)::integer INTO v_count
  FROM public.room_players rp
  WHERE rp.room_id = v_room.id;

  -- Existing member reconnecting: preserve score, is_host, is_ready, display_name
  IF v_exists THEN
    UPDATE public.room_players
    SET last_seen_at = now()
    WHERE room_players.room_id = v_room.id
      AND room_players.user_id = p_user_id;

    UPDATE public.multiplayer_rooms
    SET last_activity_at = now()
    WHERE id = v_room.id;

    RETURN QUERY SELECT true, NULL::text, v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
    RETURN;
  END IF;

  -- New participant: reject if match has already started
  IF v_room.status <> 'waiting' THEN
    RETURN QUERY SELECT false, 'MATCH_ALREADY_STARTED', v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
    RETURN;
  END IF;

  IF v_count >= v_room.max_players THEN
    RETURN QUERY SELECT false, 'ROOM_FULL', v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
    RETURN;
  END IF;

  INSERT INTO public.room_players (room_id, user_id, display_name, is_host, is_ready, last_seen_at)
  VALUES (v_room.id, p_user_id, COALESCE(NULLIF(substring(trim(COALESCE(p_display_name, '')), 1, 32), ''), 'Player'), false, false, now());

  UPDATE public.multiplayer_rooms SET last_activity_at = now() WHERE id = v_room.id;

  SELECT count(*)::integer INTO v_count
  FROM public.room_players rp
  WHERE rp.room_id = v_room.id;

  RETURN QUERY SELECT true, NULL::text, v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.join_multiplayer_room_atomic(text, uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.join_multiplayer_room_atomic(text, uuid, text) TO service_role;

-- ============================================================================
-- P1.5: Composite integrity between game_moves.room_id and game_rounds.room_id
-- ============================================================================

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'uq_game_rounds_id_room'
  ) THEN
    ALTER TABLE public.game_rounds
      ADD CONSTRAINT uq_game_rounds_id_room UNIQUE (id, room_id);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'fk_game_moves_round_room'
  ) THEN
    ALTER TABLE public.game_moves
      ADD CONSTRAINT fk_game_moves_round_room
      FOREIGN KEY (round_id, room_id)
      REFERENCES public.game_rounds (id, room_id)
      ON DELETE CASCADE;
  END IF;
END $$;

-- ============================================================================
-- P1.6: Validate game_rounds.active_turn_user_id against room_players membership
-- ============================================================================

CREATE OR REPLACE FUNCTION public.validate_game_round_active_turn()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.active_turn_user_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.room_players rp
      WHERE rp.room_id = NEW.room_id
        AND rp.user_id = NEW.active_turn_user_id
    ) THEN
      RAISE EXCEPTION 'active_turn_user_id (%) must be a member of room (%)', NEW.active_turn_user_id, NEW.room_id
        USING ERRCODE = '23503';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_game_rounds_validate_turn ON public.game_rounds;
CREATE TRIGGER trg_game_rounds_validate_turn
  BEFORE INSERT OR UPDATE OF room_id, active_turn_user_id ON public.game_rounds
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_game_round_active_turn();

REVOKE ALL ON FUNCTION public.validate_game_round_active_turn() FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- P0.4 + P1.7 + P1.8 + P1.9: Single-Transaction Atomic Matchmaking RPC
-- Validates caller & parameters, performs bounded cleanup, claims opponents
-- with deterministic ORDER BY (joined_at ASC, id ASC) + FOR UPDATE SKIP LOCKED,
-- creates room + room_players + Round 1 + matched_room_id atomically.
-- Any error rolls back the entire transaction cleanly.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.enter_matchmaking_atomic(
  p_user_id uuid,
  p_game_id uuid,
  p_max_players integer,
  p_total_rounds integer,
  p_prompt_payload jsonb DEFAULT '{}'::jsonb,
  p_solution_payload jsonb DEFAULT '{}'::jsonb
)
RETURNS TABLE (
  matched boolean,
  queue_status public.queue_status,
  queue_id uuid,
  room_id uuid,
  room_code char(6),
  expires_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_needed integer;
  v_claimed_count integer := 0;
  v_ids uuid[];
  v_users uuid[];
  v_code char(6);
  v_room_id uuid;
  v_attempt integer := 0;
  v_chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_q_id uuid;
  v_q_exp timestamptz;
BEGIN
  -- P1.7: Strict parameter validation
  IF p_user_id IS NULL OR p_game_id IS NULL THEN
    RAISE EXCEPTION 'Invalid matchmaking caller or game_id' USING ERRCODE = '22023';
  END IF;
  IF p_max_players IS NULL OR p_max_players < 2 OR p_max_players > 4 THEN
    RAISE EXCEPTION 'max_players must be between 2 and 4' USING ERRCODE = '22023';
  END IF;
  IF p_total_rounds IS NULL OR p_total_rounds < 1 OR p_total_rounds > 5 THEN
    RAISE EXCEPTION 'total_rounds must be between 1 and 5' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.games g
    WHERE g.id = p_game_id AND g.is_active = true AND g.supports_multiplayer = true
  ) THEN
    RAISE EXCEPTION 'Game is inactive or does not support multiplayer' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = p_user_id) THEN
    RAISE EXCEPTION 'Caller profile does not exist' USING ERRCODE = '23503';
  END IF;

  v_needed := p_max_players - 1;

  -- P1.9: Bounded stale-entry expiration (avoids full-table lock/scan)
  WITH stale AS (
    SELECT mq.id
    FROM public.matchmaking_queue mq
    WHERE mq.status = 'queued'
      AND mq.expires_at < now()
    ORDER BY mq.expires_at ASC
    LIMIT 100
    FOR UPDATE SKIP LOCKED
  )
  UPDATE public.matchmaking_queue mq
  SET status = 'expired', updated_at = now()
  FROM stale
  WHERE mq.id = stale.id;

  -- Cancel any prior active queue entry for caller
  UPDATE public.matchmaking_queue
  SET status = 'cancelled', updated_at = now()
  WHERE user_id = p_user_id
    AND status = 'queued';

  -- P1.8: Deterministic ordering (joined_at ASC, id ASC) with FOR UPDATE SKIP LOCKED
  SELECT
    array_agg(sub.id ORDER BY sub.joined_at ASC, sub.id ASC),
    array_agg(sub.user_id ORDER BY sub.joined_at ASC, sub.id ASC)
  INTO v_ids, v_users
  FROM (
    SELECT q.id, q.user_id, q.joined_at
    FROM public.matchmaking_queue q
    WHERE q.game_id = p_game_id
      AND q.max_players = p_max_players
      AND q.total_rounds = p_total_rounds
      AND q.status = 'queued'
      AND q.expires_at >= now()
      AND q.user_id <> p_user_id
    ORDER BY q.joined_at ASC, q.id ASC
    LIMIT v_needed
    FOR UPDATE SKIP LOCKED
  ) sub;

  v_claimed_count := COALESCE(array_length(v_ids, 1), 0);

  -- Not enough opponents yet: place caller in queue inside same transaction
  IF v_claimed_count < v_needed THEN
    INSERT INTO public.matchmaking_queue (user_id, game_id, max_players, total_rounds, status)
    VALUES (p_user_id, p_game_id, p_max_players, p_total_rounds, 'queued')
    RETURNING id, matchmaking_queue.expires_at INTO v_q_id, v_q_exp;

    RETURN QUERY SELECT false, 'queued'::public.queue_status, v_q_id, NULL::uuid, NULL::char(6), v_q_exp;
    RETURN;
  END IF;

  -- Generate unique 6-character room code using built-in pg_catalog CSPRNG (no pgcrypto schema dependency)
  LOOP
    v_attempt := v_attempt + 1;
    v_code := (
      WITH rnd AS (
        SELECT decode(replace(gen_random_uuid()::text, '-', ''), 'hex') AS bytes
      )
      SELECT string_agg(substr(v_chars, 1 + (get_byte(rnd.bytes, gs) % length(v_chars)), 1), '')
      FROM rnd, generate_series(0, 5) AS gs
    )::char(6);

    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.multiplayer_rooms mr WHERE mr.room_code = v_code);
    IF v_attempt >= 12 THEN
      RAISE EXCEPTION 'Unable to allocate unique room code' USING ERRCODE = '55000';
    END IF;
  END LOOP;

  -- Create active room
  INSERT INTO public.multiplayer_rooms (
    room_code, game_id, host_user_id, status, max_players, current_round, total_rounds, is_private, started_at, last_activity_at
  )
  VALUES (
    v_code, p_game_id, p_user_id, 'active', p_max_players, 1, p_total_rounds, false, now(), now()
  )
  RETURNING id INTO v_room_id;

  -- Insert caller (host) + claimed opponents atomically
  INSERT INTO public.room_players (room_id, user_id, display_name, is_host, is_ready, last_seen_at)
  SELECT
    v_room_id,
    u.uid,
    COALESCE(NULLIF(trim(p.display_name), ''), 'Player'),
    (u.ord = 1),
    true,
    now()
  FROM unnest(ARRAY[p_user_id] || v_users) WITH ORDINALITY AS u(uid, ord)
  LEFT JOIN public.profiles p ON p.id = u.uid;

  -- Initialize Round 1
  INSERT INTO public.game_rounds (room_id, round_number, prompt_payload, solution_payload)
  VALUES (v_room_id, 1, COALESCE(p_prompt_payload, '{}'::jsonb), COALESCE(p_solution_payload, '{}'::jsonb));

  -- Mark claimed opponents as matched with room reference
  UPDATE public.matchmaking_queue
  SET status = 'matched', matched_room_id = v_room_id, updated_at = now()
  WHERE id = ANY (v_ids);

  -- Record caller's matched entry
  INSERT INTO public.matchmaking_queue (user_id, game_id, max_players, total_rounds, status, matched_room_id)
  VALUES (p_user_id, p_game_id, p_max_players, p_total_rounds, 'matched', v_room_id)
  RETURNING id, matchmaking_queue.expires_at INTO v_q_id, v_q_exp;

  RETURN QUERY SELECT true, 'matched'::public.queue_status, v_q_id, v_room_id, v_code, v_q_exp;
END;
$$;

REVOKE ALL ON FUNCTION public.enter_matchmaking_atomic(uuid, uuid, integer, integer, jsonb, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enter_matchmaking_atomic(uuid, uuid, integer, integer, jsonb, jsonb) TO service_role;

-- Update legacy claim_matchmaking_opponents with bounded cleanup & deterministic ordering
CREATE OR REPLACE FUNCTION public.claim_matchmaking_opponents(
  p_user_id uuid,
  p_game_id uuid,
  p_max_players integer,
  p_total_rounds integer
)
RETURNS TABLE (queue_id uuid, opponent_user_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_needed integer;
  v_claimed_count integer := 0;
  v_ids uuid[];
  v_users uuid[];
BEGIN
  IF p_user_id IS NULL OR p_game_id IS NULL OR p_max_players NOT BETWEEN 2 AND 4 OR p_total_rounds NOT BETWEEN 1 AND 5 THEN
    RAISE EXCEPTION 'Invalid matchmaking parameters' USING ERRCODE = '22023';
  END IF;

  v_needed := p_max_players - 1;

  WITH stale AS (
    SELECT mq.id
    FROM public.matchmaking_queue mq
    WHERE mq.status = 'queued' AND mq.expires_at < now()
    ORDER BY mq.expires_at ASC
    LIMIT 100
    FOR UPDATE SKIP LOCKED
  )
  UPDATE public.matchmaking_queue mq
  SET status = 'expired', updated_at = now()
  FROM stale
  WHERE mq.id = stale.id;

  SELECT
    array_agg(sub.id ORDER BY sub.joined_at ASC, sub.id ASC),
    array_agg(sub.user_id ORDER BY sub.joined_at ASC, sub.id ASC)
  INTO v_ids, v_users
  FROM (
    SELECT q.id, q.user_id, q.joined_at
    FROM public.matchmaking_queue q
    WHERE q.game_id = p_game_id
      AND q.max_players = p_max_players
      AND q.total_rounds = p_total_rounds
      AND q.status = 'queued'
      AND q.expires_at >= now()
      AND q.user_id <> p_user_id
    ORDER BY q.joined_at ASC, q.id ASC
    LIMIT v_needed
    FOR UPDATE SKIP LOCKED
  ) sub;

  v_claimed_count := COALESCE(array_length(v_ids, 1), 0);
  IF v_claimed_count < v_needed THEN
    RETURN;
  END IF;

  UPDATE public.matchmaking_queue
  SET status = 'matched', updated_at = now()
  WHERE id = ANY (v_ids);

  RETURN QUERY
  SELECT unnest(v_ids), unnest(v_users);
END;
$$;

REVOKE ALL ON FUNCTION public.claim_matchmaking_opponents(uuid, uuid, integer, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_matchmaking_opponents(uuid, uuid, integer, integer) TO service_role;

-- ============================================================================
-- P1.10 + P1.11: Tighten function EXECUTE privileges & sensitive anon table grants
-- ============================================================================

REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_auth_user_linked() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.expire_abandoned_rooms_and_queue() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_abandoned_rooms_and_queue() TO service_role;

REVOKE ALL ON FUNCTION public.has_admin_role(public.admin_role[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_admin_role(public.admin_role[]) TO authenticated, service_role;

-- Prevent anon role from having any direct table-level privileges on sensitive/private tables
REVOKE ALL ON public.daily_puzzles FROM anon;
REVOKE ALL ON public.game_content FROM anon;
REVOKE ALL ON public.admin_users FROM anon;
REVOKE ALL ON public.admin_audit_logs FROM anon;
REVOKE ALL ON public.puzzle_schedule FROM anon;
REVOKE ALL ON public.game_rounds FROM anon;
REVOKE ALL ON public.matchmaking_queue FROM anon;
