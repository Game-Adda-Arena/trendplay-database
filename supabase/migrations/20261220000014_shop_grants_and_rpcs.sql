-- Phase 6A.2: shop_grants & security-definer cosmetics RPCs

CREATE TABLE IF NOT EXISTS public.shop_grants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_id text NOT NULL REFERENCES public.shop_items(id) ON DELETE CASCADE,
  starts_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  granted_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  note text,
  source text NOT NULL CHECK (source IN ('admin', 'bulk', 'event')),
  seen_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT shop_grants_max_90d_check CHECK (expires_at > starts_at AND expires_at <= starts_at + interval '90 days')
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_shop_grants_active_user_item
  ON public.shop_grants (user_id, item_id)
  WHERE revoked_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_shop_grants_user_active
  ON public.shop_grants (user_id, expires_at)
  WHERE revoked_at IS NULL;

ALTER TABLE public.shop_grants ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_grants' AND policyname = 'own grants select') THEN
    CREATE POLICY "own grants select" ON public.shop_grants
      FOR SELECT USING (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'shop_grants' AND policyname = 'admin all shop_grants') THEN
    CREATE POLICY "admin all shop_grants" ON public.shop_grants
      FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.effective_items(p_uid uuid)
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT COALESCE(array_agg(DISTINCT item_id), ARRAY[]::text[])
  FROM (
    SELECT unnest(uc.owned) AS item_id
    FROM public.user_cosmetics uc
    WHERE uc.user_id = p_uid

    UNION

    SELECT sg.item_id
    FROM public.shop_grants sg
    WHERE sg.user_id = p_uid
      AND sg.revoked_at IS NULL
      AND sg.starts_at <= now()
      AND sg.expires_at > now()

    UNION

    SELECT si.id AS item_id
    FROM public.shop_items si
    WHERE si.global_free_until IS NOT NULL
      AND si.global_free_until > now()
      AND si.status IN ('live', 'retired')
  ) t;
$$;

