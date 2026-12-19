-- ============================================================================
-- TRENDPLAY — Seed Data (Safe, Non-Secret)
-- Seeds all 16 games, core achievements, and default platform settings.
-- ============================================================================

INSERT INTO public.games (slug, title, tagline, category, description, instructions, accent_color, has_daily, supports_multiplayer, max_attempts, sort_order, is_active, is_featured)
VALUES
  ('shabd-guess', 'Shabd Guess', 'Crack the 5-letter Hindi-English fusion word.', 'word', 'Daily 5-letter word deduction with instant tile feedback.', ARRAY['Guess the 5-letter word in 6 tries.', 'Magenta means right letter in the right spot.', 'Amber means right letter in the wrong spot.'], '#FF2EA6', true, true, 6, 1, true, true),
  ('connections', 'Connections', 'Find four hidden groups before you run out of strikes.', 'word', 'Sort 16 clues into 4 thematic categories.', ARRAY['Select 4 tiles that share a hidden link.', 'Submit to lock in a category.', 'You have 4 mistakes allowed.'], '#7CF7C4', true, false, 4, 2, true, false),
  ('word-ladder', 'Word Ladder', 'Bridge two words one letter at a time.', 'word', 'Transform the start word into the target word in minimal steps.', ARRAY['Change exactly one letter per move.', 'Each step must be a valid word.', 'Beat par steps for bonus points.'], '#A6E22E', true, false, 12, 3, true, false),
  ('lock-code', 'Lock Code', 'Break the 4-digit vault cipher.', 'logic', 'Classic mastermind deduction in a high-contrast vault console.', ARRAY['Guess the 4-digit PIN (digits 0–9).', 'Exact marks show correct digit & slot.', 'Present marks show correct digit elsewhere.'], '#F5D042', true, true, 8, 4, true, false),
  ('sudoku-mini', 'Sudoku Mini', 'Tactile 4×4 speed grid.', 'logic', 'Fill the grid so every row, column, and 2×2 box has 1–4.', ARRAY['Tap a cell, then select a digit 1–4.', 'No duplicate digits per row, column, or box.', 'Solve fast for a speed multiplier.'], '#60A5FA', true, false, NULL, 5, true, false),
  ('number-wordle', 'Number Wordle', 'Deduce the hidden mathematical equation.', 'logic', 'Crack an 8-character valid arithmetic equation in 6 guesses.', ARRAY['Use digits and operators (+, -, *, =).', 'Every guess must be mathematically true.', 'Magenta marks exact slot matches.'], '#34D399', true, false, 6, 6, true, false),
  ('emoji-film', 'Emoji Film', 'Decode blockbuster cinema from raw symbols.', 'movies', 'Guess iconic Indian and global films from emoji storyboards.', ARRAY['Read the emoji clue strip.', 'Guess the movie title in up to 4 tries.', 'Unlock hints on missed attempts.'], '#F97316', true, true, 4, 7, true, false),
  ('film-link', 'Film Link', 'Connect actors and films in the fewest hops.', 'movies', 'Trace cast connections across cinema powered by TMDB metadata.', ARRAY['Link the start title/actor to the target.', 'Use fewer hops for a higher score.', 'TMDB metadata queries run server-side; posters load directly from TMDB CDN.'], '#FB7185', true, false, 6, 8, true, false),
  ('dialogue-guess', 'Dialogue Guess', 'Name the film from one unforgettable line.', 'movies', 'Identify legendary movie dialogues with escalating clues.', ARRAY['Read the featured quote.', 'Pick the matching film from the options or type it.', 'Answer on the first clue for max points.'], '#E879F9', true, false, 4, 9, true, false),
  ('song-guess', 'Song Guess', 'Spot the soundtrack from lyric fragments.', 'movies', 'Identify hit tracks from short lyric hooks and mood tags.', ARRAY['Inspect the opening lyric clue.', 'Reveal extra lines if needed (lower score).', 'Lock in the song title to win.'], '#38BDF8', true, false, 4, 10, true, false),
  ('flag-guess', 'Flag Guess', 'Read the colours. Call the nation.', 'world', 'Fast visual recognition across world flags.', ARRAY['Study the crisp flag canvas.', 'Select the correct country before the streak breaks.', 'Track your global accuracy.'], '#4ADE80', true, true, 1, 11, true, false),
  ('country-guess', 'Country Guess', 'Identify the nation from silhouette & stats.', 'world', 'Guess the country using region, capital clues, and shape.', ARRAY['Submit a country guess.', 'Check region & compass hints after each miss.', 'Nail it in 6 attempts or fewer.'], '#2DD4BF', true, false, 6, 12, true, false),
  ('higher-or-lower', 'Higher or Lower', 'Call the bigger number before the clock drops.', 'world', 'Compare populations, box office, and arena trivia metrics.', ARRAY['Compare the left baseline against the challenger.', 'Tap Higher or Lower.', 'Build the longest unbroken streak.'], '#FACC15', false, false, NULL, 13, true, false),
  ('memory-match', 'Memory Match', 'Clear the grid in minimal flips.', 'quick', 'Fast symbol-pair recall with move and time scoring.', ARRAY['Flip two cards per turn.', 'Match identical emblems to lock them open.', 'Fewer moves earns higher rank.'], '#A78BFA', false, false, NULL, 14, true, false),
  ('reaction-speed', 'Reaction Speed', 'Test your millisecond trigger discipline.', 'quick', 'Wait for the Neon Magenta flash and strike instantly across 5 rounds.', ARRAY['Click when the panel flashes Neon Magenta.', 'Early clicks trigger a false start.', 'Average reaction time across 5 rounds wins.'], '#FF2EA6', false, true, NULL, 15, true, false),
  ('would-you-rather', 'Would You Rather', 'Pick your side and see the arena split.', 'quick', 'Rapid-fire dilemmas with live split comparisons.', ARRAY['Pick between two tough options.', 'View the split breakdown after voting.', 'Debate your call with shareable cards.'], '#FB923C', false, false, NULL, 16, true, false)
