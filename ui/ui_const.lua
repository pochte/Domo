-- ui_const.lua — layout constants, tabs, skins (loaded by UI.lua)
-- All values are written into the shared UI_C table.

UI_C = UI_C or {}
local C = UI_C

-- LAYOUT (all numbers are at scale 1.0)
-- Wider panel + taller rows so title/status/tabs/buttons do not overlap.
C.BASE_W = 350
C.TITLE_X, C.TITLE_Y, C.TITLE_H = 12, 8, 26
C.STRIP_Y, C.STRIP_W, C.STRIP_H = 36, 296, 8
C.HEADER_H, C.HEADER_GAP, C.SECTION_GAP = 18, 6, 6
-- Six tabs: 43px wide with 7px gap between each tab inside 320px width.
C.TAB_H, C.TAB_W, C.TAB_GAP = 22, 43, 7
C.JOB_SETTING_SLOTS = 64
C.MIN_H = 58                  -- height when minimized
C.BTN_W, C.BTN_H = 142, 22
C.COL_X = { 12, 166 }

C.ROW_Y0, C.ROW_STEP = 58, 28
C.COLS = 2
-- Title-row hit targets (from right edge of panel, scale 1.0)
C.CLOSE_X, C.MIN_X, C.STATUS_RIGHT = 22, 42, 52
-- Party slots: dismiss (up to 5) + names Domo has seen summoned.
C.PERSONAL_TRUST_SLOTS, C.PARTY_TRUST_SLOTS = 5, 16
C.FOOD_SLOTS = 20               -- inventory food buttons on the Food tab
C.CONFIRM_SECONDS = 4         -- Go Home needs a second click inside this time
C.DEFAULT_POS = { x = 40, y = 300 }
C.DEFAULT_ICON_POS = { x = 10, y = 200 }
C.ICON_SIZE = 48                  -- on-screen size of the Domo launcher icon
C.DRAG_THRESHOLD = 4
C.TIP_DELAY, C.TIP_WRAP, C.TIP_SIZE = 0.35, 38, 11

-- Six tabs (narrower pill width so all 6 fit cleanly inside 320px)
C.TAB_H, C.TAB_W, C.TAB_GAP = 22, 48, 2
C.TABS = { 'Controls', 'Trusts', 'Job', 'Utility', 'Zones', 'Settings' }
C.TAB_TIPS = {
    'Everyday controls for this character and the party.',
    'Party Trust Control: summon/dismiss trusts (leader acts; others ask in party).',
    'Food (top) + Job Settings (below): pick food, then job options for this character.',
    'Cleanup, Pharmacy, Gather Modes, and Crafting tools.',
    'Battle Zones: Abyssea, Escha, BCNM, NM Hunt, and Voidwalker.',
    'Domo settings: skin, UI scale, battle distance sliders, silence mode, save, reload, and Superwarp.',
}

-- Frame pieces. FFXIV's pieces have soft edges, so they hang slightly
-- outside the panel; FFXI's sit exactly on it.
C.SKINS = {
    { name = 'FFXI',  dir = 'ffxi',  top_h = 10, bottom_h = 8,  top_y = 0,  overhang = 0 },
    { name = 'FFXIV', dir = 'ffxiv', top_h = 21, bottom_h = 21, top_y = -7, overhang = 7 },
}

-- Where the visible part sits inside each texture (pixels), so a pill can
-- be sized by what you see rather than by the file's transparent padding.
C.PILL = { visw = 208, vish = 16, imgw = 256, imgh = 128 }   -- BarBG.png
C.FILL = { visw = 204, vish = 16, imgw = 204, imgh = 128 }   -- Bar.png

C.FALLBACK_PHRASES = {
    start = 'start', stop = 'stop', hold = 'hold', resume = 'resume',
    regroup = 'regroup', reset = 'reset', rebuff = 'rebuff', tnl = 'tnl',
    go_home = 'go home',
}