CREATE OR REPLACE FUNCTION public.cosmetics_get()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_eff text[];
  v_owned text[];
  v_eq jsonb;
  v_marble text;
  v_board text;
  v_cardback text;
  v_notices text[] := ARRAY[]::text[];
  v_grants jsonb;
  v_changed boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object(
      'owned', '[]'::jsonb,
      'grants', '[]'::jsonb,
      'equipped', jsonb_build_object('marble', 'marble-neon', 'board', 'board-dark', 'cardback', 'jk-back-neon'),
      'notices', '[]'::jsonb,
      'serverNow', now()
    );
  END IF;

  INSERT INTO public.user_cosmetics (user_id, owned, equipped)
  VALUES (v_uid, ARRAY['marble-neon', 'board-dark'], '{"marble":"marble-neon","board":"board-dark","cardback":"jk-back-neon"}'::jsonb)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT owned, equipped INTO v_owned, v_eq
  FROM public.user_cosmetics
  WHERE user_id = v_uid;

  v_eff := public.effective_items(v_uid);
  v_marble := COALESCE(v_eq->>'marble', 'marble-neon');
  v_board := COALESCE(v_eq->>'board', 'board-dark');
  v_cardback := COALESCE(v_eq->>'cardback', 'jk-back-neon');

  IF v_marble <> 'marble-neon' AND NOT (v_marble = ANY(v_eff)) THEN
    v_notices := array_append(v_notices, 'Your ' || COALESCE((SELECT name FROM public.shop_items WHERE id = v_marble), v_marble) || ' trial ended. Switched to Neon Pulse.');
    v_marble := 'marble-neon';
    v_changed := true;
  END IF;

  IF v_board <> 'board-dark' AND NOT (v_board = ANY(v_eff)) THEN
    v_notices := array_append(v_notices, 'Your ' || COALESCE((SELECT name FROM public.shop_items WHERE id = v_board), v_board) || ' trial ended. Switched to Void Dark.');
    v_board := 'board-dark';
    v_changed := true;
  END IF;

  IF v_cardback <> 'jk-back-neon' AND NOT (v_cardback = ANY(v_eff)) THEN
    v_notices := array_append(v_notices, 'Your ' || COALESCE((SELECT name FROM public.shop_items WHERE id = v_cardback), v_cardback) || ' trial ended. Switched to Neon Card Back.');
    v_cardback := 'jk-back-neon';
    v_changed := true;
  END IF;

  v_eq := jsonb_build_object('marble', v_marble, 'board', v_board, 'cardback', v_cardback);

  IF v_changed THEN
    UPDATE public.user_cosmetics SET equipped = v_eq, updated_at = now() WHERE user_id = v_uid;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', sg.id,
    'item_id', sg.item_id,
    'expires_at', sg.expires_at,
    'seen', (sg.seen_at IS NOT NULL)
  )), '[]'::jsonb)
  INTO v_grants
  FROM public.shop_grants sg
  WHERE sg.user_id = v_uid
    AND sg.revoked_at IS NULL
    AND sg.starts_at <= now()
    AND sg.expires_at > now();

  UPDATE public.shop_grants
  SET seen_at = now()
  WHERE user_id = v_uid
    AND revoked_at IS NULL
    AND starts_at <= now()
    AND expires_at > now()
    AND seen_at IS NULL;

  RETURN jsonb_build_object(
    'owned', to_jsonb(COALESCE(v_owned, ARRAY[]::text[])),
    'grants', v_grants,
    'equipped', v_eq,
    'notices', to_jsonb(v_notices),
    'serverNow', now()
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.cosmetics_equip(p_item_id text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cat text;
  v_eff text[];
  v_eq jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT category INTO v_cat FROM public.shop_items WHERE id = p_item_id;
  IF v_cat IS NULL AND p_item_id = 'jk-back-neon' THEN
    v_cat := 'cardback';
  END IF;
  IF v_cat IS NULL OR v_cat = 'hint' THEN
    RAISE EXCEPTION 'Invalid equippable item: %', p_item_id;
  END IF;

  v_eff := public.effective_items(v_uid);
  IF p_item_id NOT IN ('marble-neon', 'board-dark', 'jk-back-neon') AND NOT (p_item_id = ANY(v_eff)) THEN
    RAISE EXCEPTION 'Item not owned or granted: %', p_item_id;
  END IF;

  INSERT INTO public.user_cosmetics (user_id, owned, equipped)
  VALUES (v_uid, ARRAY['marble-neon', 'board-dark'], '{"marble":"marble-neon","board":"board-dark","cardback":"jk-back-neon"}'::jsonb)
  ON CONFLICT (user_id) DO NOTHING;

  UPDATE public.user_cosmetics
  SET equipped = jsonb_set(COALESCE(equipped, '{}'::jsonb), ARRAY[v_cat], to_jsonb(p_item_id)),
      updated_at = now()
  WHERE user_id = v_uid
  RETURNING equipped INTO v_eq;

  RETURN jsonb_build_object('equipped', v_eq, 'serverNow', now());
END;
$$;

CREATE OR REPLACE FUNCTION public.grants_expire_sweep()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  r record;
  v_eff text[];
  v_eq jsonb;
  v_changed boolean;
  v_count integer := 0;
BEGIN
  FOR r IN
    SELECT DISTINCT sg.user_id, uc.equipped
    FROM public.shop_grants sg
    JOIN public.user_cosmetics uc ON uc.user_id = sg.user_id
    WHERE (sg.expires_at <= now() AND sg.expires_at >= now() - interval '2 hours')
       OR (sg.revoked_at IS NOT NULL AND sg.revoked_at >= now() - interval '2 hours')
  LOOP
    v_eff := public.effective_items(r.user_id);
    v_eq := r.equipped;
    v_changed := false;

    IF (v_eq->>'marble') IS NOT NULL AND (v_eq->>'marble') <> 'marble-neon' AND NOT ((v_eq->>'marble') = ANY(v_eff)) THEN
      v_eq := jsonb_set(v_eq, '{marble}', '"marble-neon"');
      v_changed := true;
    END IF;
    IF (v_eq->>'board') IS NOT NULL AND (v_eq->>'board') <> 'board-dark' AND NOT ((v_eq->>'board') = ANY(v_eff)) THEN
      v_eq := jsonb_set(v_eq, '{board}', '"board-dark"');
      v_changed := true;
    END IF;
    IF (v_eq->>'cardback') IS NOT NULL AND (v_eq->>'cardback') <> 'jk-back-neon' AND NOT ((v_eq->>'cardback') = ANY(v_eff)) THEN
      v_eq := jsonb_set(v_eq, '{cardback}', '"jk-back-neon"');
      v_changed := true;
    END IF;

    IF v_changed THEN
      UPDATE public.user_cosmetics SET equipped = v_eq, updated_at = now() WHERE user_id = r.user_id;
      v_count := v_count + 1;
    END IF;
  END LOOP;
  RETURN v_count;
END;
$$;
