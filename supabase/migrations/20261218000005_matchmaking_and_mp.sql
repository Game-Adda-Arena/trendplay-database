-- ============================================================================
-- GAMEADDA ARENA — Migration 005: Matchmaking Queue & Atomic Room Operations
-- Version: 20261218000005
-- LOCAL REVIEW ONLY — DO NOT PUSH UNTIL EXPLICITLY APPROVED
-- ============================================================================

-- 1. Extend multiplayer_rooms with privacy flag & inactivity tracking
ALTER TABLE public.multiplayer_rooms
  ADD COLUMN IF NOT EXISTS is_private boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS last_activity_at timestamptz NOT NULL DEFAULT now();

-- 2. Matchmaking Queue table for Live Players mode
DO $$ BEGIN
  CREATE TYPE public.queue_status AS ENUM ('queued', 'matched', 'cancelled', 'expired');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.matchmaking_queue (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  max_players integer NOT NULL DEFAULT 2 CHECK (max_players BETWEEN 2 AND 4),
  total_rounds integer NOT NULL DEFAULT 3 CHECK (total_rounds BETWEEN 1 AND 5),
  status public.queue_status NOT NULL DEFAULT 'queued',
  matched_room_id uuid REFERENCES public.multiplayer_rooms(id) ON DELETE SET NULL,
  joined_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '5 minutes'),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Prevent duplicate active queue entries for the same player
CREATE UNIQUE INDEX IF NOT EXISTS idx_matchmaking_unique_active_user
  ON public.matchmaking_queue (user_id)
  WHERE status = 'queued';

CREATE INDEX IF NOT EXISTS idx_matchmaking_pair_lookup
  ON public.matchmaking_queue (game_id, max_players, total_rounds, joined_at ASC)
  WHERE status = 'queued';

DROP TRIGGER IF EXISTS trg_matchmaking_queue_updated_at ON public.matchmaking_queue;
CREATE TRIGGER trg_matchmaking_queue_updated_at
  BEFORE UPDATE ON public.matchmaking_queue
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.matchmaking_queue ENABLE ROW LEVEL SECURITY;

-- Players can only read their own queue entry; mutations are server-only (service_role)
DROP POLICY IF EXISTS matchmaking_queue_select_own_or_admin ON public.matchmaking_queue;
CREATE POLICY matchmaking_queue_select_own_or_admin ON public.matchmaking_queue
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

-- 3. Atomic room join RPC (prevents concurrent capacity race conditions)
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
  SELECT * INTO v_room
  FROM public.multiplayer_rooms
  WHERE multiplayer_rooms.room_code = upper(p_room_code)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN QUERY SELECT false, 'ROOM_NOT_FOUND', NULL::uuid, NULL::char(6), NULL::public.room_status, NULL::integer, 0;
    RETURN;
  END IF;

  IF v_room.expires_at < now() THEN
    UPDATE public.multiplayer_rooms SET status = 'cancelled', ended_at = now() WHERE id = v_room.id AND status IN ('waiting', 'active');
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

  IF NOT v_exists AND v_count >= v_room.max_players THEN
    RETURN QUERY SELECT false, 'ROOM_FULL', v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
    RETURN;
  END IF;

  INSERT INTO public.room_players (room_id, user_id, display_name, is_host, is_ready, last_seen_at)
  VALUES (v_room.id, p_user_id, COALESCE(NULLIF(trim(p_display_name), ''), 'Player'), false, false, now())
  ON CONFLICT (room_id, user_id) DO UPDATE
    SET last_seen_at = now();

  UPDATE public.multiplayer_rooms SET last_activity_at = now() WHERE id = v_room.id;

  SELECT count(*)::integer INTO v_count
  FROM public.room_players rp
  WHERE rp.room_id = v_room.id;

  RETURN QUERY SELECT true, NULL::text, v_room.id, v_room.room_code, v_room.status, v_room.max_players, v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.join_multiplayer_room_atomic(text, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.join_multiplayer_room_atomic(text, uuid, text) TO service_role;

-- 4. Expired room & matchmaking queue cleanup helper (service_role only)
CREATE OR REPLACE FUNCTION public.expire_abandoned_rooms_and_queue()
RETURNS TABLE (expired_rooms integer, expired_queue integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_rooms integer := 0;
  v_queue integer := 0;
BEGIN
  UPDATE public.multiplayer_rooms
  SET status = 'cancelled', ended_at = now()
  WHERE status IN ('waiting', 'active')
    AND (expires_at < now() OR last_activity_at < now() - interval '30 minutes');
  GET DIAGNOSTICS v_rooms = ROW_COUNT;

  UPDATE public.matchmaking_queue
  SET status = 'expired'
  WHERE status = 'queued'
    AND expires_at < now();
  GET DIAGNOSTICS v_queue = ROW_COUNT;

  RETURN QUERY SELECT v_rooms, v_queue;
END;
$$;

REVOKE ALL ON FUNCTION public.expire_abandoned_rooms_and_queue() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.expire_abandoned_rooms_and_queue() TO service_role;
