-- Seed Word Ladder Hint & Universal Game Hint in shop_items
INSERT INTO public.shop_items (id, category, name, description, price, hint_slug, badge, featured, games, status, sort_order)
VALUES
  ('hint-word-ladder', 'hint', 'Word Ladder Hint', '+1 Hint token for Word Ladder.', 40, 'word-ladder', NULL, false, '{word-ladder}', 'live', 65),
  ('hint-universal', 'hint', 'Universal Game Hint', '+1 Hint token usable in all 14 puzzle & quiz games.', 50, 'universal', 'Popular', true, '{all}', 'live', 55)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  price = EXCLUDED.price,
  hint_slug = EXCLUDED.hint_slug,
  badge = EXCLUDED.badge,
  featured = EXCLUDED.featured,
  games = EXCLUDED.games,
  status = 'live',
  updated_at = now();
