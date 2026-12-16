-- ============================================================================
-- BATCH C: data/default_trust.lua
-- Universal core trust roster used whenever a job's Profiles/<JOB>.lua
-- has an empty PreferredTrusts list.
-- Rules:
--   1. Cornelia (always if active/available)
--   2. Monberaux (always if unlocked on character; never skipped for player jobs)
--   3. Koru-Moru (skipped if a real player in party is RDM)
--   4. Active Unity Leader by default (Sylvie (UC), Apururu (UC), Yoran-Oran (UC), etc.)
--   5. If player RDM is in party (skipping Koru-Moru), no player WHM is in party,
--      and active Unity Leader is NOT a healer Unity, summon Cherukiki (or Kupipi)
--   6. Fallback pool to fill open slots: Joachim -> Ulmia -> Qultada
-- ============================================================================

local DefaultTrust = {}

DefaultTrust.ALWAYS_CORE = {
    'Cornelia',
    'Monberaux',
}

DefaultTrust.UNITY_LEADERS = {
    'Sylvie (UC)',
    'Apururu (UC)',
    'Yoran-Oran (UC)',
    'Pieuje (UC)',
    'Invincible Shield',
    'Maat (UC)',
    'Aldo (UC)',
    'Jakoh Wahcondalo',
    'Flaviria (UC)',
    'Ayame (UC)',
}

DefaultTrust.HEALER_UNITY_LEADERS = {
    ['apururu (uc)']    = true,
    ['yoran-oran (uc)'] = true,
    ['pieuje (uc)']     = true,
}

DefaultTrust.HEALER_FALLBACKS = {
    'Cherukiki',
    'Kupipi',
}

DefaultTrust.FALLBACK_POOL = {
    'Joachim',
    'Ulmia',
    'Qultada',
}

return DefaultTrust
