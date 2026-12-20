-- Phase 6A.3: Support report columns & shop-art / shop-banners storage buckets

ALTER TABLE public.content_reports
  ALTER COLUMN reporter_user_id DROP NOT NULL;

ALTER TABLE public.content_reports
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS page_url text,
  ADD COLUMN IF NOT EXISTS user_agent text,
  ADD COLUMN IF NOT EXISTS source text CHECK (source IS NULL OR source IN ('footer', 'contact', 'game', 'shop')),
  ADD COLUMN IF NOT EXISTS game_slug text,
  ADD COLUMN IF NOT EXISTS admin_note text;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('shop-art', 'shop-art', true, 307200, ARRAY['image/png', 'image/jpeg', 'image/webp']),
  ('shop-banners', 'shop-banners', true, 819200, ARRAY['image/png', 'image/jpeg', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'public read shop buckets') THEN
    CREATE POLICY "public read shop buckets" ON storage.objects
      FOR SELECT USING (bucket_id IN ('shop-art', 'shop-banners'));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'admin write shop buckets') THEN
    CREATE POLICY "admin write shop buckets" ON storage.objects
      FOR ALL USING (bucket_id IN ('shop-art', 'shop-banners') AND public.is_admin())
      WITH CHECK (bucket_id IN ('shop-art', 'shop-banners') AND public.is_admin());
  END IF;
END $$;
