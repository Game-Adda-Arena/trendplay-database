-- ============================================================================
-- GAMEADDA ARENA — Migration 001: Initial Schema, Constraints & Indexes
-- Version: 20261218000001
-- Timezone policy: All daily puzzle dates use Asia/Kolkata (IST)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- Enums
-- ----------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE public.game_category AS ENUM (
    'word',
    'logic',
    'movies',
    'world',
    'quick'
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.game_mode AS ENUM ('daily', 'practice', 'multiplayer');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.admin_role AS ENUM ('super_admin', 'admin', 'editor', 'moderator');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.room_status AS ENUM ('waiting', 'active', 'finished', 'cancelled');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.report_status AS ENUM ('open', 'reviewing', 'resolved', 'dismissed');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ----------------------------------------------------------------------------
-- Utility trigger: keep updated_at current
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- ----------------------------------------------------------------------------
-- Player Management
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text UNIQUE,
  display_name text NOT NULL DEFAULT 'Arena Player',
  avatar_url text,
  country_code char(2),
  is_guest boolean NOT NULL DEFAULT true,
  bio text CHECK (bio IS NULL OR char_length(bio) <= 180),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT username_format CHECK (
    username IS NULL OR username ~ '^[a-z0-9_]{3,24}$'
  ),
  CONSTRAINT display_name_length CHECK (
    char_length(display_name) BETWEEN 1 AND 32
  )
);

CREATE TABLE IF NOT EXISTS public.player_preferences (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  sound_enabled boolean NOT NULL DEFAULT true,
  reduced_motion boolean NOT NULL DEFAULT false,
  high_contrast boolean NOT NULL DEFAULT false,
  email_opt_in boolean NOT NULL DEFAULT false,
  timezone text NOT NULL DEFAULT 'Asia/Kolkata',
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- Game Management
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.games (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]{2,40}$'),
  title text NOT NULL CHECK (char_length(title) BETWEEN 2 AND 60),
  tagline text NOT NULL DEFAULT '' CHECK (char_length(tagline) <= 140),
  category public.game_category NOT NULL,
  description text NOT NULL DEFAULT '',
  instructions text[] NOT NULL DEFAULT '{}',
  accent_color text NOT NULL DEFAULT '#C5F36A' CHECK (accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  thumbnail_url text,
  hero_url text,
  has_daily boolean NOT NULL DEFAULT true,
  supports_multiplayer boolean NOT NULL DEFAULT false,
  max_attempts integer CHECK (max_attempts IS NULL OR max_attempts BETWEEN 1 AND 20),
  sort_order integer NOT NULL DEFAULT 100,
  is_active boolean NOT NULL DEFAULT true,
  is_featured boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.player_stats (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  games_played integer NOT NULL DEFAULT 0 CHECK (games_played >= 0),
  games_won integer NOT NULL DEFAULT 0 CHECK (games_won >= 0),
  total_score bigint NOT NULL DEFAULT 0 CHECK (total_score >= 0),
  best_score integer NOT NULL DEFAULT 0 CHECK (best_score >= 0),
  best_time_ms integer CHECK (best_time_ms IS NULL OR best_time_ms >= 0),
  last_played_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, game_id)
);

CREATE TABLE IF NOT EXISTS public.player_streaks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  current_streak integer NOT NULL DEFAULT 0 CHECK (current_streak >= 0),
  longest_streak integer NOT NULL DEFAULT 0 CHECK (longest_streak >= 0),
  last_completed_date date,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, game_id)
);

CREATE TABLE IF NOT EXISTS public.achievements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK (code ~ '^[a-z0-9_]{3,40}$'),
  title text NOT NULL,
  description text NOT NULL,
  icon_key text NOT NULL DEFAULT 'trophy',
  points integer NOT NULL DEFAULT 50 CHECK (points >= 0),
  game_id uuid REFERENCES public.games(id) ON DELETE SET NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.player_achievements (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  achievement_id uuid NOT NULL REFERENCES public.achievements(id) ON DELETE CASCADE,
  unlocked_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, achievement_id)
);

