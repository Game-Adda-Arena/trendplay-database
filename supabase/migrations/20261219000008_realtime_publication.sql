-- ============================================================================
-- TRENDPLAY — Migration 008 (PROPOSED): Enable Supabase Realtime Publication
-- Version: 20261219000008
-- LOCAL REVIEW ONLY — DO NOT PUSH UNTIL EXPLICITLY APPROVED
-- ============================================================================

DO $$
DECLARE
  tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'multiplayer_rooms',
    'room_players',
    'game_moves',
    'match_results'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = tbl
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I;', tbl);
    END IF;
  END LOOP;
END $$;
