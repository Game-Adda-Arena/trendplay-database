-- ============================================================================
-- GAMEADDA ARENA — Migration 004: Security Hardening & Account-Linking Trigger
-- Version: 20261218000004
-- Safe, additive migration addressing Phase 2 pre-launch audit findings.
-- ============================================================================

-- 1. Account-linking trigger: flip profiles.is_guest -> false when an anonymous
--    user upgrades to an Email / Google OAuth account on auth.users UPDATE.
CREATE OR REPLACE FUNCTION public.handle_auth_user_linked()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF COALESCE(OLD.is_anonymous, true) = true AND COALESCE(NEW.is_anonymous, false) = false THEN
    UPDATE public.profiles
    SET
      is_guest = false,
      updated_at = now()
    WHERE id = NEW.id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_linked ON auth.users;
CREATE TRIGGER on_auth_user_linked
  AFTER UPDATE OF is_anonymous ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_auth_user_linked();

-- 2. Lock down SECURITY DEFINER helper RPC execution privileges so arbitrary
--    clients cannot probe admin/membership UUIDs via PostgREST /rpc/*.
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.handle_auth_user_linked() FROM PUBLIC;

REVOKE ALL ON FUNCTION public.is_admin(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_admin(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.has_admin_role(public.admin_role[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_admin_role(public.admin_role[]) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.is_room_member(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_room_member(uuid, uuid) TO authenticated, service_role;

-- 3. Prevent concurrent duplicate daily sessions per player per puzzle.
CREATE UNIQUE INDEX IF NOT EXISTS idx_game_sessions_unique_daily
  ON public.game_sessions (user_id, daily_puzzle_id)
  WHERE mode = 'daily' AND user_id IS NOT NULL AND daily_puzzle_id IS NOT NULL;

-- 4. Add room expiry index for low-cost cleanup jobs.
CREATE INDEX IF NOT EXISTS idx_rooms_expires_at
  ON public.multiplayer_rooms (expires_at)
  WHERE status IN ('waiting', 'active');

-- 5. Block unsafe avatar URL schemes (e.g., javascript:, data:).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'profiles_avatar_url_https'
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_avatar_url_https
      CHECK (
        avatar_url IS NULL
        OR (char_length(avatar_url) <= 500 AND avatar_url ~ '^https://')
      );
  END IF;
END $$;

-- 6. Prevent authenticated users from spoofing pre-resolved content reports.
DROP POLICY IF EXISTS content_reports_insert_authenticated ON public.content_reports;
CREATE POLICY content_reports_insert_authenticated ON public.content_reports
  FOR INSERT TO authenticated
  WITH CHECK (
    reporter_user_id = auth.uid()
    AND status = 'open'
    AND reviewed_by IS NULL
    AND resolution_note IS NULL
  );

-- 7. Tighten player-avatars folder depth (allow only <uid>/<filename>, prevent nested spam).
DROP POLICY IF EXISTS player_avatars_owner_insert ON storage.objects;
DROP POLICY IF EXISTS player_avatars_owner_update ON storage.objects;

CREATE POLICY player_avatars_owner_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'player-avatars'
    AND array_length(storage.foldername(name), 1) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE POLICY player_avatars_owner_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'player-avatars'
    AND array_length(storage.foldername(name), 1) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'player-avatars'
    AND array_length(storage.foldername(name), 1) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
