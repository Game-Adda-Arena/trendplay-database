-- ============================================================================
-- TRENDPLAY — Phase H: Game Status (live / maintenance / hidden) + 26 Games
-- ============================================================================

-- 0. Ensure 'board' exists in game_category enum
ALTER TYPE public.game_category ADD VALUE IF NOT EXISTS 'board';

-- 1. Add status columns to public.games
ALTER TABLE public.games
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'live',
  ADD COLUMN IF NOT EXISTS maintenance_message text,
  ADD COLUMN IF NOT EXISTS maintenance_until timestamptz,
  ADD COLUMN IF NOT EXISTS status_updated_at timestamptz DEFAULT now();

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'games_status_check'
  ) THEN
    ALTER TABLE public.games
      ADD CONSTRAINT games_status_check CHECK (status IN ('live', 'maintenance', 'hidden'));
  END IF;
END $$;

-- Backfill status from legacy is_active
UPDATE public.games
SET status = CASE WHEN is_active = false THEN 'hidden' ELSE 'live' END,
    status_updated_at = COALESCE(status_updated_at, now())
WHERE is_active = false AND status = 'live';

-- Keep is_active in sync with status: is_active = (status <> 'hidden')
CREATE OR REPLACE FUNCTION public.sync_game_status_and_active()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status IS NULL THEN
      NEW.status := CASE WHEN NEW.is_active = false THEN 'hidden' ELSE 'live' END;
    END IF;
    NEW.is_active := (NEW.status <> 'hidden');
    NEW.status_updated_at := COALESCE(NEW.status_updated_at, now());
  ELSE
    IF NEW.status IS DISTINCT FROM OLD.status THEN
      NEW.is_active := (NEW.status <> 'hidden');
      NEW.status_updated_at := now();
    ELSIF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
      NEW.status := CASE WHEN NEW.is_active = false THEN 'hidden' ELSE 'live' END;
      NEW.status_updated_at := now();
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_game_status_and_active ON public.games;
CREATE TRIGGER trg_sync_game_status_and_active
  BEFORE INSERT OR UPDATE ON public.games
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_game_status_and_active();

-- 2. Safely rename legacy 'connections' slug to 'word-groups' if needed
UPDATE public.games
SET slug = 'word-groups',
    title = 'Word Groups',
    tagline = 'Group 16 clues into 4 hidden themes.'
WHERE slug = 'connections'
  AND NOT EXISTS (SELECT 1 FROM public.games WHERE slug = 'word-groups');

