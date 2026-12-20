-- Seed default Jackaroo cardback in shop_items
INSERT INTO public.shop_items (id, category, name, description, price, badge, featured, games, hint_slug, status, sort_order)
VALUES (
  'jk-back-neon',
  'cardback',
  'Neon Card Back',
  'Default TRENDPLAY neon Jackaroo card back.',
  0,
  NULL,
  false,
  '{jackaroo}',
  NULL,
  'live',
  110
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  games = EXCLUDED.games,
  status = CASE WHEN public.shop_items.status = 'draft' THEN 'live' ELSE public.shop_items.status END;