ON CONFLICT (slug) DO UPDATE SET
  title = EXCLUDED.title,
  tagline = EXCLUDED.tagline,
  category = EXCLUDED.category,
  accent_color = EXCLUDED.accent_color,
  has_daily = EXCLUDED.has_daily,
  supports_multiplayer = EXCLUDED.supports_multiplayer,
  max_attempts = EXCLUDED.max_attempts,
  sort_order = EXCLUDED.sort_order;

INSERT INTO public.achievements (code, title, description, icon_key, points)
VALUES
  ('first_victory', 'First Blood', 'Win your first verified game in the Arena.', 'trophy', 50),
  ('streak_3', 'On Fire', 'Maintain a 3-day daily streak.', 'flame', 100),
  ('streak_7', 'Unstoppable', 'Maintain a 7-day daily streak.', 'crown', 250),
  ('reflex_elite', 'Trigger Discipline', 'Record an average reaction under 240 ms.', 'zap', 150),
  ('multiplayer_win', 'Room Champion', 'Win a verified multiplayer room match.', 'swords', 200),
  ('all_rounder', 'Arena Specialist', 'Play games across all 5 categories.', 'grid', 300)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.game_settings (key, value, description, is_public)
VALUES
  ('daily_reset_timezone', '"Asia/Kolkata"'::jsonb, 'Canonical timezone for daily puzzle resets', true),
  ('maintenance_mode', 'false'::jsonb, 'Toggle maintenance banner across public clients', true),
  ('multiplayer_enabled', 'true'::jsonb, 'Enable Realtime multiplayer rooms', true),
  ('guest_play_enabled', 'true'::jsonb, 'Allow single-player games without registration', true),
  ('leaderboard_max_limit', '50'::jsonb, 'Max rows returned by leaderboard endpoints', false)
ON CONFLICT (key) DO NOTHING;
