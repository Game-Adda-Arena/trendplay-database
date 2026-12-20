-- Phase 6A.1: Expand shop_items catalog & create shop_banners

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_category_check;
ALTER TABLE public.shop_items
  ADD CONSTRAINT shop_items_category_check CHECK (category IN ('marble', 'board', 'hint', 'cardback'));

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_id_format_check;
ALTER TABLE public.shop_items
  ADD CONSTRAINT shop_items_id_format_check CHECK (id ~ '^[a-z0-9][a-z0-9-]{2,48}$');

ALTER TABLE public.shop_items
  ADD COLUMN IF NOT EXISTS name text NOT NULL DEFAULT 'Item',
  ADD COLUMN IF NOT EXISTS description text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS price integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS sale_price integer,
  ADD COLUMN IF NOT EXISTS sale_ends_at timestamptz,
  ADD COLUMN IF NOT EXISTS image_path text,
  ADD COLUMN IF NOT EXISTS badge text,
  ADD COLUMN IF NOT EXISTS featured boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS daily_offer boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS games text[] NOT NULL DEFAULT '{all}',
  ADD COLUMN IF NOT EXISTS hint_slug text,
  ADD COLUMN IF NOT EXISTS style jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS global_free_until timestamptz,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'draft',
  ADD COLUMN IF NOT EXISTS starts_at timestamptz,
  ADD COLUMN IF NOT EXISTS ends_at timestamptz,
  ADD COLUMN IF NOT EXISTS sort_order integer NOT NULL DEFAULT 100,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_name_len_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_name_len_check CHECK (char_length(name) BETWEEN 2 AND 40);

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_desc_len_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_desc_len_check CHECK (char_length(description) <= 120);

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_price_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_price_check CHECK (price BETWEEN 0 AND 100000);

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_sale_price_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_sale_price_check CHECK (sale_price IS NULL OR (sale_price BETWEEN 0 AND 100000 AND sale_price < price));

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_badge_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_badge_check CHECK (badge IS NULL OR badge IN ('New', 'Hot', 'Limited', 'Popular', 'Festival'));

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_status_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_status_check CHECK (status IN ('draft', 'live', 'hidden', 'retired'));

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_window_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_window_check CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at);

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_hint_slug_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_hint_slug_check CHECK (hint_slug IS NULL OR category = 'hint');

-- Validate games array values
CREATE OR REPLACE FUNCTION public.validate_shop_item_row()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  g text;
BEGIN
  IF NEW.games IS NULL OR array_length(NEW.games, 1) IS NULL THEN
    NEW.games := ARRAY['all'];
  END IF;
  FOREACH g IN ARRAY NEW.games LOOP
    IF g <> 'all' AND NOT EXISTS (SELECT 1 FROM public.games WHERE slug = g) THEN
      RAISE EXCEPTION 'Unknown game slug in shop_items.games: %', g;
    END IF;
  END LOOP;
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_shop_item_row ON public.shop_items;
CREATE TRIGGER trg_validate_shop_item_row
  BEFORE INSERT OR UPDATE ON public.shop_items
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_shop_item_row();

-- Seed the 10 built-in items as live
INSERT INTO public.shop_items (id, category, name, description, price, badge, featured, games, hint_slug, status, sort_order) VALUES
  ('marble-neon', 'marble', 'Neon Pulse', 'Default TRENDPLAY neon glow style.', 0, NULL, false, '{all}', NULL, 'live', 10),
  ('marble-gold', 'marble', 'Royal Gold', '24K metallic gold marble skin.', 150, 'Hot', true, '{all}', NULL, 'live', 20),
  ('marble-fire', 'marble', 'Blaze Fire', 'Sunset flame trail marble skin.', 250, 'New', true, '{all}', NULL, 'live', 30),
  ('marble-emoji', 'marble', 'Arena Emoji', 'Playful emoji-style tokens.', 300, NULL, false, '{all}', NULL, 'live', 40),
  ('board-dark', 'board', 'Void Dark', 'Signature deep black arena surface.', 0, NULL, false, '{all}', NULL, 'live', 50),
  ('board-cyber', 'board', 'Cyber Neon', 'High-contrast cyan & magenta grid glow.', 200, 'Hot', true, '{all}', NULL, 'live', 60),
  ('board-wood', 'board', 'Classic Wood', 'Warm tournament walnut accent.', 250, NULL, false, '{all}', NULL, 'live', 70),
  ('hint-shabd-guess', 'hint', 'Shabd Guess Hint', '+1 Hint token for Shabd Guess.', 40, 'Popular', false, '{shabd-guess}', 'shabd-guess', 'live', 80),
  ('hint-lock-code', 'hint', 'Lock Code Hint', '+1 Hint token for Lock Code.', 40, NULL, false, '{lock-code}', 'lock-code', 'live', 90),
  ('hint-emoji-film', 'hint', 'Emoji Film Hint', '+1 Hint token for Emoji Film.', 40, NULL, false, '{emoji-film}', 'emoji-film', 'live', 100)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  price = EXCLUDED.price,
  badge = COALESCE(public.shop_items.badge, EXCLUDED.badge),
  featured = EXCLUDED.featured,
  games = EXCLUDED.games,
  hint_slug = EXCLUDED.hint_slug,
  status = CASE WHEN public.shop_items.status = 'draft' THEN 'live' ELSE public.shop_items.status END;

