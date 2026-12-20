-- Migration 009: Public Game Room spectators + persistent custom dictionary words
-- Safe, idempotent local migration (apply to Supabase only when approved).

ALTER TABLE public.multiplayer_rooms
  ADD COLUMN IF NOT EXISTS allow_spectators boolean NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS public.custom_dictionary_words (
  word text PRIMARY KEY CHECK (word ~ '^[A-Z]{3,12}$'),
  word_length integer NOT NULL CHECK (word_length BETWEEN 3 AND 12),
  source text NOT NULL DEFAULT 'dictionaryapi',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.custom_dictionary_words ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'custom_dictionary_words'
      AND policyname = 'custom_dictionary_words_public_read'
  ) THEN
    CREATE POLICY custom_dictionary_words_public_read
      ON public.custom_dictionary_words
      FOR SELECT
      USING (true);
  END IF;
END $$;

REVOKE ALL ON TABLE public.custom_dictionary_words FROM anon, authenticated;
GRANT SELECT ON TABLE public.custom_dictionary_words TO anon, authenticated;
GRANT ALL ON TABLE public.custom_dictionary_words TO service_role;
