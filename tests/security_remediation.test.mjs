import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const MIGRATION_007 = fs.readFileSync(
  path.resolve('D:\\Businesses\\Game-Adda\\Website\\gameadda-database\\supabase\\migrations\\20261219000007_security_and_integrity_remediation.sql'),
  'utf8'
);

test('P0.1: arbitrary-user is_admin(uuid) and is_room_member(uuid, uuid) are dropped and replaced with auth.uid()-only helpers', () => {
  assert.match(MIGRATION_007, /DROP FUNCTION IF EXISTS public\.is_admin\(uuid\);/);
  assert.match(MIGRATION_007, /DROP FUNCTION IF EXISTS public\.is_room_member\(uuid, uuid\);/);
  assert.match(MIGRATION_007, /CREATE OR REPLACE FUNCTION public\.is_admin\(\)/);
  assert.match(MIGRATION_007, /CREATE OR REPLACE FUNCTION public\.is_room_member\(target_room_id uuid\)/);
});

test('P0.2: profiles_update_own is non-recursive and id/is_guest are protected by column grants + trigger', () => {
  const policyMatch = MIGRATION_007.match(/CREATE POLICY profiles_update_own[\s\S]*?;/);
  assert.ok(policyMatch, 'profiles_update_own policy must exist');
  assert.doesNotMatch(policyMatch[0], /FROM public\.profiles/i);
  assert.match(MIGRATION_007, /REVOKE INSERT, UPDATE, DELETE ON public\.profiles FROM anon, authenticated;/);
  assert.match(MIGRATION_007, /GRANT UPDATE \(username, display_name, avatar_url, country_code, bio\) ON public\.profiles TO authenticated;/);
  assert.match(MIGRATION_007, /CREATE TRIGGER trg_profiles_protect_immutable/);
});

test('P0.3: join_multiplayer_room_atomic blocks new joins on active matches and preserves reconnect state', () => {
  const fnMatch = MIGRATION_007.match(/CREATE OR REPLACE FUNCTION public\.join_multiplayer_room_atomic[\s\S]*?\$\$;/);
  assert.ok(fnMatch, 'join_multiplayer_room_atomic must exist');
  assert.match(fnMatch[0], /IF v_room\.status <> 'waiting' THEN[\s\S]*?'MATCH_ALREADY_STARTED'/);
  assert.match(fnMatch[0], /IF v_exists THEN[\s\S]*?UPDATE public\.room_players[\s\S]*?SET last_seen_at = now\(\)/);
  assert.match(MIGRATION_007, /REVOKE ALL ON FUNCTION public\.join_multiplayer_room_atomic\(text, uuid, text\) FROM PUBLIC, anon, authenticated;/);
});

test('P0.4 + P1.7-P1.9: enter_matchmaking_atomic validates params, uses bounded cleanup, deterministic order, and atomic transaction', () => {
  const fnMatch = MIGRATION_007.match(/CREATE OR REPLACE FUNCTION public\.enter_matchmaking_atomic[\s\S]*?\$\$;/);
  assert.ok(fnMatch, 'enter_matchmaking_atomic must exist');
  assert.match(fnMatch[0], /p_max_players < 2 OR p_max_players > 4/);
  assert.match(fnMatch[0], /p_total_rounds < 1 OR p_total_rounds > 5/);
  assert.match(fnMatch[0], /LIMIT 100\s+FOR UPDATE SKIP LOCKED/);
  assert.match(fnMatch[0], /ORDER BY q\.joined_at ASC, q\.id ASC/);
  assert.match(fnMatch[0], /INSERT INTO public\.multiplayer_rooms/);
  assert.match(fnMatch[0], /INSERT INTO public\.room_players/);
  assert.match(fnMatch[0], /INSERT INTO public\.game_rounds/);
  assert.match(fnMatch[0], /SET status = 'matched', matched_room_id = v_room_id/);
  assert.match(MIGRATION_007, /REVOKE ALL ON FUNCTION public\.enter_matchmaking_atomic\(uuid, uuid, integer, integer, jsonb, jsonb\) FROM PUBLIC, anon, authenticated;/);
  assert.match(MIGRATION_007, /GRANT EXECUTE ON FUNCTION public\.enter_matchmaking_atomic\(uuid, uuid, integer, integer, jsonb, jsonb\) TO service_role;/);
});

test('P1.5 + P1.6: composite FK on game_moves(round_id, room_id) and active_turn_user_id membership trigger', () => {
  assert.match(MIGRATION_007, /ADD CONSTRAINT uq_game_rounds_id_room UNIQUE \(id, room_id\)/);
  assert.match(MIGRATION_007, /ADD CONSTRAINT fk_game_moves_round_room\s+FOREIGN KEY \(round_id, room_id\)\s+REFERENCES public\.game_rounds \(id, room_id\)/);
  assert.match(MIGRATION_007, /CREATE TRIGGER trg_game_rounds_validate_turn/);
});

test('P1.10 + P1.11: sensitive tables revoke anon privileges, anon public policies avoid is_admin(), and no pgcrypto schema dependency', () => {
  for (const tbl of ['daily_puzzles', 'game_content', 'admin_users', 'admin_audit_logs', 'puzzle_schedule', 'game_rounds', 'matchmaking_queue']) {
    assert.match(MIGRATION_007, new RegExp(`REVOKE ALL ON public\\.${tbl} FROM anon;`));
  }
  assert.match(MIGRATION_007, /CREATE POLICY games_anon_read ON public\.games[\s\S]*?FOR SELECT TO anon[\s\S]*?USING \(is_active = true\);/);
  assert.match(MIGRATION_007, /CREATE POLICY achievements_anon_read ON public\.achievements[\s\S]*?FOR SELECT TO anon[\s\S]*?USING \(is_active = true\);/);
  assert.match(MIGRATION_007, /CREATE POLICY game_settings_anon_read ON public\.game_settings[\s\S]*?FOR SELECT TO anon[\s\S]*?USING \(is_public = true\);/);
  assert.doesNotMatch(MIGRATION_007, /gen_random_bytes/);
});
