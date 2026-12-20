-- Per-account shop cosmetics (owned items & equipped marble/board)
CREATE TABLE IF NOT EXISTS public.shop_items (
  id text PRIMARY KEY,
  category text NOT NULL CHECK (category IN ('marble', 'board', 'hint'))
);

INSERT INTO public.shop_items (id, category) VALUES
  ('marble-neon', 'marble'),
  ('marble-gold', 'marble'),
  ('marble-fire', 'marble'),
  ('marble-emoji', 'marble'),
  ('board-dark', 'board'),
  ('board-cyber', 'board'),
  ('board-wood', 'board'),
  ('hint-shabd-guess', 'hint'),
  ('hint-lock-code', 'hint'),
  ('hint-emoji-film', 'hint')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.user_cosmetics (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  owned text[] NOT NULL DEFAULT '{}',
  equipped jsonb NOT NULL DEFAULT '{"marble":"marble-neon","board":"board-dark"}'::jsonb,
  hints jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_cosmetics ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_cosmetics' AND policyname = 'own row select') THEN
    CREATE POLICY "own row select" ON public.user_cosmetics FOR SELECT USING (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_cosmetics' AND policyname = 'own row insert') THEN
    CREATE POLICY "own row insert" ON public.user_cosmetics FOR INSERT WITH CHECK (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_cosmetics' AND policyname = 'own row update') THEN
    CREATE POLICY "own row update" ON public.user_cosmetics FOR UPDATE USING (auth.uid() = user_id);
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.validate_user_cosmetics()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  item_id text;
  eq_marble text;
  eq_board text;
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

  IF NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = eq_marble AND category = 'marble') THEN
    RAISE EXCEPTION 'Invalid equipped marble id: %', eq_marble;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.shop_items WHERE id = eq_board AND category = 'board') THEN
    RAISE EXCEPTION 'Invalid equipped board id: %', eq_board;
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_user_cosmetics ON public.user_cosmetics;
CREATE TRIGGER trg_validate_user_cosmetics
  BEFORE INSERT OR UPDATE ON public.user_cosmetics
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_user_cosmetics();