-- Upsert all 26 games matching mainwebsite/src/lib/games.js
INSERT INTO public.games (slug, title, tagline, category, description, accent_color, has_daily, supports_multiplayer, max_attempts, sort_order, is_active, is_featured)
VALUES
  ('shabd-guess', 'Shabd Guess', 'Crack the 5-letter Hindi-English fusion word.', 'word', 'Daily 5-letter word deduction with instant tile feedback.', '#FF2EA6', true, true, 5, 1, true, true),
  ('word-groups', 'Word Groups', 'Group 16 clues into 4 hidden themes.', 'word', 'Sort 16 clues into 4 thematic categories.', '#7CF7C4', true, false, 4, 2, true, false),
  ('word-ladder', 'Word Ladder', 'Bridge two words one letter at a time.', 'word', 'Transform the start word into the target word in minimal steps.', '#A6E22E', true, false, 12, 3, true, false),
  ('lock-code', 'Lock Code', 'Break the 4-digit vault cipher.', 'logic', 'Classic mastermind deduction in a high-contrast vault console.', '#F5D042', true, true, 8, 4, true, false),
  ('sudoku-mini', 'Sudoku Mini', 'Tactile 4×4 speed logic grid.', 'logic', 'Fill the grid so every row, column, and 2×2 box has 1–4.', '#60A5FA', true, false, NULL, 5, true, false),
  ('number-wordle', 'Number Wordle', 'Deduce the hidden arithmetic equation.', 'logic', 'Crack an 8-character valid arithmetic equation in 6 guesses.', '#34D399', true, false, 6, 6, true, false),
  ('emoji-film', 'Emoji Film', 'Decode iconic cinema from raw symbols.', 'movies', 'Guess iconic Indian and global films from emoji storyboards.', '#F97316', true, true, 3, 7, true, false),
  ('film-link', 'Film Link', 'Connect cinema dots in the fewest hops.', 'movies', 'Trace cast connections across cinema.', '#FB7185', true, false, 6, 8, true, false),
  ('dialogue-guess', 'Dialogue Guess', 'Name the film from one unforgettable line.', 'movies', 'Identify legendary movie dialogues with escalating clues.', '#E879F9', true, false, 3, 9, true, false),
  ('song-guess', 'Song Guess', 'Spot the soundtrack from lyric fragments.', 'movies', 'Identify hit tracks from short lyric hooks.', '#38BDF8', true, false, 3, 10, true, false),
  ('flag-guess', 'Flag Guess', 'Read the colours. Call the nation.', 'world', 'Fast visual recognition across world flags.', '#4ADE80', true, true, NULL, 11, true, false),
  ('country-guess', 'Country Guess', 'Deduce the nation from region & hints.', 'world', 'Guess the country using region, capital clues, and shape.', '#2DD4BF', true, false, 6, 12, true, false),
  ('higher-or-lower', 'Higher or Lower', 'Call the bigger number before the clock drops.', 'world', 'Compare populations, box office, and arena trivia metrics.', '#FACC15', false, false, NULL, 13, true, false),
  ('memory-match', 'Memory Match', 'Clear the grid in minimal flips.', 'quick', 'Fast symbol-pair recall with move and time scoring.', '#A78BFA', false, false, NULL, 14, true, false),
  ('reaction-speed', 'Reaction Speed', 'Millisecond trigger discipline.', 'quick', 'Wait for the Neon Magenta flash and strike instantly across 5 rounds.', '#FF2EA6', false, true, NULL, 15, true, false),
  ('would-you-rather', 'Would You Rather', 'Pick your side. See the split.', 'quick', 'Rapid-fire dilemmas with live split comparisons.', '#FB923C', false, false, NULL, 16, true, false),
  ('word-blanks', 'Word Blanks', 'Fill in the missing letters before lives run out.', 'word', 'Guess letters to reveal the secret word before running out of lives.', '#00E5FF', false, false, 6, 17, true, false),
  ('dont-touch-color', 'Don''t Touch The Color', '3-minute reflex survival — avoid the forbidden color!', 'quick', 'Tap safe tiles before the timer ends without touching the forbidden color.', '#EF4444', false, false, NULL, 18, true, false),
  ('tic-tac-toe', 'Tic-Tac-Toe', 'Classic 3×3 & Pro 5×5 neon duel.', 'board', 'Outsmart your opponent in 3×3 or 5×5 Tic-Tac-Toe.', '#FF2EA6', false, false, NULL, 19, true, false),
  ('dots-and-boxes', 'Dots & Boxes', 'Connect dots, capture glowing boxes.', 'board', 'Claim boxes and chain extra turns on the neon dot grid.', '#00E5FF', false, false, NULL, 20, true, false),
  ('chess', 'Chess', 'Full legal 8×8 strategy vs Bot or 2P.', 'board', 'Classic 8×8 chess with full legal move validation.', '#F59E0B', false, false, NULL, 21, true, false),
  ('ludo', 'Ludo', 'Fast 5-minute dice race & captures.', 'board', 'Roll 6s, capture rivals on unsafe tiles, and bring all 4 tokens home.', '#A3E635', false, false, NULL, 22, true, false),
  ('jackaroo', 'Jackaroo', '52-card marble strategy with custom rules.', 'board', 'Play 52-card Jackaroo with custom A, 2, 4, 5, 7, 10, J, Q, K rules.', '#F59E0B', false, false, NULL, 23, true, false),
  ('undercover-imposter', 'Undercover / Imposter', 'Pass-and-play social deduction with secret words.', 'quick', 'Spot the imposter among players with a hidden word twist.', '#FF2EA6', false, false, NULL, 24, true, false),
  ('name-place-animal-thing', 'Name, Place, Animal, Thing', '30-second desi letter race against the clock.', 'word', 'Fill Name, Place, Animal, and Thing for a random letter in 30 seconds.', '#00E5FF', false, false, NULL, 25, true, false),
  ('bollywood-cricket-trivia', 'Bollywood & Cricket Trivia', 'Rapid-fire desi cinema & IPL quiz.', 'movies', 'Test your Bollywood and Cricket knowledge in fast trivia rounds.', '#F59E0B', false, false, NULL, 26, true, false)
ON CONFLICT (slug) DO UPDATE SET
  title = EXCLUDED.title,
  tagline = EXCLUDED.tagline,
  category = EXCLUDED.category,
  accent_color = EXCLUDED.accent_color,
  has_daily = EXCLUDED.has_daily,
  supports_multiplayer = EXCLUDED.supports_multiplayer,
  max_attempts = EXCLUDED.max_attempts,
  sort_order = EXCLUDED.sort_order;

-- 3. Public read-only status view (auto-treats expired maintenance_until as live)
CREATE OR REPLACE VIEW public.game_status_public AS
SELECT
  slug,
  title,
  CASE
    WHEN status = 'maintenance' AND maintenance_until IS NOT NULL AND maintenance_until <= now() THEN 'live'
    ELSE status
  END AS status,
  CASE
    WHEN status = 'maintenance' AND maintenance_until IS NOT NULL AND maintenance_until <= now() THEN NULL
    ELSE maintenance_message
  END AS maintenance_message,
  CASE
    WHEN status = 'maintenance' AND maintenance_until IS NOT NULL AND maintenance_until <= now() THEN NULL
    ELSE maintenance_until
  END AS maintenance_until
FROM public.games
WHERE status <> 'hidden';

GRANT SELECT ON public.game_status_public TO anon, authenticated;