CREATE TABLE IF NOT EXISTS public.daily_puzzles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  puzzle_date date NOT NULL,
  puzzle_number integer,
  difficulty text NOT NULL DEFAULT 'standard' CHECK (difficulty IN ('easy', 'standard', 'hard')),
  -- Public safe data delivered to players (clues, prompts, board setup)
  public_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  -- Server-only secret answer data (NEVER exposed directly to clients)
  solution_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  solution_hash text,
  max_attempts integer CHECK (max_attempts IS NULL OR max_attempts BETWEEN 1 AND 20),
  is_published boolean NOT NULL DEFAULT false,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (game_id, puzzle_date)
);

CREATE TABLE IF NOT EXISTS public.game_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  daily_puzzle_id uuid REFERENCES public.daily_puzzles(id) ON DELETE SET NULL,
  mode public.game_mode NOT NULL DEFAULT 'practice',
  state_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  attempts_used integer NOT NULL DEFAULT 0 CHECK (attempts_used >= 0),
  is_completed boolean NOT NULL DEFAULT false,
  started_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '24 hours')
);

CREATE TABLE IF NOT EXISTS public.puzzle_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES public.game_sessions(id) ON DELETE CASCADE,
  user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  daily_puzzle_id uuid NOT NULL REFERENCES public.daily_puzzles(id) ON DELETE CASCADE,
  attempt_number integer NOT NULL CHECK (attempt_number >= 1),
  submission_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  evaluation_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_correct boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (session_id, attempt_number)
);

