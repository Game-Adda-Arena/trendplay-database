-- Allow 'avatar' category in shop_items and seed 8 custom avatars
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_category_check;
ALTER TABLE public.shop_items
  ADD CONSTRAINT shop_items_category_check CHECK (category IN ('marble', 'board', 'hint', 'cardback', 'avatar'));

INSERT INTO public.shop_items (id, category, name, description, price, badge, featured, games, hint_slug, status, sort_order) VALUES
  ('avatar-neon-fox', 'avatar', 'Neon Fox', 'Default cyber fox avatar.', 0, NULL, false, '{all}', NULL, 'live', 120),
  ('avatar-cyber-bolt', 'avatar', 'Cyber Bolt', 'High-voltage neon avatar.', 120, 'New', false, '{all}', NULL, 'live', 130),
  ('avatar-arena-crown', 'avatar', 'Arena Crown', 'Royal champion avatar.', 200, 'Hot', false, '{all}', NULL, 'live', 140),
  ('avatar-pixel-dragon', 'avatar', 'Pixel Dragon', 'Arcade dragon avatar.', 180, NULL, false, '{all}', NULL, 'live', 150),
  ('avatar-rocket-ace', 'avatar', 'Rocket Ace', 'Speedrunner rocket avatar.', 150, NULL, false, '{all}', NULL, 'live', 160),
  ('avatar-shadow-ninja', 'avatar', 'Shadow Ninja', 'Stealth cyber ninja avatar.', 220, 'Popular', false, '{all}', NULL, 'live', 170),
  ('avatar-cosmic-star', 'avatar', 'Cosmic Star', 'Galactic starlight avatar.', 160, NULL, false, '{all}', NULL, 'live', 180),
  ('avatar-game-pad', 'avatar', 'Retro Pad', 'Classic neon controller avatar.', 120, NULL, false, '{all}', NULL, 'live', 190)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  price = EXCLUDED.price,
  status = CASE WHEN public.shop_items.status = 'draft' THEN 'live' ELSE public.shop_items.status END;
