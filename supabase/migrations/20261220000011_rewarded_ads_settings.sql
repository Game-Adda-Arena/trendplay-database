-- ============================================================================
-- TRENDPLAY — Phase 3: Rewarded Ads (H5 Games Ads) Public Settings
-- ============================================================================

INSERT INTO public.game_settings (key, value, description, is_public)
VALUES (
  'rewarded_ads',
  '{"enabled": false, "adClientId": "", "adSlotId": "", "rewardCoins": 20, "dailyLimit": 5, "cooldownSec": 60}'::jsonb,
  'Google AdSense H5 Games Ads rewarded configuration',
  true
)
ON CONFLICT (key) DO UPDATE SET
  value = jsonb_build_object(
    'enabled', COALESCE((public.game_settings.value->>'enabled')::boolean, false),
    'adClientId', COALESCE(public.game_settings.value->>'adClientId', ''),
    'adSlotId', COALESCE(public.game_settings.value->>'adSlotId', ''),
    'rewardCoins', COALESCE((public.game_settings.value->>'rewardCoins')::int, 20),
    'dailyLimit', COALESCE((public.game_settings.value->>'dailyLimit')::int, 5),
    'cooldownSec', COALESCE((public.game_settings.value->>'cooldownSec')::int, 60)
  ),
  is_public = true;
