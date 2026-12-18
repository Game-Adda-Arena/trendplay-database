-- ============================================================================
-- GAMEADDA ARENA — Migration 003: Storage Buckets & Policies
-- Version: 20261218000003
-- ============================================================================

-- Public read-only game artwork bucket (WebP/AVIF/PNG/JPEG only; SVG blocked to prevent XSS)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'game-assets',
  'game-assets',
  true,
  2097152, -- 2 MB cap per asset for free-tier egress discipline
  ARRAY['image/webp', 'image/avif', 'image/png', 'image/jpeg']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Public read avatars scoped strictly to each player's own folder (<uid>/avatar.webp)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'player-avatars',
  'player-avatars',
  true,
  524288, -- 512 KB cap
  ARRAY['image/webp', 'image/avif', 'image/png', 'image/jpeg']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Drop old policies if re-running
DROP POLICY IF EXISTS game_assets_public_read ON storage.objects;
DROP POLICY IF EXISTS game_assets_admin_insert ON storage.objects;
DROP POLICY IF EXISTS game_assets_admin_update ON storage.objects;
DROP POLICY IF EXISTS game_assets_admin_delete ON storage.objects;
DROP POLICY IF EXISTS player_avatars_public_read ON storage.objects;
DROP POLICY IF EXISTS player_avatars_owner_insert ON storage.objects;
DROP POLICY IF EXISTS player_avatars_owner_update ON storage.objects;
DROP POLICY IF EXISTS player_avatars_owner_delete ON storage.objects;

-- game-assets policies: public read, admin-only write/delete
CREATE POLICY game_assets_public_read ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (bucket_id = 'game-assets');

CREATE POLICY game_assets_admin_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'game-assets'
    AND public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[])
  );

CREATE POLICY game_assets_admin_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'game-assets'
    AND public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[])
  )
  WITH CHECK (
    bucket_id = 'game-assets'
    AND public.has_admin_role(ARRAY['super_admin', 'admin', 'editor']::public.admin_role[])
  );

CREATE POLICY game_assets_admin_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'game-assets'
    AND public.has_admin_role(ARRAY['super_admin', 'admin']::public.admin_role[])
  );

-- player-avatars policies: public read, owner folder only (<auth.uid()>/...)
CREATE POLICY player_avatars_public_read ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (bucket_id = 'player-avatars');

CREATE POLICY player_avatars_owner_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'player-avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE POLICY player_avatars_owner_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'player-avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'player-avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE POLICY player_avatars_owner_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'player-avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
