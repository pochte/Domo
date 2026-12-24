-- ui_sections.lua — loads per-tab / per-group section files and builds SECTIONS
-- Loaded by UI.lua after helpers are placed in UI_H.
local H = UI_H or {}
local Run = H.Run
local NUKE_CYCLE = H.NUKE_CYCLE
local Trust_Slots = H.Trust_Slots
local Zone_Group = H.Zone_Group
local PERSONAL_TRUST_SLOTS = (UI_C and UI_C.PERSONAL_TRUST_SLOTS) or 5
local PARTY_TRUST_SLOTS = (UI_C and UI_C.PARTY_TRUST_SLOTS) or 16
local FOOD_SLOTS = (UI_C and UI_C.FOOD_SLOTS) or 20
local JOB_SETTING_SLOTS = (UI_C and UI_C.JOB_SETTING_SLOTS) or 64
local SEC = windower.addon_path .. 'ui/sections/'
-- Order matters only for load-time side effects; final SECTIONS order is set below.
dofile(SEC .. 'controls.lua')
dofile(SEC .. 'trusts.lua')
dofile(SEC .. 'job.lua')
dofile(SEC .. 'settings.lua')
dofile(SEC .. 'utility_cleanup.lua')
dofile(SEC .. 'utility_pharmacy.lua')
dofile(SEC .. 'utility_gather.lua')
dofile(SEC .. 'utility_battle.lua')
local function append(dst, src)
    for _, item in ipairs(src or {}) do
        dst[#dst + 1] = item
    end
end
-- Build ZONE_GROUPS for any code that still iterates the combined list.
ZONE_GROUPS = {}
append(ZONE_GROUPS, UI_ZONE_BATTLE)
if UI_ZONE_PHARMACY then ZONE_GROUPS[#ZONE_GROUPS + 1] = UI_ZONE_PHARMACY end
if UI_ZONE_GATHER then ZONE_GROUPS[#ZONE_GROUPS + 1] = UI_ZONE_GATHER end
-- SECTIONS in display order within each tab (tab number is on each section).
SECTIONS = {}
-- Controls sections are authored explicitly in sections/controls.lua so their
-- order and grouping stay predictable; do not regroup them by button labels here.
append(SECTIONS, UI_SEC_CONTROLS)
-- Mage-wide controls and the existing healer/pharmacy controls share one
-- Magic Options section. Impact and Magic Burst are global mage controls, not
-- per-job settings.
local ok_amb, BatchAMB = pcall(require, 'Logic/Combat/BatchAMB')
if not ok_amb then BatchAMB = nil end
local function Impact_Enabled()
    return settings and settings.job_impact_enabled == true or false
end
local function Set_Impact_Enabled(value)
    if settings then settings.job_impact_enabled = value and true or false end
    if BatchAMB and BatchAMB.set_impact then BatchAMB.set_impact(value) end
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
end
local magic_buttons = {
    { label = 'Buffs', toggle = 'buffs', active = function() return settings and settings.buffs_active end,
      tip = 'Turn buff maintenance on or off.' },
    { label = 'Rest', toggle = 'rest', active = function() return settings and settings.rest_active end,
      tip = 'Turn mage resting on or off.' },
}
if NUKE_CYCLE then magic_buttons[#magic_buttons + 1] = NUKE_CYCLE end
magic_buttons[#magic_buttons + 1] = {
    label = 'Impact: OFF',
    tip = 'Attempt Impact once during each valid magic-burst window when learned, off recast, and affordable. GearSwap handles the Twilight Cloak.',
    run = function() Set_Impact_Enabled(not Impact_Enabled()) end,
    active = Impact_Enabled,
    red_green_toggle = true,
    dynamic_label = function() return Impact_Enabled() and 'Impact: ON' or 'Impact: OFF' end,
}

-- Keep the existing pharmacy controls and healer handlers intact in this
-- section; only their grouping/title changes.
if UI_ZONE_PHARMACY then
    for i, button in ipairs(UI_ZONE_PHARMACY) do
        if not (i == 1 and button.cleanup_hdr == 'pharmacy') then
            magic_buttons[#magic_buttons + 1] = button
        end
    end
end
magic_buttons[#magic_buttons + 1] = {
    label = 'Healer: OFF',
    tip = 'ON: if you can heal, you heal the others in your party: Cure on any job that has it, Curing Waltz on main or sub DNC (COR/DNC too), Magic Fruit / Wild Carrot on BLU. Works with Domo stopped.',
    run = function() Run('healer') end,
    active = function() return Healer_On and Healer_On() end,
    dynamic_label = function()
        return (Healer_On and Healer_On()) and 'Healer: ON' or 'Healer: OFF'
    end,
}
magic_buttons[#magic_buttons + 1] = {
    label = 'Heal at: 70%',
    tip = 'Heal party members who drop below this HP %. Click to cycle 50 / 60 / 70 / 80 / 90. You only heal yourself below 40%.',
    run = function() Run('healer threshold') end,
    dynamic_label = function()
        return 'Heal at: ' .. tostring(Healer_Threshold and Healer_Threshold() or 70) .. '%'
    end,
}
table.insert(SECTIONS, 3, {
    tab = 1,
    title = 'CHARACTER: Magic Options',
    buttons = magic_buttons,
})
append(SECTIONS, UI_SEC_TRUSTS)            -- tab 2: Trusts
append(SECTIONS, UI_SEC_JOB)               -- tab 3: Job
-- Tab 4: Utility (Cleanup, Gather Modes, Crafting)
append(SECTIONS, UI_SEC_UTILITY_CLEANUP)
if UI_ZONE_GATHER then
    SECTIONS[#SECTIONS + 1] = {
        tab = 4,
        title = 'UTILITY: Gather Modes',
        buttons = UI_ZONE_GATHER,
    }
end
if UI_SEC_CRAFTING then
    UI_SEC_CRAFTING.tab = 4
    UI_SEC_CRAFTING.title = 'UTILITY: Crafting'
    SECTIONS[#SECTIONS + 1] = UI_SEC_CRAFTING
end
-- Tab 5: Battle Zones (each [+] group is its own section + Voidwalker)
for _, grp in ipairs(UI_ZONE_BATTLE or {}) do
    local title = 'BATTLE ZONES'
    local hdr_key = nil
    -- Zone_Group packs a [+] header as buttons[1]. Section title already acts as
    -- the one click to expand, so strip that inner header (stops double accordion).
    local buttons = {}
    for _, b in ipairs(grp or {}) do
        if b.cleanup_hdr and not hdr_key then
            hdr_key = b.cleanup_hdr
            local raw = tostring(b.label or ''):gsub('^%[%+%]%s*', ''):gsub('^%[%-%]%s*', '')
            if raw ~= '' then
                title = 'BATTLE ZONES: ' .. raw
            end
        else
            buttons[#buttons + 1] = b
        end
    end
    if #buttons == 0 then
        buttons = grp
    end
    -- Opening the section header should show these buttons (not require a second [+]).
    local cc = (H and H.cleanup_collapsed) or cleanup_collapsed
    if hdr_key and cc then
        cc[hdr_key] = true  -- start collapsed with the section
    end
    SECTIONS[#SECTIONS + 1] = {
        tab = 5,
        title = title,
        accordion_key = hdr_key,
        buttons = buttons,
    }
end
if UI_SEC_VOIDWALKER then
    UI_SEC_VOIDWALKER.tab = 5
    UI_SEC_VOIDWALKER.title = 'BATTLE ZONES: Voidwalker'
    SECTIONS[#SECTIONS + 1] = UI_SEC_VOIDWALKER
end
-- Tab 6: Settings (keep Superwarp on Tab 4 Utility)
for _, sec in ipairs(UI_SEC_SETTINGS or {}) do
    if sec.title and sec.title:lower():find('superwarp', 1, true) then
        sec.tab = 4
        sec.title = 'UTILITY: Superwarp'
    else
        sec.tab = 6
    end
    SECTIONS[#SECTIONS + 1] = sec
end
-- Pad dynamic slots (trust dismiss, food, job options)
for _, sec in ipairs(SECTIONS) do
    if sec.trusts == 'personal' then
        for _, slot in ipairs(Trust_Slots(PERSONAL_TRUST_SLOTS, false)) do
            sec.buttons[#sec.buttons + 1] = slot
        end
    elseif sec.trusts == 'party' then
        for _, slot in ipairs(Trust_Slots(PARTY_TRUST_SLOTS, false)) do
            sec.buttons[#sec.buttons + 1] = slot
        end
    elseif sec.foods then
        for _ = 1, FOOD_SLOTS do
            sec.buttons[#sec.buttons + 1] = {
                label = '',
                slot = true,
                food_slot = true,
                hidden = true,
                tip = 'Click to select this food. Domo will keep eating it.',
            }
        end
    elseif sec.job_settings then
        for _ = 1, JOB_SETTING_SLOTS do
            sec.buttons[#sec.buttons + 1] = {
                label = '',
                slot = true,
                job_slot = true,
                hidden = true,
                tip = '',
            }
        end
    end
end