CREATE TABLE IF NOT EXISTS public.game_results (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key text UNIQUE,
  session_id uuid UNIQUE REFERENCES public.game_sessions(id) ON DELETE SET NULL,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  daily_puzzle_id uuid REFERENCES public.daily_puzzles(id) ON DELETE SET NULL,
  mode public.game_mode NOT NULL DEFAULT 'daily',
  puzzle_date date,
  won boolean NOT NULL DEFAULT false,
  score integer NOT NULL DEFAULT 0 CHECK (score >= 0 AND score <= 100000),
  attempts_used integer NOT NULL DEFAULT 1 CHECK (attempts_used >= 1),
  duration_ms integer CHECK (duration_ms IS NULL OR (duration_ms >= 0 AND duration_ms <= 3600000)),
  verified_server boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Enforce one verified daily result per player per game per IST date
CREATE UNIQUE INDEX IF NOT EXISTS idx_game_results_unique_daily
  ON public.game_results (user_id, game_id, puzzle_date)
  WHERE mode = 'daily' AND puzzle_date IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.game_content (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  content_type text NOT NULL CHECK (char_length(content_type) BETWEEN 2 AND 40),
  external_id text,
  title text NOT NULL,
  public_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  -- Secret fields (e.g. answers) separated from public_data
  secret_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- Multiplayer
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.multiplayer_rooms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_code char(6) NOT NULL UNIQUE CHECK (room_code ~ '^[A-Z0-9]{6}$'),
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  host_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status public.room_status NOT NULL DEFAULT 'waiting',
  max_players integer NOT NULL DEFAULT 4 CHECK (max_players BETWEEN 2 AND 8),
  current_round integer NOT NULL DEFAULT 0 CHECK (current_round >= 0),
  total_rounds integer NOT NULL DEFAULT 3 CHECK (total_rounds BETWEEN 1 AND 10),
  settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  started_at timestamptz,
  ended_at timestamptz,
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '6 hours'),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.room_players (
  room_id uuid NOT NULL REFERENCES public.multiplayer_rooms(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT 'Player',
  is_ready boolean NOT NULL DEFAULT false,
  is_host boolean NOT NULL DEFAULT false,
  score integer NOT NULL DEFAULT 0 CHECK (score >= 0),
  joined_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.game_rounds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.multiplayer_rooms(id) ON DELETE CASCADE,
  round_number integer NOT NULL CHECK (round_number >= 1),
  prompt_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  solution_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  active_turn_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz,
  UNIQUE (room_id, round_number)
);

CREATE TABLE IF NOT EXISTS public.game_moves (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.multiplayer_rooms(id) ON DELETE CASCADE,
  round_id uuid NOT NULL REFERENCES public.game_rounds(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  seq_number integer NOT NULL CHECK (seq_number >= 1),
  move_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_valid boolean NOT NULL DEFAULT true,
  score_delta integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (round_id, seq_number)
);

CREATE TABLE IF NOT EXISTS public.match_results (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL UNIQUE REFERENCES public.multiplayer_rooms(id) ON DELETE CASCADE,
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  winner_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  standings jsonb NOT NULL DEFAULT '[]'::jsonb,
  completed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.friend_challenges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  challenge_code char(8) NOT NULL UNIQUE CHECK (challenge_code ~ '^[A-Z0-9]{8}$'),
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  daily_puzzle_id uuid REFERENCES public.daily_puzzles(id) ON DELETE SET NULL,
  creator_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  opponent_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  creator_score integer CHECK (creator_score IS NULL OR creator_score >= 0),
  opponent_score integer CHECK (opponent_score IS NULL OR opponent_score >= 0),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'completed', 'expired')),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '48 hours'),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- Administration
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.admin_users (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  role public.admin_role NOT NULL DEFAULT 'editor',
  is_active boolean NOT NULL DEFAULT true,
  granted_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.puzzle_schedule (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
  daily_puzzle_id uuid NOT NULL REFERENCES public.daily_puzzles(id) ON DELETE CASCADE,
  scheduled_date date NOT NULL,
  status text NOT NULL DEFAULT 'scheduled' CHECK (status IN ('draft', 'scheduled', 'published', 'archived')),
  scheduled_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (game_id, scheduled_date)
);

CREATE TABLE IF NOT EXISTS public.game_settings (
  key text PRIMARY KEY CHECK (key ~ '^[a-z0-9_.-]{3,64}$'),
  value jsonb NOT NULL DEFAULT '{}'::jsonb,
  description text NOT NULL DEFAULT '',
  is_public boolean NOT NULL DEFAULT false,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.content_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  game_id uuid REFERENCES public.games(id) ON DELETE SET NULL,
  target_type text NOT NULL CHECK (target_type IN ('puzzle', 'profile', 'room', 'content', 'bug')),
  target_id text,
  reason text NOT NULL CHECK (char_length(reason) BETWEEN 5 AND 600),
  status public.report_status NOT NULL DEFAULT 'open',
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  resolution_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.admin_audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  admin_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  action text NOT NULL CHECK (char_length(action) BETWEEN 3 AND 80),
  entity_type text NOT NULL,
  entity_id text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- Performance Indexes
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_games_category_active ON public.games (category, sort_order) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_daily_puzzles_lookup ON public.daily_puzzles (game_id, puzzle_date) WHERE is_published = true;
CREATE INDEX IF NOT EXISTS idx_game_sessions_user_game ON public.game_sessions (user_id, game_id, started_at DESC);
CREATE INDEX IF NOT EXISTS idx_game_sessions_expires ON public.game_sessions (expires_at) WHERE is_completed = false;
CREATE INDEX IF NOT EXISTS idx_puzzle_attempts_session ON public.puzzle_attempts (session_id, attempt_number);
CREATE INDEX IF NOT EXISTS idx_game_results_leaderboard ON public.game_results (game_id, mode, puzzle_date, score DESC, duration_ms ASC) WHERE verified_server = true;
CREATE INDEX IF NOT EXISTS idx_game_results_user_recent ON public.game_results (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_player_stats_leaderboard ON public.player_stats (game_id, total_score DESC);
CREATE INDEX IF NOT EXISTS idx_game_content_lookup ON public.game_content (game_id, content_type) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_rooms_code_status ON public.multiplayer_rooms (room_code, status);
CREATE INDEX IF NOT EXISTS idx_room_players_user ON public.room_players (user_id);
CREATE INDEX IF NOT EXISTS idx_game_moves_room_created ON public.game_moves (room_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_content_reports_status ON public.content_reports (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON public.admin_audit_logs (created_at DESC);

-- ----------------------------------------------------------------------------
-- updated_at triggers
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles',
    'player_preferences',
    'games',
    'player_stats',
    'player_streaks',
    'daily_puzzles',
    'game_content',
    'multiplayer_rooms',
    'admin_users',
    'game_settings',
    'content_reports'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON public.%I;', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();',
      tbl, tbl
    );
  END LOOP;
END $$;
