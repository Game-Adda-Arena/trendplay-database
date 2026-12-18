-- ============================================================================
-- GAMEADDA ARENA — Migration 006 (PROPOSED): Atomic Matchmaking Pairing Lock
-- Version: 20261218000006
-- LOCAL REVIEW ONLY — DO NOT PUSH OR EXECUTE AGAINST SUPABASE YET
-- ============================================================================

-- Solves the concurrent pairing race where two simultaneous POST /api/multiplayer/matchmaking
-- calls could select the same waiting opponent before updating status = 'matched'.
-- Uses FOR UPDATE SKIP LOCKED so each queued row can only be claimed by ONE transaction.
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
  v_needed integer := GREATEST(1, p_max_players - 1);
  v_claimed_count integer := 0;
  v_ids uuid[];
  v_users uuid[];
BEGIN
  -- Expire stale entries first inside the transaction
  UPDATE public.matchmaking_queue
  SET status = 'expired'
  WHERE status = 'queued' AND expires_at < now();

  -- Atomically select compatible waiting opponents without blocking concurrent matchers
  SELECT
    array_agg(sub.id ORDER BY sub.joined_at ASC),
    array_agg(sub.user_id ORDER BY sub.joined_at ASC)
  INTO v_ids, v_users
  FROM (
    SELECT q.id, q.user_id, q.joined_at
    FROM public.matchmaking_queue q
    WHERE q.game_id = p_game_id
      AND q.max_players = p_max_players
      AND q.total_rounds = p_total_rounds
      AND q.status = 'queued'
      AND q.user_id <> p_user_id
    ORDER BY q.joined_at ASC
    LIMIT v_needed
    FOR UPDATE SKIP LOCKED
  ) sub;

  v_claimed_count := COALESCE(array_length(v_ids, 1), 0);

  -- Only claim if we have enough opponents to fill the match immediately
  IF v_claimed_count < v_needed THEN
    RETURN;
  END IF;

  -- Mark claimed rows as matched immediately inside the same lock scope
  UPDATE public.matchmaking_queue
  SET status = 'matched', updated_at = now()
  WHERE id = ANY (v_ids);

  RETURN QUERY
  SELECT unnest(v_ids), unnest(v_users);
END;
$$;

REVOKE ALL ON FUNCTION public.claim_matchmaking_opponents(uuid, uuid, integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.claim_matchmaking_opponents(uuid, uuid, integer, integer) TO service_role;