-- Allow cardback in user_cosmetics trigger
ALTER TABLE public.user_cosmetics
  ALTER COLUMN equipped SET DEFAULT '{"marble":"marble-neon","board":"board-dark","cardback":"jk-back-neon"}'::jsonb;

CREATE OR REPLACE FUNCTION public.validate_user_cosmetics()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  item_id text;
  eq_marble text;
  eq_board text;
  eq_cardback text;
BEGIN
  IF NEW.owned IS NOT NULL THEN
    FOREACH item_id IN ARRAY NEW.owned LOOP
      IF NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = item_id) THEN
        RAISE EXCEPTION 'Invalid shop item id in owned: %', item_id;
      END IF;
    END LOOP;
  END IF;

  eq_marble := COALESCE(NEW.equipped->>'marble', 'marble-neon');
  eq_board := COALESCE(NEW.equipped->>'board', 'board-dark');
  eq_cardback := COALESCE(NEW.equipped->>'cardback', 'jk-back-neon');

  IF NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = eq_marble AND category = 'marble') THEN
    RAISE EXCEPTION 'Invalid equipped marble id: %', eq_marble;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = eq_board AND category = 'board') THEN
    RAISE EXCEPTION 'Invalid equipped board id: %', eq_board;
  END IF;
  IF eq_cardback <> 'jk-back-neon' AND NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = eq_cardback AND category = 'cardback') THEN
    RAISE EXCEPTION 'Invalid equipped cardback id: %', eq_cardback;
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- RLS on shop_items
ALTER TABLE public.shop_items ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_items' AND policyname = 'public read live or retired shop_items') THEN
    CREATE POLICY "public read live or retired shop_items" ON public.shop_items
      FOR SELECT USING (
        status = 'retired'
        OR (
          status = 'live'
          AND (starts_at IS NULL OR starts_at <= now())
          AND (ends_at IS NULL OR ends_at > now())
        )
      );
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_items' AND policyname = 'admin all shop_items') THEN
    CREATE POLICY "admin all shop_items" ON public.shop_items
      FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());
  END IF;
END $$;

-- Shop Banners
CREATE TABLE IF NOT EXISTS public.shop_banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL CHECK (char_length(title) BETWEEN 2 AND 80),
  subtitle text NOT NULL DEFAULT '' CHECK (char_length(subtitle) <= 160),
  image_path text NOT NULL,
  item_id text REFERENCES public.shop_items(id) ON DELETE SET NULL,
  starts_at timestamptz,
  ends_at timestamptz,
  sort_order integer NOT NULL DEFAULT 100,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'live', 'hidden')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT shop_banners_window_check CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at)
);

ALTER TABLE public.shop_banners ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_banners' AND policyname = 'public read live shop_banners') THEN
    CREATE POLICY "public read live shop_banners" ON public.shop_banners
      FOR SELECT USING (
        status = 'live'
        AND (starts_at IS NULL OR starts_at <= now())
        AND (ends_at IS NULL OR ends_at > now())
      );
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_banners' AND policyname = 'admin all shop_banners') THEN
    CREATE POLICY "admin all shop_banners" ON public.shop_banners
      FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());
  END IF;
END $$;
