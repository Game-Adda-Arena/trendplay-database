-- Phase 7: Admin-managed blog posts with public read for published articles

CREATE TABLE IF NOT EXISTS public.blog_posts (
  slug text PRIMARY KEY CHECK (slug ~ '^[a-z0-9][a-z0-9-]{2,80}$'),
  title text NOT NULL CHECK (char_length(title) BETWEEN 4 AND 160),
  description text NOT NULL DEFAULT '' CHECK (char_length(description) <= 320),
  category text NOT NULL DEFAULT 'Guides' CHECK (category IN ('Strategy', 'How to Play', 'Guides', 'News')),
  cover_slug text NOT NULL DEFAULT 'shabd-guess',
  read_minutes integer NOT NULL DEFAULT 4 CHECK (read_minutes BETWEEN 1 AND 30),
  related_games text[] NOT NULL DEFAULT '{}',
  body text NOT NULL DEFAULT '',
  published boolean NOT NULL DEFAULT true,
  published_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_blog_posts_published_at ON public.blog_posts (published, published_at DESC);

ALTER TABLE public.blog_posts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read published blog posts" ON public.blog_posts;
CREATE POLICY "Public read published blog posts"
  ON public.blog_posts FOR SELECT
  USING (published = true);

DROP POLICY IF EXISTS "Admins manage blog posts" ON public.blog_posts;
CREATE POLICY "Admins manage blog posts"
  ON public.blog_posts FOR ALL
  USING (public.is_admin())
  WITH CHECK (public.is_admin());
