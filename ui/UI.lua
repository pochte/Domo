-- UI
-- A clickable button panel drawn with the same assets as XivBar (the dark
-- pill, the hover glow, the frame pieces), kept in ui/assets.
--
-- Five tabs:
--   Controls   everyday controls: party commands, toggles, modes, targeting
--   Trusts     Party Trust Control: summon/dismiss trusts
--   Job        food + job settings for this character
--   Utility    zones, chests, cleanup, NM Hunt, field tools
--   Settings   Domo itself: skin, radius, debug, save, reload, permissions, Superwarp
--
-- The "-" in the corner minimizes the panel to its title and status; the x
-- hides it. Click the status ("STOPPED" / "RUNNING") to start or stop this
-- character. Section headers collapse when clicked.
--
-- Buttons that cycle (Role, Magic Burst, Skillchain, Skin) move to the next option
-- on every left click; right-click does nothing.
-- Buttons that only the real party leader can use are dimmed and greyed when
-- you are not the leader; hover them to see why.
-- Hover any button or tab for a description (a floating tooltip).
--
--   //domo ui                      show / hide the panel
--   //domo ui reset                default spot, size and skin
--   //domo ui skin ffxi|ffxiv      pick a skin from chat
-- Drag it by grabbing it anywhere. Mouse wheel over it resizes it.
-- Position, size, skin, tab, collapsed sections and shown/hidden are
-- remembered in data/ui_pos.txt.
--
-- Split layout:
--   ui/ui_const.lua              layout numbers, tabs, skins
--   ui/ui_sections.lua           thin assembler (loads sections/*)
--   ui/sections/controls.lua     Controls tab
--   ui/sections/trusts.lua       Trusts tab
--   ui/sections/job.lua          Job / Food tab
----   ui/sections/settings.lua     Settings tab
--   ui/sections/utility_cleanup.lua   Utility: Trash / Sell / Trade
--   ui/sections/utility_pharmacy.lua  Utility: Pharmacy
--   ui/sections/utility_gather.lua    Utility: Gather Mode
--   ui/sections/utility_battle.lua    Utility: Battle Zones + Voidwalker
--   ui/UI.lua                    helpers, state, draw, input, Create (this file)
local texts = require('texts')
local images = require('images')
local UI_PATH = windower.addon_path .. 'ui/'
dofile(UI_PATH .. 'ui_const.lua')
-- Pull constants into locals for readable engine code
local C = UI_C
local BASE_W = C.BASE_W
local TITLE_X, TITLE_Y, TITLE_H = C.TITLE_X, C.TITLE_Y, C.TITLE_H
local STRIP_Y, STRIP_W, STRIP_H = C.STRIP_Y, C.STRIP_W, C.STRIP_H
local HEADER_H, HEADER_GAP, SECTION_GAP = C.HEADER_H, C.HEADER_GAP, C.SECTION_GAP
local TAB_H, TAB_W, TAB_GAP = C.TAB_H, C.TAB_W, C.TAB_GAP
local JOB_SETTING_SLOTS = C.JOB_SETTING_SLOTS
local MIN_H = C.MIN_H
local BTN_W, BTN_H = C.BTN_W, C.BTN_H
local COL_X = C.COL_X
local ROW_Y0, ROW_STEP = C.ROW_Y0, C.ROW_STEP
local COLS = C.COLS
local CLOSE_X, MIN_X, STATUS_RIGHT = C.CLOSE_X, C.MIN_X, C.STATUS_RIGHT
local PERSONAL_TRUST_SLOTS, PARTY_TRUST_SLOTS = C.PERSONAL_TRUST_SLOTS, C.PARTY_TRUST_SLOTS
local FOOD_SLOTS = C.FOOD_SLOTS
local CONFIRM_SECONDS = C.CONFIRM_SECONDS
local DEFAULT_POS = C.DEFAULT_POS
local DEFAULT_ICON_POS = C.DEFAULT_ICON_POS
local ICON_SIZE = C.ICON_SIZE
local DRAG_THRESHOLD = C.DRAG_THRESHOLD
local TIP_DELAY, TIP_WRAP, TIP_SIZE = C.TIP_DELAY, C.TIP_WRAP, C.TIP_SIZE
local TABS = C.TABS
local TAB_TIPS = C.TAB_TIPS
local SKINS = C.SKINS
local PILL = C.PILL
local FILL = C.FILL
local FALLBACK_PHRASES = C.FALLBACK_PHRASES
-- HELPERS
local function Run(cmdline)
    windower.send_command('Domo ' .. cmdline)
    -- Multibox: also run it in the other game windows when mirroring is ON.
    if Mirror_Send then
        pcall(Mirror_Send, cmdline)
    end
end
-- Reads a game/Domo global without ever throwing.
local function Safe(fn)
    local ok, value = pcall(fn)
    return ok and value or nil
end
-- True when you can do leader-only things: you lead the party, or are solo.
-- (Is_Party_Leader lives in LeaderLogic.lua.)
local function Is_Leader()
    if not Is_Party_Leader then
        return true
    end
    local ok, value = pcall(Is_Party_Leader)
    if ok then
        return value and true or false
    end
    return true
end
local function On_Off(command, get)
    return {
        toggle = command,
        active = function() return Safe(get) and true or false end,
    }
end
local function Target_Player_Name()
    local t = windower.ffxi.get_mob_by_target('t')
    if t and t.name and not t.is_npc then
        return t.name
    end
    return nil
end
-- Runs fn(name) with the targeted player's name, or says what to do.
local function With_Target(what, fn)
    return function()
        local name = Target_Player_Name()
        if name then
            fn(name)
        else
            windower.add_to_chat(167, '[Domo] Target a player first, then ' .. what .. '.')
        end
    end
end
local function Radius()
    return tonumber(Safe(function() return origin_radius end)) or 20
end
local function Bump_Radius(delta)
    return function()
        Run('range ' .. math.max(1, Radius() + delta))
    end
end
local function Radius_Tip(delta)
    return function()
        return 'Radius ' .. Radius() .. ' yalms. Click: hunt ' .. math.abs(delta)
            .. (delta > 0 and ' farther.' or ' closer.')
    end
end
-- Bump_UI_Scale is defined after Layout/Save_Pos (see bottom of file).
local function Trust_Phrase(kind)
    return (Party_Phrase_Text and Party_Phrase_Text('trust_' .. kind)) or ('trust ' .. kind)
end
-- Trusts currently standing in your party (NPC members / known trust names).
local function Trusts_In_Party()
    local out = {}
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    local me_name = me and me.name and me.name:lower() or ''
    if party then
        for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = party[key]
            if not m or not m.name then
                -- skip
            elseif me_name ~= '' and m.name:lower() == me_name then
                -- skip self
            else
                local is_trust = false
                if m.mob and m.mob.is_npc then
                    is_trust = true
                elseif Is_Known_Trust_Name and Is_Known_Trust_Name(m.name) then
                    is_trust = true
                elseif Get_Known_Trusts then
                    for _, n in ipairs(Get_Known_Trusts() or {}) do
                        if n:lower() == m.name:lower() then
                            is_trust = true
                            break
                        end
                    end
                end
                -- Spawn_type 16 = mob/NPC; trusts are NPCs in the party list.
                if not is_trust and m.mob and m.mob.is_npc then
                    is_trust = true
                end
                if not is_trust and m.mob and m.mob.spawn_type == 16 then
                    is_trust = true
                end
                -- No mob table yet but name is a known trust spell party name
                if not is_trust and Find_Trust_Spell then
                    local sp = Find_Trust_Spell(m.name)
                    if sp then is_trust = true end
                end
                if is_trust then
                    out[#out + 1] = m.name
                end
            end
        end
    end
    return out
end
-- STATE (declared up here because buttons read and change it)
local pos = { x = DEFAULT_POS.x, y = DEFAULT_POS.y }
local scale = 1.20                  -- default ~20% larger so labels do not overlap
local shown = true
local current_tab = 1
local minimized = false
local skin_index = 1
local collapsed = {}
local job_display_all = false
local job_collapsed = {}  -- [job] = true when collapsed
local cleanup_collapsed = { trash = true, sell = true, trade = true, buy = true }
-- ACCORDION: too many open groups/sections makes the UI freeze, so opening one closes
-- the others. (A group keeps its parent group open.)
local function Accordion_Open_Group(key, parent)
    if cleanup_collapsed[key] then
        return   -- it was just closed, nothing to do
    end
    for k in pairs(cleanup_collapsed) do
        if k ~= key and k ~= parent then
            cleanup_collapsed[k] = true
        end
    end
end
local game_muted = false
local game_sound_saved = nil  -- previous Windower Sound setting (true/false/nil)
local Apply_Skin                  -- defined further down
local function Cycle_Label(c)
    local current = Safe(c.get)
    for _, o in ipairs(c.options) do
        if o.key == current then
            return o.label
        end
    end
    return tostring(current or '?')
end
local function Cycle_Button(prefix, tip, options, get)
    local c = { options = options, get = get }
    return {
        cycle = c,
        tip = tip,
        label = function() return prefix .. ': ' .. Cycle_Label(c) end,
    }
end
local function Advance_Cycle(c)
    local current = Safe(c.get)
    local n, start = #c.options, 0
    for i, o in ipairs(c.options) do
        if o.key == current then
            start = i
        end
    end
    for step = 1, n do
        local o = c.options[(start - 1 + step) % n + 1]
        if o.key == current then
            break
        end
        if (not o.available) or Safe(o.available) then
            o.run()
            return
        end
    end
    windower.add_to_chat(167, '[Domo] No other option is available for that right now.')
end
-- Order: Semi-Auto -> Leader -> Follower (Follower skipped when solo / no one to follow).
-- Short labels so "Mode: Leader" fits the button without clipping.
local ROLE_CYCLE = Cycle_Button('Mode', 'Click to change: Semi-Auto, Leader, or Follower.', {
    { key = 'semi',     label = 'Semi', run = function() Run('semiauto') end,
      available = function() return Semi_Auto_Available ~= false end },
    { key = 'leader',   label = 'Leader', run = function() Run('leader') end },
    { key = 'follower', label = 'Follow', run = function() Run('follower') end,
      available = function()
          -- Solo or already the party leader: follower is not a useful option.
          if Is_Party_Leader and Is_Party_Leader() then
              local party = windower.ffxi.get_party()
              local others = 0
              if party then
                  for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
                      local m = party[key]
                      if m and m.name and m.mob and not m.mob.is_npc then
                          local me = windower.ffxi.get_player()
                          if me and m.name ~= me.name then
                              others = others + 1
                          end
                      end
                  end
              end
              return others > 0
          end
          return true
      end },
}, function()
    if Get_Play_Mode then
        return Get_Play_Mode()
    end
    if settings and settings.semi_auto then
        return 'semi'
    end
    return (settings.assist or '') ~= '' and 'follower' or 'leader'
end)
-- Group Role controls combat priorities; Leader / Follower / Semi remain
-- exclusively in the primary Mode selector above.
local GROUP_ROLE_LOGIC = require('Logic/Combat/Jobs/PlayMode')
local function Set_Group_Role(role)
    if not GROUP_ROLE_LOGIC.is_role_available(role) then return end
    local previous_role = GROUP_ROLE_LOGIC.get_role()
    if not GROUP_ROLE_LOGIC.set_role(role, true) then return end
    settings.group_role = role
    settings.party_role = role -- compatibility mirror for older settings readers
    local player = windower.ffxi.get_player()
    if role == 'puller' and player then
        camp_puller_name = player.name
        if Camp_Assign_Puller then Camp_Assign_Puller(player.name)
        elseif Party_Say then Party_Say(player.name .. ' is puller.') end
    elseif previous_role == 'puller' and player and camp_puller_name == player.name then
        camp_puller_name = nil
        if Party_Say then Party_Say(player.name .. ' is no longer puller.') end
    end
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
end
local GROUP_ROLE_CYCLE = Cycle_Button('Group Role', 'DPS: normal rotation. Nuke: magic damage and no physical WS rotation. Buff: give due buffs priority. Puller: assign camp pull duty. Healer: support-only combat role. Available roles depend on job. Leader/Follower/Semi are selected separately in Mode.', {
    { key = 'dps', label = 'DPS', run = function() Set_Group_Role('dps') end },
    { key = 'nuke', label = 'Nuke', run = function() Set_Group_Role('nuke') end,
      available = function() return GROUP_ROLE_LOGIC.is_role_available('nuke') end },
    { key = 'buff', label = 'Buff', run = function() Set_Group_Role('buff') end,
      available = function() return GROUP_ROLE_LOGIC.is_role_available('buff') end },
    { key = 'puller', label = 'Puller', run = function() Set_Group_Role('puller') end,
      available = function() return GROUP_ROLE_LOGIC.is_role_available('puller') end },
    { key = 'healer', label = 'Healer', run = function() Set_Group_Role('healer') end,
      available = function() return GROUP_ROLE_LOGIC.is_role_available('healer') end },
}, function() return GROUP_ROLE_LOGIC.get_role() end)
local NUKE_CYCLE = Cycle_Button('Magic Burst', 'Click to change: Free Nuke, Burst Only, or Off.', {
    { key = 'free',  label = 'Free Nuke', run = function() Set_Nuke_Mode('free') end,
      available = function() return active_profile and active_profile.free_nuke end },
    { key = 'burst', label = 'Burst Only', run = function() Set_Nuke_Mode('burst') end },
    { key = 'off',   label = 'Off', run = function() Set_Nuke_Mode('off') end },
}, function() return nuke_mode end)
local WS_CYCLE = Cycle_Button('WS Behaviour', 'Smart Chain follows the preferred skillchain priority; Preset Chain follows your saved five-step sequence or the profile sequence; Spam WS uses the highest-priority available WS and waits through live chains; No Chain disables WS participation.', {
    { key = 'smart', label = 'Smart Chain', run = function() Set_WS_Mode('smart') end },
    { key = 'preset', label = 'Preset Chain', run = function() Set_WS_Mode('preset') end,
      available = function() return Has_Configured_WS_Chain and Has_Configured_WS_Chain() end },
    { key = 'spam', label = 'Spam WS', run = function() Set_WS_Mode('spam') end },
    { key = 'none', label = 'No Chain', run = function() Set_WS_Mode('none') end },
}, function() return Get_WS_Mode and Get_WS_Mode() or 'smart' end)
local WS_TP_CYCLE = Cycle_Button('WS TP', 'Shared minimum TP for fresh skillchain starts and Spam WS. Preset chain steps may set their own TP.', {
    { key = 1000, label = '1000', run = function() Set_WS_TP_Threshold(1000) end },
    { key = 1500, label = '1500', run = function() Set_WS_TP_Threshold(1500) end },
    { key = 2000, label = '2000', run = function() Set_WS_TP_Threshold(2000) end },
    { key = 2500, label = '2500', run = function() Set_WS_TP_Threshold(2500) end },
    { key = 3000, label = '3000', run = function() Set_WS_TP_Threshold(3000) end },
}, function() return Get_WS_TP_Threshold and Get_WS_TP_Threshold() or 1000 end)
local SKIN_CYCLE = Cycle_Button('Skin', 'Click to change the panel look: FFXI or FFXIV.', {
    { key = 1, label = 'FFXI',  run = function() Apply_Skin(1) end },
    { key = 2, label = 'FFXIV', run = function() Apply_Skin(2) end },
}, function() return skin_index end)
-- BUTTONS
-- party       = phrase key (PartyCommands.lua, so renamed phrases work)
-- cmd         = //domo command run on this character
-- toggle/active = on/off command and how to read its state
-- cycle       = see Cycle_Button
-- run         = custom function
-- confirm     = needs a second click
-- leader_only = dimmed and refused unless you are the party leader
-- tip         = tooltip text (a string, or a function returning one)
-- slot        = filled in on the fly (the trust buttons)
local function Trust_Slots(count, leader_only)
    local slots = {}
    for _ = 1, count do
        slots[#slots + 1] = { label = '', slot = true, hidden = true, leader_only = leader_only, trust = true }
    end
    return slots
end
-- ZONES (its own section: SETTINGS: Zones)
-- Each zone is a little [+] group inside that section. To add a zone, add another
-- Zone_Group('key', 'Title', { buttons... }) to ZONE_GROUPS below; the header,
-- collapse state and layout are handled for you.
local function Zone_Group(key, title, buttons, parent)
    -- Default collapsed only once; Load_Pos may restore open groups after reload.
    if cleanup_collapsed[key] == nil then
        cleanup_collapsed[key] = true
    end
    local out = { {
        label = '[+] ' .. title, tip = 'Click to open or close ' .. title .. ' controls.',
        full_row = true, cleanup_hdr = key, cleanup_grp = parent,
        dynamic_label = function()
            return (cleanup_collapsed[key] and '[+] ' or '[-] ') .. title
        end,
        active = function() return not cleanup_collapsed[key] end,
        run = function()
            local next_state = not cleanup_collapsed[key]
            cleanup_collapsed[key] = next_state
            if not next_state then
                Accordion_Open_Group(key, parent)
            end
            if SECTIONS and collapsed then
                for si, sec in ipairs(SECTIONS) do
                    if sec.accordion_key then
                        collapsed[si] = cleanup_collapsed[sec.accordion_key] and true or false
                    end
                end
            end
            if Cleanup_Invalidate_Height then Cleanup_Invalidate_Height() end
            if Domo_Save_UI_Pos then Domo_Save_UI_Pos() end
        end,
    } }
    for _, b in ipairs(buttons) do
        b.cleanup_grp = key
        b.cleanup_parent = parent
        out[#out + 1] = b
    end
    return out
end
-- Hand helpers + shared state to the sections module (dofile only sees globals).
UI_H = {
    Run = Run,
    On_Off = On_Off,
    Cycle_Button = Cycle_Button,
    Zone_Group = Zone_Group,
    Trust_Slots = Trust_Slots,
    Bump_Radius = Bump_Radius,
    Radius_Tip = Radius_Tip,
    With_Target = With_Target,
    ROLE_CYCLE = ROLE_CYCLE,
    GROUP_ROLE_CYCLE = GROUP_ROLE_CYCLE,
    NUKE_CYCLE = NUKE_CYCLE,
    WS_CYCLE = WS_CYCLE,
    WS_TP_CYCLE = WS_TP_CYCLE,
    SKIN_CYCLE = SKIN_CYCLE,
    cleanup_collapsed = cleanup_collapsed,
    Accordion_Open_Group = Accordion_Open_Group,
}
-- Builds global SECTIONS and ZONE_GROUPS
dofile(UI_PATH .. 'ui_sections.lua')
local ALL = {}
for si, sec in ipairs(SECTIONS) do
    for _, b in ipairs(sec.buttons) do
        -- Entries written as { label = ..., On_Off(...) } carry their fields in [1].
        if type(b[1]) == 'table' then
            b.toggle, b.active = b[1].toggle, b[1].active
        end
        b.section = si
        ALL[#ALL + 1] = b
        b.i = #ALL
    end
end
local confirm_index = nil
for _, b in ipairs(ALL) do
    if b.confirm then
        confirm_index = b.i
    end
end
local ASSETS = windower.addon_path .. 'ui\\assets\\'
local POS_FILE = windower.addon_path .. 'data/ui_pos.txt'
local built = false
local O = {}                      -- images
local T = {}                      -- texts
local layout = { buttons = {}, headers = {}, tabs = {}, height = 100 }
local hover = nil                 -- button index under the mouse
local hover_tab = nil             -- tab index under the mouse
local hover_ticon = nil           -- title-bar icon under the mouse ('invis' | 'sneak' | 'deodorize')
local TITLE_ICON_ORDER = { 'invis', 'sneak', 'deodorize' }
local TITLE_ICON_SIZE = 18
local TITLE_ICON_TIPS = {
    invis = 'Invisible: same as the Invisible button.',
    sneak = 'Sneak: same as the Sneak button.',
    deodorize = 'Deodorize: same as the Deodorize button.',
}
local pressed = nil               -- what the left button went down on
local drag = nil                  -- { dx, dy } while dragging
local resize_drag = nil           -- { start_x, start_y, start_scale } corner resize
local slider_drag = nil           -- active slider button table while dragging
local icon_pos = { x = DEFAULT_ICON_POS.x, y = DEFAULT_ICON_POS.y }
local icon_drag = nil             -- { dx, dy } while dragging the launcher icon
local icon_pressed = false
local confirm_until = 0
local mouse_x, mouse_y = 0, 0
local tip_key, tip_text, tip_since = nil, nil, 0
for si = 1, #SECTIONS do
    collapsed[si] = false
end
-- SAVED POSITION
local function Load_Pos()
    local ok, f = pcall(io.open, POS_FILE, 'r')
    if not ok or not f then
        return
    end
    local line = f:read('*l')
    local line2 = f:read('*l')
    f:close()
    local x, y, vis, sc, mask, tab, mini, skin, ix, iy = tostring(line or ''):match(
        '^(-?%d+),(-?%d+),?(%a*),?([%d%.]*),?(%d*),?(%d*),?(%d*),?(%d*),?(-?%d*),?(-?%d*)')
    if x and y then
        pos.x, pos.y = tonumber(x), tonumber(y)
        shown = (vis ~= 'hidden')
        scale = tonumber(sc) or 1.0
        current_tab = math.max(1, math.min(#TABS, tonumber(tab) or 1))
        minimized = (mini == '1')
        skin_index = math.max(1, math.min(#SKINS, tonumber(skin) or 1))
        if ix and iy and ix ~= '' and iy ~= '' then
            icon_pos.x, icon_pos.y = tonumber(ix), tonumber(iy)
        end
        -- A saved mask only applies if it was saved with this many sections.
        if #(mask or '') == #SECTIONS then
            for si = 1, #SECTIONS do
                collapsed[si] = mask:sub(si, si) == '1'
            end
        end
    end
    -- Line 2: subgroup open/closed (NM Hunt, Abyssea, Trash, ...). 1=collapsed 0=open
    -- Format: groups:nm=0,pharmacy=1,trash=1
    if line2 and line2:match('^groups:') then
        local body = line2:match('^groups:(.*)$') or ''
        for key, val in body:gmatch('([%w_]+)=([01])') do
            cleanup_collapsed[key] = (val == '1')
        end
    end
end
local function Save_Pos()
    pcall(function()
        local f = io.open(POS_FILE, 'w')
        if f then
            local mask = ''
            for si = 1, #SECTIONS do
                mask = mask .. (collapsed[si] and '1' or '0')
            end
            f:write(string.format('%d,%d,%s,%.2f,%s,%d,%d,%d,%d,%d\n', pos.x, pos.y,
                shown and 'shown' or 'hidden', scale, mask, current_tab, minimized and 1 or 0, skin_index,
                icon_pos.x or DEFAULT_ICON_POS.x, icon_pos.y or DEFAULT_ICON_POS.y))
            -- Subgroup collapse (NM Hunt, Pharmacy, Abyssea, Trash, ...)
            local parts = {}
            for key, val in pairs(cleanup_collapsed) do
                parts[#parts + 1] = string.format('%s=%d', tostring(key), val and 1 or 0)
            end
            table.sort(parts)
            f:write('groups:' .. table.concat(parts, ',') .. '\n')
            f:close()
        end
    end)
end
Domo_Save_UI_Pos = Save_Pos
local function In_Icon(x, y)
    return x >= icon_pos.x and x <= icon_pos.x + ICON_SIZE
        and y >= icon_pos.y and y <= icon_pos.y + ICON_SIZE
end
local function Place_Icon()
    if O.icon then
        O.icon:pos(icon_pos.x, icon_pos.y)
        O.icon:size(ICON_SIZE, ICON_SIZE)
        O.icon:visible(true)
    end
end
-- STATUS
local function Status()
    if not Start_Engine then
        return 'STOPPED', { 255, 110, 110 }
    end
    if go_home_active then
        return 'HOME', { 255, 170, 80 }
    end
    if rez_pause_active then
        return 'REZ WAIT', { 255, 170, 80 }
    end
    if regroup_active then
        return 'REGROUP', { 255, 220, 100 }
    end
    if party_hold then
        return 'HOLD', { 255, 220, 100 }
    end
    return 'RUNNING', { 120, 230, 140 }
end
-- BUTTON STATE
local function Is_Active(b)
    if b.mute_toggle then
        return game_muted
    end
    if b.scale_bar then
        return false
    end
    return b.active and b.active() and true or false
end
local function Is_Gated(b)
    if b.disabled then
        return true
    end
    return b.leader_only and not Is_Leader()
end
local function Scale_Bar_Label()
    local pct = math.floor((scale or 1) * 100 + 0.5)
    -- Wide visual bar 50% .. 250%
    local frac = ((scale or 1) - 0.50) / 2.0
    if frac < 0 then frac = 0 end
    if frac > 1 then frac = 1 end
    local cells = 24
    local filled = math.floor(frac * cells + 0.5)
    local bar = string.rep('#', filled) .. string.rep('.', cells - filled)
    return string.format('UI SCALE  [%s]  %d%%', bar, pct)
end
local function Mute_Label()
    return game_muted and 'Mute Game: ON' or 'Mute Game: OFF'
end
local function Current_Label(b)
    local label
    if b.dynamic_label then
        local ok, v = pcall(b.dynamic_label)
        if ok and v then label = v end
    end
    if label == nil then
        if b.start_stop then
            label = Start_Engine and 'Running' or 'Stopped'
        elseif b.scale_bar then
            label = Scale_Bar_Label()
        elseif b.mute_toggle then
            label = Mute_Label()
        else
            label = b.label
            if type(label) == 'function' then
                label = Safe(label) or ''
            end
        end
    end
    label = tostring(label or '')
    -- Boolean controls no longer waste button space spelling out ON/OFF.
    -- Their existing status marker is red when inactive and green when active.
    -- Keep the flag once discovered so multi-state controls that start at OFF
    -- (for example Abyssea's colour cycle) remain visibly enabled afterwards.
    if label:match(':%s*ON$') or label:match(':%s*OFF$') then
        b.red_green_toggle = true
        label = label:gsub(':%s*ON$', ''):gsub(':%s*OFF$', '')
    end
    return label
end
-- Shrinks the font for long labels so they stay inside the button.
local function Label_Base(text)
    local t = tostring(text or '')
    if t:find('UI SCALE', 1, true) then
        return 11
    end
    local n = #t
    if n <= 10 then
        return 10
    elseif n <= 14 then
        return 9
    elseif n <= 18 then
        return 8
    end
    return 7
end
-- GEOMETRY
-- Positions are worked out at scale 1.0, top to bottom, for the current tab
-- only; collapsed sections keep just their header.
-- Panel HEIGHT is locked to the tallest tab so switching tabs does not
-- rescale / jump the window frame (width is always BASE_W).
local fixed_panel_height = nil
function Cleanup_Invalidate_Height()
    fixed_panel_height = nil
end
local function Apply_Cleanup_Groups()
    for _, sec in ipairs(SECTIONS) do
        for _, b in ipairs(sec.buttons) do
            if b.cleanup_grp then
                local hide = cleanup_collapsed[b.cleanup_grp] and true or false
                if b.cleanup_parent and cleanup_collapsed[b.cleanup_parent] then hide = true end
                b.hidden = hide
            end
        end
    end
end
local function Measure_Tab_Height(tab_index)
    local y = ROW_Y0 + TAB_H + 8
    for si, sec in ipairs(SECTIONS) do
        if sec.tab == tab_index then
            y = y + HEADER_H + HEADER_GAP
            if not collapsed[si] then
                local k = 0
                local extra = 0
                for _, b in ipairs(sec.buttons) do
                    if not b.hidden and not (b.visible and not b.visible()) then
                        if b.slider_widget then
                            if k % COLS == COLS - 1 then
                                extra = extra + 16
                            end
                            k = k + 1
                        elseif b.new_row then
                            if k % COLS ~= 0 then
                                k = math.ceil(k / COLS) * COLS
                            end
                            k = k + 1
                        elseif b.full_row or b.scale_bar or b.job_hdr then
                            if k % COLS ~= 0 then
                                k = math.ceil(k / COLS) * COLS
                            end
                            k = k + COLS
                        else
                            k = k + 1
                        end
                    end
                end
                y = y + math.ceil(math.max(k, 1) / COLS) * ROW_STEP + extra
            end
            y = y + SECTION_GAP
        end
    end
    return y + 6
end
local function Recompute_Fixed_Height()
    local max_h = MIN_H
    for ti = 1, #TABS do
        local h = Measure_Tab_Height(ti)
        if h > max_h then
            max_h = h
        end
    end
    -- Floor so short tabs still feel roomy; avoid huge jumps from empty slots.
    fixed_panel_height = math.max(max_h, 220)
end
local function Compute()
    Apply_Cleanup_Groups()
    layout.buttons, layout.headers, layout.tabs = {}, {}, {}
    if minimized then
        layout.height = MIN_H
        return
    end
    for ti = 1, #TABS do
        layout.tabs[ti] = { x = 12 + (ti - 1) * (TAB_W + TAB_GAP), y = ROW_Y0, w = TAB_W, h = TAB_H }
    end
    local y = ROW_Y0 + TAB_H + 8
    for si, sec in ipairs(SECTIONS) do
        if sec.tab == current_tab then
            layout.headers[si] = { x = 12, y = y, w = BASE_W - 24, h = HEADER_H }
            y = y + HEADER_H + HEADER_GAP
            if not collapsed[si] then
                local k = 0
                local extra = 0
                for _, b in ipairs(sec.buttons) do
                    if not b.hidden and not (b.visible and not b.visible()) then
                        if b.slider_widget then
                            local row = math.floor(k / COLS)
                            local col = k % COLS + 1
                            local h = 38
                            layout.buttons[b.i] = {
                                x = COL_X[col],
                                y = y + row * ROW_STEP + extra,
                                w = BTN_W,
                                h = h,
                            }
                            if col == COLS then
                                extra = extra + 16
                            end
                            k = k + 1
                        elseif b.new_row then
                            if k % COLS ~= 0 then
                                k = math.ceil(k / COLS) * COLS
                            end
                            local row = math.floor(k / COLS)
                            local col = k % COLS + 1
                            layout.buttons[b.i] = {
                                x = COL_X[col],
                                y = y + row * ROW_STEP + extra,
                                w = BTN_W,
                                h = BTN_H,
                            }
                            k = k + 1
                        elseif b.full_row or b.scale_bar or b.job_hdr then
                            -- Own line, full panel width.
                            if k % COLS ~= 0 then
                                k = math.ceil(k / COLS) * COLS
                            end
                            local row = math.floor(k / COLS)
                            local h = BTN_H
                            layout.buttons[b.i] = {
                                x = 12,
                                y = y + row * ROW_STEP + extra,
                                w = BASE_W - 24,
                                h = h,
                            }
                            k = k + COLS
                        else
                            local row = math.floor(k / COLS)
                            local col = k % COLS + 1
                            layout.buttons[b.i] = {
                                x = COL_X[col],
                                y = y + row * ROW_STEP + extra,
                                w = BTN_W,
                                h = BTN_H,
                            }
                            k = k + 1
                        end
                    end
                end
                y = y + math.ceil(math.max(k, 1) / COLS) * ROW_STEP + extra
            end
            y = y + SECTION_GAP
        end
    end
    if not fixed_panel_height then
        Recompute_Fixed_Height()
    end
    -- Content may be shorter than the fixed frame; never shrink on tab change.
    layout.height = math.max(y + 6, fixed_panel_height or y + 6)
end
local function Short_Name(name)
    if #name > 11 then
        return name:sub(1, 10) .. '..'
    end
    return name
end
-- Fills the trust slots. Personal section: a DIS button for each trust in
-- your party. Party section: DIS for each of those, then SMN for each known
-- trust (data/known_trusts.txt + popular defaults + past summons).
local function Resolve_Trust_Slots()
    for _, sec in ipairs(SECTIONS) do
        if sec.trusts then
            local present, present_set, entries = Trusts_In_Party(), {}, {}
            local leader_note = sec.trusts == 'personal'
            for _, name in ipairs(present) do
                present_set[name:lower()] = true
                entries[#entries + 1] = {
                    label = 'DIS ' .. Short_Name(name),
                    text = Trust_Phrase('dismiss') .. ' ' .. name,
                    tip = leader_note and ('Everyone holds, then you dismiss ' .. name .. '.')
                        or ('Asks the leader to dismiss ' .. name .. '. Everyone holds.'),
                }
            end
            if sec.trusts == 'party' then
                local names = {}
                local seen = {}
                local function add_name(name)
                    name = tostring(name or '')
                    if name == '' then return end
                    local key = name:lower()
                    if present_set[key] or seen[key] then return end
                    seen[key] = true
                    names[#names + 1] = name
                end
                -- Only trusts Domo has seen summoned (known_trusts.txt).
                if Get_Known_Trusts then
                    for _, name in ipairs(Get_Known_Trusts() or {}) do
                        add_name(name)
                    end
                end
                table.sort(names, function(a, b) return a:lower() < b:lower() end)
                for _, name in ipairs(names) do
                    entries[#entries + 1] = {
                        label = 'SMN ' .. Short_Name(name),
                        text = Trust_Phrase('summon') .. ' ' .. name,
                        tip = 'Asks the leader to summon ' .. name .. ' (needs a free slot).',
                    }
                end
            end
            local k = 0
            for _, b in ipairs(sec.buttons) do
                -- Only trust slots (not food/job slots that also use .slot).
                if b.trust or (b.slot and not b.food_slot and not b.job_slot) then
                    k = k + 1
                    local e = entries[k]
                    if e then
                        b.hidden = false
                        b.label = e.label
                        b.partytext = e.text
                        b.tip = e.tip
                        -- Direct run so a click always does something, even if
                        -- party routing is quiet. Prefer local Trust_* when leader.
                        local phrase = e.text
                        local kind = phrase:match('^trust%s+(dismiss)%s+') or phrase:match('^trust%s+(summon)%s+')
                        local tname = phrase:match('^trust%s+%a+%s+(.+)$')
                        b.run = function()
                            local name = tname
                            if not name and phrase then
                                name = phrase:match('[Dd]ismiss%s+(.+)$')
                                    or phrase:match('[Ss]ummon%s+(.+)$')
                            end
                            if name then
                                name = name:gsub('^["\']', ''):gsub('["\']$', ''):match('^%s*(.-)%s*$')
                            end
                            local is_leader = Trust_Is_Leader and Trust_Is_Leader()
                            if not name or name == '' then
                                windower.add_to_chat(167, '[Domo] Trust button has no name.')
                                return
                            end
                            local is_dismiss = (kind == 'dismiss')
                                or (phrase and phrase:lower():find('dismiss', 1, true))
                            if is_leader then
                                if is_dismiss then
                                    if Trust_Dismiss then
                                        party_hold = true
                                        Trust_Dismiss(name)
                                    end
                                    windower.add_to_chat(2, '[Domo] Dismiss: ' .. name)
                                else
                                    if Trust_Summon then
                                        Trust_Summon(name)
                                    end
                                    windower.add_to_chat(2, '[Domo] Summon: ' .. name)
                                end
                            elseif is_dismiss then
                                if Trust_Ask_Leader then Trust_Ask_Leader(name, 'dismiss') end
                            else
                                -- follower: quiet try first, then "Summon <Name> please!"
                                if Trust_Summon then Trust_Summon(name) end
                            end
                        end
                    else
                        b.hidden, b.label, b.partytext, b.tip, b.run = true, '', nil, nil, nil
                    end
                end
            end
        end
    end
    -- Slot visibility changed: re-measure tallest tab so frame stays stable.
    fixed_panel_height = nil
end
-- Fill Job Settings tab from current_job + Jobs/JobSettings.lua helpers.
local function Resolve_Job_Settings()
    local job = tostring(current_job or (windower.ffxi.get_player() and windower.ffxi.get_player().main_job) or '')
    -- The sub job gets its own options too (RDM/NIN shows RDM and NIN, BRD/DNC shows BRD and DNC...).
    local sub_job = tostring((windower.ffxi.get_player() and windower.ffxi.get_player().sub_job) or '')
    local function is_mine(j)
        return job == j or (sub_job ~= '' and sub_job == j)
    end
    local entries = {}
    local function add(label, tip, run, active, full_row, red_green_toggle)
        entries[#entries + 1] = {
            label = label, tip = tip, run = run, active = active,
            full_row = full_row, job_hdr = full_row,
            red_green_toggle = red_green_toggle,
        }
    end
    local function quiet_save()
        if Domo_Save_Player_Settings then
            Domo_Save_Player_Settings(true)
        elseif config and settings and windower.ffxi.get_player() then
            pcall(config.save, settings, windower.ffxi.get_player().name)
        end
    end
    -- FFXI job list order (same as the job levels page).
    local JOB_ORDER = {
        'WAR', 'MNK', 'WHM', 'BLM',
        'RDM', 'THF', 'PLD', 'DRK',
        'BST', 'BRD', 'RNG', 'SAM',
        'NIN', 'DRG', 'SMN', 'BLU',
        'COR', 'PUP', 'DNC', 'SCH',
        'GEO', 'RUN',
    }
    add('Reload Job (' .. (job ~= '' and job or '?') .. ')',
        'Re-check main job and reload profile.',
        function()
            if Reload_Job_Profile then Reload_Job_Profile()
            elseif Update_Job_Profile then Update_Job_Profile(true) end
        end)
    add('Display All: ' .. (job_display_all and 'ON' or 'OFF'),
        'ON = list every job header in FFXI order. Each still opens/closes alone.',
        function() job_display_all = not job_display_all end)
    local function show(j)
        return job_display_all or is_mine(j)
    end
    local function section_open(j)
        if job_collapsed[j] ~= nil then
            return not job_collapsed[j]
        end
        return is_mine(j)
    end
    local function job_header(j)
        local open = section_open(j)
        local mark = open and '[-]' or '[+]'
        local you = (job == j) and ' (you)' or ((sub_job ~= '' and sub_job == j) and ' (sub)' or '')
        entries[#entries + 1] = {
            label = mark .. ' ' .. j .. you,
            tip = 'Click to ' .. (open and 'collapse' or 'expand') .. ' ' .. j .. '.',
            run = function()
                if job_collapsed[j] == nil then
                    job_collapsed[j] = is_mine(j)
                else
                    job_collapsed[j] = not job_collapsed[j]
                end
            end,
            active = function() return section_open(j) end,
            full_row = true,
            job_hdr = true,
        }
        return open
    end
    local ok_mb, BatchAMB = pcall(require, 'Logic/Combat/BatchAMB')
    if not ok_mb then BatchAMB = nil end
    local ok_bj, BatchBJobs = pcall(require, 'Logic/Combat/Jobs/BatchBJobs')
    if not ok_bj then BatchBJobs = nil end
    local ok_rl, RangedLogic = pcall(require, 'Logic/Combat/rangedlogic')
    if not ok_rl then RangedLogic = nil end
    local CASTER_NUKE_JOBS = { BLM = true, RDM = true, SCH = true, GEO = true, DRK = true }
    -- Per-job option panels (only jobs with real settings).
    local function fill_job(j)
        if not show(j) then return end
        if not job_header(j) then return end
        -- Magic Type & High Tier Nuke (Free Nuke / MB Only - End of Chain)
        if CASTER_NUKE_JOBS[j] then
            local mtype = (settings and settings.job_magic_type) or (BatchAMB and BatchAMB.state and BatchAMB.state.magic_type) or 'Auto'
            local htn = (settings and settings.job_high_tier_nuke) or (BatchAMB and BatchAMB.state and BatchAMB.state.high_tier_nuke) or 'MB Only'
            add('Magic Type: ' .. tostring(mtype),
                'Preferred nuke element (Auto matches skillchain or weakness).',
                function()
                    local elems = { 'Auto', 'Fire', 'Blizzard', 'Aero', 'Stone', 'Thunder', 'Water' }
                    local cur = (settings and settings.job_magic_type) or 'Auto'
                    local nxt = 'Auto'
                    for idx, el in ipairs(elems) do
                        if el == cur then nxt = elems[(idx % #elems) + 1] break end
                    end
                    if settings then settings.job_magic_type = nxt end
                    if BatchAMB and BatchAMB.set_magic_type then BatchAMB.set_magic_type(nxt) end
                    quiet_save()
                end)
            add('High Tier: ' .. tostring(htn),
                'MB Only = burst strictly at end of skillchain. Free Nuke = nuke freely.',
                function()
                    local cur = (settings and settings.job_high_tier_nuke) or 'MB Only'
                    local nxt = (cur == 'MB Only') and 'Free Nuke' or 'MB Only'
                    if settings then settings.job_high_tier_nuke = nxt end
                    if BatchAMB and BatchAMB.set_high_tier_mode then BatchAMB.set_high_tier_mode(nxt) end
                    quiet_save()
                end)
        end
        -- RDM Convert Mode (Idle Only / Safe / Whenever)
        if j == 'RDM' then
            local cmode = (settings and settings.job_rdm_convert) or 'Safe'
            add('Convert: ' .. tostring(cmode),
                'Pre-casts Stoneskin (+ Utsusemi if /NIN) before Convert: Idle Only / Safe / Whenever.',
                function()
                    local modes = { 'Idle Only', 'Safe', 'Whenever' }
                    local cur = (settings and settings.job_rdm_convert) or 'Safe'
                    local nxt = 'Safe'
                    for idx, m in ipairs(modes) do
                        if m == cur then nxt = modes[(idx % #modes) + 1] break end
                    end
                    if settings then settings.job_rdm_convert = nxt end
                    if BatchBJobs and BatchBJobs.set_convert_mode then BatchBJobs.set_convert_mode(nxt) end
                    quiet_save()
                end)
        end
        -- RNG & COR Ranged/Melee WS Mode + COR One-Shot Bolter's Roll (Double-Up Only)
        if j == 'COR' or j == 'RNG' then
            local wsm = (settings and settings.job_ranged_ws_mode) or 'Ranged'
            add('WS Mode: ' .. tostring(wsm),
                'Ranged = Wildfire/REMA gun/bow WS. Melee = Savage Blade / melee WS.',
                function()
                    local cur = (settings and settings.job_ranged_ws_mode) or 'Ranged'
                    local nxt = (cur == 'Ranged') and 'Melee' or 'Ranged'
                    if settings then settings.job_ranged_ws_mode = nxt end
                    if RangedLogic and RangedLogic.set_ws_mode then RangedLogic.set_ws_mode(nxt) end
                    quiet_save()
                end)
        end
        if j == 'THF' then
            local on = (Job_THF_TH_Mode and Job_THF_TH_Mode()) and true or false
            add('TH Mode: ' .. (on and 'ON' or 'OFF'),
                'Feint > SA > TA > WS for TH procs.',
                function()
                    if Job_THF_Toggle_TH_Mode then Job_THF_Toggle_TH_Mode()
                    else
                        settings.job_thf_th_mode = not settings.job_thf_th_mode
                        quiet_save()
                    end
                end,
                function() return Job_THF_TH_Mode and Job_THF_TH_Mode() end)
        elseif j == 'MNK' then
            add(Mnk_Chi_Label and Mnk_Chi_Label() or 'Chi Blast: PULL',
                'OFF = never. PULL = open only. FIGHT = only at max Boost, never mid-skillchain.',
                function()
                    if Mnk_Cycle_Chi_Mode then Mnk_Cycle_Chi_Mode() end
                end,
                function() return Mnk_Chi_Mode and Mnk_Chi_Mode() ~= 'off' end)
        elseif j == 'WHM' then
            local cur = (Job_WHM_Barspell and Job_WHM_Barspell()) or 'Barfira'
            local cur2 = (Job_WHM_Barspell_Status and Job_WHM_Barspell_Status()) or 'None'
            add('Element Bar: ' .. cur, 'Party elemental barspell.', function()
                Job_Cycle('job_whm_barspell', JobSettings_Barspells and JobSettings_Barspells() or { 'None' })
            end)
            add('Status Bar: ' .. cur2, 'Status bar only.', function()
                Job_Cycle('job_whm_barspell_status', JobSettings_Barspells_Status and JobSettings_Barspells_Status() or { 'None' })
            end)
        elseif j == 'BLM' then
            local cur = (Job_BLM_Element and Job_BLM_Element()) or 'Auto'
            add('Element: ' .. cur, 'Nuke element. Auto = weakness.', function()
                Job_Cycle('job_blm_element', JobSettings_Elements and JobSettings_Elements() or { 'Auto' })
            end)
        elseif j == 'RDM' then
            local en = (Job_RDM_Enspell and Job_RDM_Enspell()) or 'Enthunder'
            local el = (Job_RDM_Element and Job_RDM_Element()) or 'Auto'
            add('Enspell: ' .. en, 'Enspell on you.', function()
                Job_Cycle('job_rdm_enspell', JobSettings_Enspells and JobSettings_Enspells() or { 'Enthunder' })
            end)
            add('Nuke Element: ' .. el, 'Independent of enspell.', function()
                Job_Cycle('job_rdm_element', JobSettings_Elements and JobSettings_Elements() or { 'Auto' })
            end)
        elseif j == 'BRD' then
            add('Mazurka', 'Manual movement-speed song. Uses Raptor Mazurka if learned and ready, otherwise Chocobo Mazurka. Works with Domo stopped.', function()
                if Domo_Speed_BRD then Domo_Speed_BRD() end
            end)
            local slots = (Job_BRD_Song_Slots and Job_BRD_Song_Slots()) or 4
            add('Songs: ' .. tostring(slots), '4-song or 5-song rotation.', function()
                if not settings then return end
                settings.job_brd_song_slots = (slots == 4) and 5 or 4
                quiet_save()
            end)
            local function brd_gear(name, label, tip)
                local owned = Job_BRD_Gear_Available and Job_BRD_Gear_Available(name) or false
                add(label, tip .. ' Red = not owned; green = owned. Domo does not scan inventory.',
                    function()
                        if Job_BRD_Set_Gear_Available then Job_BRD_Set_Gear_Available(name, not owned) end
                    end,
                    function() return Job_BRD_Gear_Available and Job_BRD_Gear_Available(name) or false end,
                    false, true)
            end
            brd_gear('Gjallarhorn', 'Gjallarhorn', 'Relic wind instrument.')
            brd_gear('Daurdabla', 'Daurdabla', 'Empyrean string instrument.')
            brd_gear('Marsyas', 'Marsyas', 'Aeonic instrument; owning it enables the Honor March song in the BRD rotation.')
            brd_gear('Miracle Cheer', 'Miracle Cheer', 'Optional instrument; mark green only if owned.')
            brd_gear('Carnwenhan', 'Carnwenhan', 'Mythic dagger; Domo equips it in main hand for the song rotation.')
            brd_gear('Loughnashade', 'Aria', 'Sortie Prime instrument Loughnashade; owning it enables the Aria of Passion song in the BRD rotation.')
            local requiem = (Job_BRD_Requiem and Job_BRD_Requiem()) and true or false
            local lullaby = (Job_BRD_Lullaby and Job_BRD_Lullaby()) and true or false
            add('Requiem: ' .. (requiem and 'ON' or 'OFF'), 'Foe Requiem (damage over time) on each enemy, highest tier you have. Turn off for mobs it is bad against.', function()
                if not settings then return end
                settings.job_brd_requiem = not requiem
                quiet_save()
            end, function() return Job_BRD_Requiem and Job_BRD_Requiem() end)
            add('Lullaby: ' .. (lullaby and 'ON' or 'OFF'), 'Horde/Foe Lullaby (sleep) on each enemy. Situational, so off by default.', function()
                if not settings then return end
                settings.job_brd_lullaby = not lullaby
                quiet_save()
            end, function() return Job_BRD_Lullaby and Job_BRD_Lullaby() end)
        elseif j == 'DNC' then
            add('Chocobo Jig II', 'Manual movement-speed ability. Respects its recast and does not interrupt another action. Works with Domo stopped.', function()
                if Domo_Speed_DNC then Domo_Speed_DNC() end
            end)
        elseif j == 'NIN' then
            local utsu = (Job_NIN_Utsusemi and Job_NIN_Utsusemi()) and true or false
            local el = (Job_NIN_Element and Job_NIN_Element()) or 'Auto'
            add('Utsusemi: ' .. (utsu and 'ON' or 'OFF'), 'Keep shadows up.', function()
                if settings then settings.job_nin_utsusemi = not utsu; quiet_save() end
            end, function() return Job_NIN_Utsusemi and Job_NIN_Utsusemi() end)
            add('Element: ' .. el, 'Ninjutsu element.', function()
                Job_Cycle('job_nin_element', JobSettings_Elements and JobSettings_Elements() or { 'Auto' })
            end)
        elseif j == 'SMN' then
            add('Fleet Wind', 'Manual movement-speed action: summon Garuda, use Fleet Wind, then stop. Works with Domo stopped.', function()
                if Domo_Speed_SMN then Domo_Speed_SMN() end
            end)
            local mode = (settings and settings.job_smn_mode) or 'Normal'
            local cur = (Job_SMN_Avatar and Job_SMN_Avatar()) or 'Ifrit'
            add('Mode: ' .. tostring(mode), 'Mewling forces Cait Sith.', function()
                if not settings then return end
                settings.job_smn_mode = (settings.job_smn_mode == 'Mewling') and 'Normal' or 'Mewling'
                quiet_save()
            end)
            add('Avatar: ' .. cur, 'Preferred avatar (locked to Cait in Mewling).', function()
                if settings and settings.job_smn_mode == 'Mewling' then return end
                Job_Cycle('job_smn_avatar', JobSettings_Avatars and JobSettings_Avatars() or { 'Ifrit' })
            end)
        elseif j == 'BLU' then
            add('No options yet', 'Blue Mage job settings coming later.', function() end)
        elseif j == 'COR' then
            local r1 = (Job_COR_Roll1 and Job_COR_Roll1()) or "Fighter's"
            local r2 = (Job_COR_Roll2 and Job_COR_Roll2()) or 'Chaos'
            add('Roll 1: ' .. r1, 'Primary Phantom Roll.', function()
                Job_Cycle('job_cor_roll1', JobSettings_Cor_Rolls and JobSettings_Cor_Rolls() or { "Fighter's" })
            end)
            add('Roll 2: ' .. r2, 'Secondary Phantom Roll.', function()
                Job_Cycle('job_cor_roll2', JobSettings_Cor_Rolls and JobSettings_Cor_Rolls() or { 'Chaos' })
            end)
            add("Bolter's Roll", "One Bolter's Roll (Double-Up only if the number is poor). Works with Domo stopped. Same as //domo bolters.", function()
                if Domo_Do_Bolters then Domo_Do_Bolters() end
            end)
        elseif j == 'SCH' then
            local cur = (Job_BLM_Element and Job_BLM_Element()) or 'Auto'
            add('Element: ' .. cur, 'Nuke/storm element.', function()
                Job_Cycle('job_blm_element', JobSettings_Elements and JobSettings_Elements() or { 'Auto' })
            end)
            add('Solo SC: ' .. ((Job_SCH_Use_Solo_SC and Job_SCH_Use_Solo_SC()) and 'ML' or 'off'),
                'Master Level SCH uses the profile solo skillchain tree.', function() end)
        elseif j == 'GEO' then
            local indi = (Job_GEO_Indi and Job_GEO_Indi()) or 'Indi-Fury'
            local ent = (Job_GEO_Entrust and Job_GEO_Entrust()) or 'Auto'
            local geo = (Job_GEO_Spell and Job_GEO_Spell()) or 'Geo-Frailty'
            add('Indi: ' .. indi:gsub('Indi%-', ''), 'Your Indi bubble.', function()
                Job_Cycle('job_geo_indi', JobSettings_Geo_Indi and JobSettings_Geo_Indi() or { 'Indi-Fury' })
            end)
            add('Entrust: ' .. (ent == 'Auto' and 'Auto' or ent:gsub('Indi%-', '')),
                'Auto uses the profile party-aware Entrust rotation; otherwise overrides all profile Entrust spells with this Indi selection.', function()
                Job_Cycle('job_geo_entrust', JobSettings_Geo_Entrust and JobSettings_Geo_Entrust() or { 'Auto', 'Indi-Fury' })
            end)
            add('Geo: ' .. geo:gsub('Geo%-', ''), 'Luopan spell.', function()
                Job_Cycle('job_geo_spell', JobSettings_Geo_Spells and JobSettings_Geo_Spells() or { 'Geo-Frailty' })
            end)
        elseif j == 'RUN' then
            local rune = (Job_RUN_Rune and Job_RUN_Rune()) or 'Auto'
            add('Rune: ' .. rune, 'Elemental rune. Temper + Foil are needed buffs.', function()
                local list = { 'Auto' }
                for _, r in ipairs(JobSettings_Run_Runes and JobSettings_Run_Runes() or {}) do
                    list[#list + 1] = r
                end
                Job_Cycle('job_run_rune', list)
            end)
        else
            -- Jobs in the FFXI list with no custom options yet.
            add('No options yet', 'No Job Settings for ' .. j .. ' in this build.', function() end)
        end
    end
    for _, j in ipairs(JOB_ORDER) do
        fill_job(j)
    end
    for _, sec in ipairs(SECTIONS) do
        if sec.job_settings then
            local k = 0
            for _, b in ipairs(sec.buttons) do
                if b.job_slot then
                    k = k + 1
                    local e = entries[k]
                    if e then
                        b.hidden = false
                        b.label = e.label
                        b.tip = e.tip
                        b.run = e.run
                        b.active = e.active
                        b.red_green_toggle = e.red_green_toggle
                        b.partytext = nil
                        b.full_row = e.full_row
                        b.job_hdr = e.job_hdr
                    else
                        b.hidden = true
                        b.label = ''
                        b.tip = nil
                        b.run = nil
                        b.active = nil
                        b.red_green_toggle = nil
                        b.full_row = nil
                        b.job_hdr = nil
                    end
                end
            end
        end
    end
    fixed_panel_height = nil
end
-- Fill Food-tab slots from inventory scan. Click selects that food.
local function Resolve_Food_Slots()
    local list = (Scan_Inventory_Foods and Scan_Inventory_Foods()) or {}
    local selected = (Get_Selected_Food and Get_Selected_Food()) or ''
    local sel_key = string.lower(selected)
    for _, sec in ipairs(SECTIONS) do
        if sec.foods then
            local k = 0
            for _, b in ipairs(sec.buttons) do
                if b.food_slot then
                    k = k + 1
                    local e = list[k]
                    if e then
                        local is_sel = (sel_key ~= '' and string.lower(e.name) == sel_key)
                        b.hidden = false
                        b.label = (is_sel and '* ' or '') .. Short_Name(e.name)
                            .. ' x' .. tostring(e.count)
                        b.tip = is_sel
                            and ('Selected: ' .. e.name .. '. Domo will keep eating this.')
                            or ('Select ' .. e.name .. ' as your food.')
                        b.partytext = nil
                        local food_name = e.name
                        b.run = function()
                            if Set_Selected_Food then
                                Set_Selected_Food(food_name)
                            end
                            if settings then
                                settings.food_active = true
                            end
                            windower.add_to_chat(3, '[Domo] Will eat: ' .. food_name)
                        end
                    else
                        b.hidden = true
                        b.label = ''
                        b.tip = nil
                        b.run = nil
                    end
                end
            end
        end
    end
    fixed_panel_height = nil
end
local function Screen_Rect(r)
    return pos.x + r.x * scale, pos.y + r.y * scale, r.w * scale, r.h * scale
end
local function In_Panel(x, y)
    return x >= pos.x and x <= pos.x + BASE_W * scale
        and y >= pos.y and y <= pos.y + layout.height * scale
end
local function Inside(r, bx, by)
    return bx >= r.x and bx <= r.x + r.w and by >= r.y and by <= r.y + r.h
end
-- What is under the mouse: 'close', 'minimize', 'status', 'tab', 'header',
-- 'button' (with an index), or nil.
local function Target_At(x, y)
    if not In_Panel(x, y) then
        return nil
    end
    local bx, by = (x - pos.x) / scale, (y - pos.y) / scale
    if by <= TITLE_H then
        if layout.title_icons then
            for name, r in pairs(layout.title_icons) do
                if Inside(r, bx, by) then
                    return 'ticon', name
                end
            end
        end
        if bx >= BASE_W - CLOSE_X - 8 then
            return 'close'
        elseif bx >= BASE_W - MIN_X - 8 then
            return 'minimize'
        elseif bx >= BASE_W - STATUS_RIGHT - 90 then
            return 'status'
        end
        return nil
    end
    if minimized then
        return nil
    end
    for ti, r in pairs(layout.tabs) do
        if Inside(r, bx, by) then
            return 'tab', ti
        end
    end
    for i, r in pairs(layout.buttons) do
        if Inside(r, bx, by) then
            return 'button', i
        end
    end
    for si, r in pairs(layout.headers) do
        if Inside(r, bx, by) then
            return 'header', si
        end
    end
    return nil
end
-- Size and place a texture so that its VISIBLE part is vw x vh, centred on cx, cy.
local function Band(obj, cx, cy, vw, vh, part)
    local iw = vw * part.imgw / part.visw
    local ih = vh * part.imgh / part.vish
    obj:size(iw, ih)
    obj:pos(cx - iw / 2, cy - ih / 2)
end
-- DRAWING
local function Make_Image(path, w, h, color)
    return images.new {
        pos = { x = 0, y = 0 },
        visible = false,
        color = color or { alpha = 255, red = 255, green = 255, blue = 255 },
        size = { width = w, height = h },
        texture = { path = path, fit = true },
        draggable = false,
    }
end
local function Make_Text(str, size, right)
    return texts.new(str, {
        pos = { x = 0, y = 0 },
        bg = { visible = false },
        flags = { right = right or false, draggable = false },
        text = {
            font = 'Arial', size = size, alpha = 240, red = 255, green = 255, blue = 255,
            stroke = { width = 2, alpha = 200, red = 6, green = 45, blue = 84 },
        },
    })
end
local function Font_Size(base)
    return math.max(1, math.floor(base * scale + 0.5))
end
local function Center_Text(t, cx, cy)
    local w, h = t:extents()
    -- Extents are 0 until the game has drawn the text once; Render() runs
    -- again every half second, so it settles by itself.
    t:pos(cx - (w or 0) / 2, cy - (h or 0) / 2)
end
local cur_label = {}
local function Layout(skip_compute)
    if not built then
        return
    end
    -- skip_compute: only positions/scale changed, the geometry is still valid
    if not skip_compute then
        Place_Icon()
        Compute()
    end
    local s = scale
    local H = layout.height
    local full = shown and not minimized
    local sk = SKINS[skin_index]
    -- frame
    local mid_y = sk.top_y + sk.top_h
    local bottom_y = H - sk.bottom_h + sk.overhang
    O.top:pos(pos.x, pos.y + sk.top_y * s)
    O.top:size(BASE_W * s, sk.top_h * s)
    O.mid:pos(pos.x, pos.y + mid_y * s)
    O.mid:size(BASE_W * s, math.max(1, bottom_y - mid_y) * s)
    O.bottom:pos(pos.x, pos.y + bottom_y * s)
    O.bottom:size(BASE_W * s, sk.bottom_h * s)
    -- status strip
    local cx, cy = pos.x + BASE_W / 2 * s, pos.y + STRIP_Y * s
    Band(O.track, cx, cy, STRIP_W * s, STRIP_H * s, PILL)
    Band(O.fill, cx, cy, (STRIP_W - 2) * s, (STRIP_H - 4) * s, FILL)
    -- title row: Domo (left) | status (right-aligned before min) | - | x
    T.title:size(Font_Size(11))
    T.title:pos(pos.x + TITLE_X * s, pos.y + TITLE_Y * s)
    -- sneak / invisible / deodorize icons sit right after the "Domo JOB ML" text, on every tab
    do
        local tw = T.title:extents() or 0
        if tw < 40 then
            local ok, cur = pcall(function() return T.title:text() end)
            tw = #(ok and type(cur) == 'string' and cur or 'Domo') * 6.5 * s    -- not drawn yet; Settle fixes it
        end
        local x = TITLE_X + tw / s + 8
        local y = TITLE_Y - 2
        layout.title_icons = {}
        for _, name in ipairs(TITLE_ICON_ORDER) do
            layout.title_icons[name] = { x = x, y = y, w = TITLE_ICON_SIZE, h = TITLE_ICON_SIZE }
            local img = O.title_icons and O.title_icons[name]
            if img then
                img:pos(pos.x + x * s, pos.y + y * s)
                img:size(TITLE_ICON_SIZE * s, TITLE_ICON_SIZE * s)
            end
            x = x + TITLE_ICON_SIZE + 4
        end
    end
    T.status:size(Font_Size(9))
    T.status:pos(pos.x + (BASE_W - STATUS_RIGHT) * s, pos.y + (TITLE_Y + 2) * s)
    T.minimize:size(Font_Size(11))
    T.minimize:pos(pos.x + (BASE_W - MIN_X) * s, pos.y + TITLE_Y * s)
    T.close:size(Font_Size(11))
    T.close:pos(pos.x + (BASE_W - CLOSE_X) * s, pos.y + TITLE_Y * s)
    -- tabs
    for ti = 1, #TABS do
        local r = layout.tabs[ti]
        if r then
            local tx, ty, tw, th = Screen_Rect(r)
            Band(O.tab_pills[ti], tx + tw / 2, ty + th / 2, tw, th, PILL)
            Band(O.tab_marks[ti], tx + tw / 2, ty + th / 2, tw - 2 * s, th - 2 * s, FILL)
            O.tab_marks[ti]:color(120, 230, 140)
            O.tab_marks[ti]:alpha(80)
            T.tab_labels[ti]:size(Font_Size(8))
            Center_Text(T.tab_labels[ti], tx + tw / 2, ty + th / 2)
        end
        O.tab_pills[ti]:visible(full and r ~= nil)
        O.tab_marks[ti]:visible(full and r ~= nil and ti == current_tab)
        T.tab_labels[ti]:visible(full and r ~= nil)
    end
    -- section headers (only the current tab's)
    for si = 1, #SECTIONS do
        local r = layout.headers[si]
        if r then
            local hx, hy, hw, hh = Screen_Rect(r)
            Band(O.headers[si], hx + hw / 2, hy + hh / 2, hw, hh, PILL)
            T.headers[si]:size(Font_Size(10))
            T.headers[si]:pos(hx + 8 * s, hy + 1 * s)
        end
        O.headers[si]:visible(full and r ~= nil)
        T.headers[si]:visible(full and r ~= nil)
    end
    -- buttons
    local armed = os.clock() < confirm_until
    for _, b in ipairs(ALL) do
        local r = layout.buttons[b.i]
        local visible = full and r ~= nil
        O.pills[b.i]:visible(visible)
        T.labels[b.i]:visible(visible)
        if O.slider_tracks and O.slider_tracks[b.i] then
            O.slider_tracks[b.i]:visible(visible and b.slider_widget ~= nil)
            O.slider_fills[b.i]:visible(visible and b.slider_widget ~= nil)
            T.slider_vals[b.i]:visible(visible and b.slider_widget ~= nil)
            T.slider_minus[b.i]:visible(visible and b.slider_widget ~= nil)
            T.slider_plus[b.i]:visible(visible and b.slider_widget ~= nil)
        end
        if r then
            local bx, by, bw, bh = Screen_Rect(r)
            b.x, b.y, b.w, b.h = bx, by, bw, bh
            local gated = Is_Gated(b)
            Band(O.pills[b.i], bx + bw / 2, by + bh / 2, bw, bh, PILL)
            if b.slider_widget and O.slider_tracks and O.slider_tracks[b.i] then
                local sw = b.slider_widget
                local val = sw.get()
                local ratio = math.max(0, math.min(1, (val - sw.min) / math.max(0.001, sw.max - sw.min)))
                -- Top row: Title on left, Value on right (matching mockup)
                T.labels[b.i]:size(Font_Size(9))
                T.labels[b.i]:text(sw.title)
                T.labels[b.i]:pos(bx + 6 * s, by + 3 * s)
                T.slider_vals[b.i]:size(Font_Size(9))
                T.slider_vals[b.i]:text((math.abs(val * 10 - math.floor(val * 10 + 0.5)) > 0.01) and string.format('%.2f', val) or string.format('%.1f', val))
                local vw = T.slider_vals[b.i]:extents()
                T.slider_vals[b.i]:pos(bx + bw - (vw or 24) - 6 * s, by + 3 * s)
                -- Bottom row: [-] on left edge, track bar in middle, [+] on right edge
                local edge_w = 16 * s
                local track_x = bx + edge_w
                local track_w = math.max(10 * s, bw - edge_w * 2)
                local bar_cy = by + 25 * s
                local bar_h = 10 * s
                b.slider_track_x = track_x
                b.slider_track_w = track_w
                b.slider_edge_w = edge_w
                T.slider_minus[b.i]:size(Font_Size(11))
                Center_Text(T.slider_minus[b.i], bx + edge_w / 2, bar_cy - 1 * s)
                T.slider_plus[b.i]:size(Font_Size(11))
                Center_Text(T.slider_plus[b.i], bx + bw - edge_w / 2, bar_cy - 1 * s)
                Band(O.slider_tracks[b.i], track_x + track_w / 2, bar_cy, track_w, bar_h, FILL)
                local fill_w = math.max(2 * s, track_w * ratio)
                Band(O.slider_fills[b.i], track_x + fill_w / 2, bar_cy, fill_w, bar_h, FILL)
            else
                T.labels[b.i]:size(Font_Size(Label_Base(cur_label[b.i] or '')))
                Center_Text(T.labels[b.i], bx + bw / 2, by + bh / 2)
            end
            -- grey text when the leader is needed; red overlay while waiting
            -- for the second click; green overlay while on
            if gated then
                T.labels[b.i]:color(140, 140, 150)
            else
                T.labels[b.i]:color(255, 255, 255)
            end
            local mark = O.marks[b.i]
            local waiting = (b.i == confirm_index) and armed
            if gated then
                mark:color(0, 0, 0)
                mark:alpha(150)
            elseif waiting then
                mark:color(255, 70, 70)
                mark:alpha(115)
            elseif b.red_green_toggle and not Is_Active(b) then
                mark:color(255, 70, 70)
                mark:alpha(90)
            else
                mark:color(120, 230, 140)
                mark:alpha(80)
            end
            Band(mark, bx + bw / 2, by + bh / 2, bw - 2 * s, bh - 2 * s, FILL)
            mark:visible(visible and (gated or waiting or Is_Active(b) or b.red_green_toggle))
        else
            O.marks[b.i]:visible(false)
        end
    end
    -- hover glow
    local hover_rect = hover and layout.buttons[hover]
    if hover_rect then
        local bx, by, bw, bh = Screen_Rect(hover_rect)
        O.hover:pos(bx - 8 * s, by - 6 * s)
        O.hover:size(bw + 16 * s, bh + 12 * s)
    end
    O.hover:visible(full and hover_rect ~= nil)
    for _, key in ipairs({ 'top', 'mid', 'bottom', 'track', 'fill' }) do
        O[key]:visible(shown)
    end
    T.title:visible(shown)
    for _, img in pairs(O.title_icons or {}) do
        img:visible(shown)
    end
    T.status:visible(shown)
    T.minimize:visible(shown)
    T.close:visible(shown)
end
local Render   -- defined further down (Toggle_Game_Mute needs it)
-- Moves only the hover glow (cheap), instead of re-laying out the whole panel.
local function Update_Hover()
    if not built then
        return
    end
    local r = hover and layout.buttons[hover]
    if r and shown and not minimized then
        local bx, by, bw, bh = Screen_Rect(r)
        O.hover:pos(bx - 8 * scale, by - 6 * scale)
        O.hover:size(bw + 16 * scale, bh + 12 * scale)
        O.hover:visible(true)
    else
        O.hover:visible(false)
    end
end
-- The game only knows a text's size after it has drawn it once, so labels are
-- re-centred one time shortly after anything changed (no permanent loop).
local settle_pending = false
local function Schedule_Settle()
    if settle_pending then
        return
    end
    settle_pending = true
    coroutine.schedule(function()
        settle_pending = false
        if built and shown and not minimized then
            pcall(Layout, true)
        end
    end, 0.2)
end
-- Mute/unmute via FFXI chat commands (toggles each time).
-- /mutebgm = background music, /mutese = sound effects.
function Toggle_Game_Mute()
    windower.send_command('input /mutebgm')
    windower.send_command('input /mutese')
    game_muted = not game_muted
    if game_muted then
        windower.add_to_chat(2, '[Domo] Mute toggled ON (/mutebgm + /mutese). Click again to toggle back.')
    else
        windower.add_to_chat(2, '[Domo] Mute toggled OFF (/mutebgm + /mutese).')
    end
    if Render then Render() end
end
-- Zoning resets the game's music, so the button goes back to OFF with it (display only).
windower.register_event('zone change', function()
    if game_muted then
        game_muted = false
        if Render then
            pcall(Render)
        end
    end
end)
-- Panel scale ±1% (saved with position). Mouse wheel still steps by 5%.
function Bump_UI_Scale(delta)
    scale = math.max(0.55, math.min(2.0, (scale or 1.0) + (delta or 0)))
    Layout(true)
    Schedule_Settle()
    Save_Pos()
end
local text_cache = {}
local function Set_Text(key, obj, value)
    if text_cache[key] ~= value then
        text_cache[key] = value
        obj:text(value)
    end
end
-- Title bar: job/sub + master level, with JP progress for level-99 jobs
-- that have not reached ML99. Stored JP is refreshed on job change or every
-- 30 minutes so the title does not poll the job-point table continuously.
local jp_display_cache = nil
local jp_display_job = nil
local jp_display_refreshed_at = 0
local JP_DISPLAY_REFRESH_SECONDS = 1800
local function Job_Point_Display(player, master_level)
    local main_level = tonumber(player and player.main_job_level) or 0
    local ml = tonumber(master_level) or 0
    if main_level < 99 or ml >= 99 then
        return nil
    end
    local job = tostring(player.main_job or current_job or ''):lower()
    if job == '' then return nil end
    local now = os.time()
    if jp_display_job ~= job or now - jp_display_refreshed_at >= JP_DISPLAY_REFRESH_SECONDS then
        local jp = player.job_points and player.job_points[job]
        if jp then
            jp_display_cache = (tonumber(jp.jp_spent) or 0) + (tonumber(jp.jp) or 0)
        else
            jp_display_cache = nil
        end
        jp_display_job = job
        jp_display_refreshed_at = now
    end
    if jp_display_cache == nil then return nil end
    return string.format('JP %d / 2100', jp_display_cache)
end
local function Panel_Title()
    local player = windower.ffxi.get_player()
    if not player then
        return 'Domo'
    end
    local main = player.main_job or current_job or ''
    local sub = player.sub_job or ''
    if type(main) == 'string' then main = main:upper() end
    if type(sub) == 'string' then sub = sub:upper() end
    local jobs
    if main ~= '' and sub ~= '' and sub ~= 'NON' and sub ~= 'NONE' then
        jobs = main .. '/' .. sub
    elseif main ~= '' then
        jobs = main
    else
        jobs = nil
    end
    local ml = player.master_level
    if (ml == nil or ml == 0) and my_master_level ~= nil then
        ml = my_master_level
    end
    local parts = { 'Domo' }
    if jobs then
        parts[#parts + 1] = jobs
    end
    if type(ml) == 'number' and ml > 0 then
        parts[#parts + 1] = 'ML' .. tostring(ml)
    end
    local jp_label = Job_Point_Display(player, ml)
    if jp_label then
        parts[#parts + 1] = jp_label
    end
    return table.concat(parts, ' ')
end
local function Update_Slider(b)
    if not built or not b or not b.slider_widget or not O.slider_tracks or not O.slider_tracks[b.i] then
        return
    end
    local s = scale
    local sw = b.slider_widget
    local val = sw.get()
    local ratio = math.max(0, math.min(1, (val - sw.min) / math.max(0.001, sw.max - sw.min)))
    T.slider_vals[b.i]:text((math.abs(val * 10 - math.floor(val * 10 + 0.5)) > 0.01) and string.format('%.2f', val) or string.format('%.1f', val))
    local vw = T.slider_vals[b.i]:extents()
    T.slider_vals[b.i]:pos((b.x or 0) + (b.w or 0) - (vw or 24) - 6 * s, (b.y or 0) + 3 * s)
    local track_x = b.slider_track_x or ((b.x or 0) + 16 * s)
    local track_w = b.slider_track_w or math.max(10 * s, (b.w or 0) - 32 * s)
    local bar_cy = (b.y or 0) + 25 * s
    local bar_h = 10 * s
    local fill_w = math.max(2 * s, track_w * ratio)
    Band(O.slider_fills[b.i], track_x + fill_w / 2, bar_cy, fill_w, bar_h, FILL)
end
function Render(force_resolve)
    if not built then
        return
    end
    if not shown and not force_resolve then
        Place_Icon()
        return
    end
    local tab_name = TABS[current_tab] or ''
    if force_resolve or tab_name == 'Trusts' then
        Resolve_Trust_Slots()
    end
    if force_resolve or tab_name == 'Job' then
        Resolve_Food_Slots()
        Resolve_Job_Settings()
    end
    local status, color = Status()
    Set_Text('title', T.title, Panel_Title())
    Set_Text('status', T.status, status)
    T.status:color(color[1], color[2], color[3])
    O.fill:color(color[1], color[2], color[3])
    local armed = os.clock() < confirm_until
    for _, b in ipairs(ALL) do
        local label = (b.confirm and armed) and 'Sure?' or Current_Label(b)
        cur_label[b.i] = label
        Set_Text(b.i, T.labels[b.i], label)
    end
    for si, sec in ipairs(SECTIONS) do
        Set_Text('h' .. si, T.headers[si], (collapsed[si] and '[+]  ' or '[-]  ') .. sec.title)
    end
    Set_Text('min', T.minimize, minimized and '+' or '-')
    for ti = 1, #TABS do
        Set_Text('tab' .. ti, T.tab_labels[ti], TABS[ti])
    end
    Layout()
    Schedule_Settle()
end
-- TOOLTIP
-- A floating box next to the cursor. It is the last text created, so it
-- draws on top of everything else.
local function Wrap(text, width)
    local lines, line = {}, ''
    for word in text:gmatch('%S+') do
        if line ~= '' and #line + #word + 1 > width then
            lines[#lines + 1] = line
            line = word
        else
            line = (line == '') and word or (line .. ' ' .. word)
        end
    end
    if line ~= '' then
        lines[#lines + 1] = line
    end
    return table.concat(lines, '\n')
end
local function Tip_For_Hover()
    if hover then
        local b = ALL[hover]
        if not b then
            return nil
        end
        local tip = b.tip
        local text = type(tip) == 'function' and (Safe(tip) or '') or (tip or '')
        if b.disabled then
            -- keep tip as-is (e.g. fishing 404) — not a leader gate
        elseif Is_Gated(b) then
            text = 'LEADER ONLY: you are not the party leader. ' .. text
        end
        return 'b' .. hover, text
    elseif hover_tab then
        return 't' .. hover_tab, TAB_TIPS[hover_tab]
    elseif hover_ticon then
        return 'i' .. hover_ticon, (Domo_SneakInvis_Tips and Domo_SneakInvis_Tips[hover_ticon]) or TITLE_ICON_TIPS[hover_ticon]
    end
    return nil
end
local function Update_Tooltip()
    if not built then
        return
    end
    local key, text
    if shown and (not minimized or hover_ticon) and not drag then
        key, text = Tip_For_Hover()
    end
    if not key or not text or text == '' then
        tip_key = nil
        T.tip:visible(false)
        return
    end
    local wrapped = Wrap(text, TIP_WRAP)
    if wrapped ~= tip_text then
        tip_text = wrapped
        T.tip:text(wrapped)
    end
    if key ~= tip_key then
        -- New target: measure the text off-screen, show it after a short delay.
        tip_key, tip_since = key, os.clock()
        T.tip:size(TIP_SIZE)
        T.tip:pos(-3000, -3000)
        T.tip:visible(true)
        return
    end
    if os.clock() - tip_since < TIP_DELAY then
        return
    end
    local w, h = T.tip:extents()
    local settings_ui = Safe(function() return windower.get_windower_settings() end) or {}
    local sx, sy = settings_ui.ui_x_res or 1920, settings_ui.ui_y_res or 1080
    local tx, ty = mouse_x + 18, mouse_y + 22
    w, h = (w or 0) + 14, (h or 0) + 14
    if tx + w > sx then
        tx = mouse_x - w - 8
    end
    if ty + h > sy then
        ty = mouse_y - h - 8
    end
    T.tip:pos(math.max(0, tx), math.max(0, ty))
    T.tip:visible(true)
end
-- SKIN
Apply_Skin = function(index)
    skin_index = math.max(1, math.min(#SKINS, index))
    if built then
        local dir = ASSETS .. SKINS[skin_index].dir .. '\\'
        O.top:path(dir .. 'BgTop.png')
        O.mid:path(dir .. 'BgMid.png')
        O.bottom:path(dir .. 'BgBottom.png')
        Layout()
    end
    Save_Pos()
end
-- ACTIONS
-- Runs the party command on this character, then tells the rest of the
-- party. Your own party chat is not echoed back to you, so without the
-- first step the character you click on would never act.
local function Send_Party(text)
    -- Local handler first, then one queued party line (never raw multi-/p).
    Run('party ' .. text)
    local party = windower.ffxi.get_party()
    if party and (party.party1_count or 1) > 1 then
        if Party_Say then
            Party_Say(text)
        else
            windower.send_command('input /p ' .. text)
        end
    end
end
local function Send_Phrase(key)
    local phrase = (Party_Phrase_Text and Party_Phrase_Text(key)) or FALLBACK_PHRASES[key]
    if phrase then
        Send_Party(phrase)
    end
end
local function Hide_Panel()
    shown = false
    hover, hover_tab = nil, nil
    Layout()
    Update_Tooltip()
    Save_Pos()
windower.add_to_chat(2, '[Domo] Panel hidden. Click the Domo Icon to reopen it.')
end
local function Press_Button(idx)
    local b = ALL[idx]
    if not b then
        return
    end
    if Is_Gated(b) then
        if b.disabled then
            windower.add_to_chat(167, '[Domo] ' .. (b.disabled_msg or '404. Will to code this not found'))
            return
        end
        windower.add_to_chat(167, '[Domo] That needs the party leader, and you are not the leader.'
            .. (b.trust and ' Use the Party Trusts tab to ask the leader.' or ''))
        return
    end
    if b.confirm and os.clock() >= confirm_until then
        confirm_until = os.clock() + CONFIRM_SECONDS
        Render()
        return
    end
    confirm_until = 0
    if b.party then
        Send_Phrase(b.party)
    elseif b.scale_bar then
        -- Click position along the button → scale 0.50 .. 2.50
        local left = b.x or 0
        local width = (b.w or (BASE_W * 0.45)) 
        if width < 1 then width = 1 end
        local frac = (mouse_x - left) / width
        if frac < 0 then frac = 0 end
        if frac > 1 then frac = 1 end
        local new_scale = 0.50 + frac * 2.0
        scale = math.floor(new_scale * 100 + 0.5) / 100
        scale = math.max(0.50, math.min(2.50, scale))
        Layout(true)
        Schedule_Settle()
        if Domo_Save_UI_Pos then Domo_Save_UI_Pos() end
    elseif b.start_stop then
        -- Single toggle: start when stopped, stop when running.
        if Start_Engine then
            Send_Phrase('stop')
        else
            Send_Phrase('start')
        end
    elseif b.mute_toggle then
        Toggle_Game_Mute()
    elseif b.run then
        b.run()
    elseif b.partytext then
        Send_Party(b.partytext)
    elseif b.cycle then
        Advance_Cycle(b.cycle)
    elseif b.toggle then
        Run(b.toggle .. (Is_Active(b) and ' off' or ' on'))
    elseif b.cmd then
        Run(b.cmd)
    end
    Render()
    -- the command has run by then; pick up the new state quickly
    coroutine.schedule(Render, 0.4)
end
local function Activate(kind, idx)
    if kind == 'button' then
        Press_Button(idx)
    elseif kind == 'tab' then
        current_tab = idx
        hover, hover_tab = nil, nil
        Render()
        Save_Pos()
    elseif kind == 'header' then
        collapsed[idx] = not collapsed[idx]
        if not collapsed[idx] and SECTIONS[idx] then
            -- Opening a section closes the other sections on this tab.
            for si, sec in ipairs(SECTIONS) do
                if si ~= idx and sec.tab == SECTIONS[idx].tab then
                    collapsed[si] = true
                    -- Keep zone-group visibility in sync when a section closes.
                    if sec.accordion_key and cleanup_collapsed then
                        cleanup_collapsed[sec.accordion_key] = true
                    end
                end
            end
            -- One click: open section AND show its zone-group buttons.
            local ak = SECTIONS[idx].accordion_key
            if ak and cleanup_collapsed then
                cleanup_collapsed[ak] = false
                if Accordion_Open_Group then Accordion_Open_Group(ak) end
            end
        elseif collapsed[idx] and SECTIONS[idx] and SECTIONS[idx].accordion_key and cleanup_collapsed then
            cleanup_collapsed[SECTIONS[idx].accordion_key] = true
        end
        Render()
        Save_Pos()
    elseif kind == 'ticon' then
        if idx == 'invis' and Domo_Do_Invisible then
            Domo_Do_Invisible()
        elseif idx == 'sneak' and Domo_Do_Sneak then
            Domo_Do_Sneak()
        elseif idx == 'deodorize' and Domo_Do_Deodorize then
            Domo_Do_Deodorize()
        end
    elseif kind == 'minimize' then
        minimized = not minimized
        hover, hover_tab = nil, nil
        Render()
        Save_Pos()
    elseif kind == 'status' then
        Run(Start_Engine and 'stop' or 'start')
        coroutine.schedule(Render, 0.4)
    elseif kind == 'close' then
        Hide_Panel()
    end
end
-- MOUSE
-- kind: 0 move, 1 left down, 2 left up, 10 wheel. Only the left button is
-- used; right-click is left alone for the game. Returning true keeps the
-- click from also reaching the game underneath the panel.
-- The launcher icon is always interactive (even when the panel is hidden).
-- Bottom-right corner hit for drag-resize (TrustSupport-style scale change).
local RESIZE_EDGE = 14
local function In_Resize_Corner(mx, my)
    if not shown or minimized or not layout then return false end
    local right = pos.x + BASE_W * scale
    local bottom = pos.y + (layout.height or 100) * scale
    return mx >= right - RESIZE_EDGE * scale and mx <= right + 4
        and my >= bottom - RESIZE_EDGE * scale and my <= bottom + 4
end
windower.register_event('mouse', function(kind, x, y, delta, blocked)
    mouse_x, mouse_y = x, y
    if blocked or not built then
        return
    end
    -- ONLY return true when the event is on Domo UI so TrustSupport / others
    -- still receive clicks on their icons and panels.
    -- ---- launcher icon (always on) ----
    if icon_drag then
        if kind == 0 then
            icon_pos.x = math.max(0, x - icon_drag.dx)
            icon_pos.y = math.max(0, y - icon_drag.dy)
            Place_Icon()
            return true
        elseif kind == 2 then
            icon_drag = nil
            icon_pressed = false
            Save_Pos()
            return true
        end
        return true
    end
    if icon_pressed and kind == 0
        and (math.abs(x - icon_pressed.x) > DRAG_THRESHOLD
            or math.abs(y - icon_pressed.y) > DRAG_THRESHOLD)
    then
        icon_drag = { dx = icon_pressed.x - icon_pos.x, dy = icon_pressed.y - icon_pos.y }
        icon_pressed = false
        Place_Icon()
        return true
    end
    if kind == 1 and In_Icon(x, y) then
        icon_pressed = { x = x, y = y }
        return true
    end
    if kind == 2 and icon_pressed then
        icon_pressed = false
        if In_Icon(x, y) then
            shown = not shown
            hover, hover_tab = nil, nil
            if shown then
                Render()
            else
                Layout()
                Update_Tooltip()
            end
            Save_Pos()
            return true
        end
        return -- released off icon: do not steal
    end
    if not shown then
        return
    end
    if slider_drag then
        local sw = slider_drag.slider_widget
        if kind == 0 and sw and slider_drag.slider_track_w then
            local frac = math.max(0, math.min(1, (x - slider_drag.slider_track_x) / slider_drag.slider_track_w))
            local raw = sw.min + frac * (sw.max - sw.min)
            if sw.step and sw.step > 0 then raw = math.floor(raw / sw.step + 0.5) * sw.step end
            raw = math.max(sw.min, math.min(sw.max, raw))
            if sw.set then sw.set(raw) end
            Update_Slider(slider_drag)
            return true
        elseif kind == 2 then
            Update_Slider(slider_drag)
            slider_drag = nil
            return true
        end
        return true
    end
    if resize_drag then
        if kind == 0 then
            local dx = x - resize_drag.start_x
            local dy = y - resize_drag.start_y
            local delta = (dx + dy) * 0.0015
            scale = math.max(0.55, math.min(2.0, resize_drag.start_scale + delta))
            Layout(true)
            Schedule_Settle()
            return true
        elseif kind == 2 then
            resize_drag = nil
            Save_Pos()
            return true
        end
        return true
    end
    if pressed and kind == 0
        and (math.abs(x - pressed.x) > DRAG_THRESHOLD or math.abs(y - pressed.y) > DRAG_THRESHOLD)
    then
        drag = { dx = pressed.x - pos.x, dy = pressed.y - pos.y }
        pressed = nil
        hover, hover_tab = nil, nil
    end
    if drag then
        if kind == 0 then
            pos.x = math.max(0, x - drag.dx)
            pos.y = math.max(0, y - drag.dy)
            Layout(true)
            return true
        elseif kind == 2 then
            drag = nil
            Save_Pos()
            return true
        end
        return true
    end
    local target, idx = Target_At(x, y)
    local inside = In_Panel(x, y)
    if kind == 0 then
        -- Hover only — never block mouse-move (other addons need it).
        if inside then
            local hb = (target == 'button') and idx or nil
            local ht = (target == 'tab') and idx or nil
            local hi = (target == 'ticon') and idx or nil
            if hb ~= hover or ht ~= hover_tab or hi ~= hover_ticon then
                hover, hover_tab, hover_ticon = hb, ht, hi
                Update_Hover()
                Update_Tooltip()
                if (hover or hover_tab or hover_ticon) and Schedule_Tip_Wake then
                    Schedule_Tip_Wake()
                end
            end
        elseif hover or hover_tab or hover_ticon then
            hover, hover_tab, hover_ticon = nil, nil, nil
            Update_Hover()
            Update_Tooltip()
        end
        return
    end
    if kind == 1 then
        if In_Resize_Corner(x, y) then
            resize_drag = { start_x = x, start_y = y, start_scale = scale }
            return true
        end
        if inside then
            if target == 'button' and ALL[idx] and ALL[idx].slider_widget then
                local sb = ALL[idx]
                local sw = sb.slider_widget
                local edge = sb.slider_edge_w or (16 * scale)
                if x <= (sb.x or 0) + edge then
                    local st = sw.step or 1
                    if sw.bump then
                        sw.bump(-st)
                    elseif sw.set and sw.get then
                        sw.set((tonumber(sw.get()) or sw.min or 0) - st)
                    end
                    Update_Slider(sb)
                elseif x >= (sb.x or 0) + (sb.w or 0) - edge then
                    local st = sw.step or 1
                    if sw.bump then
                        sw.bump(st)
                    elseif sw.set and sw.get then
                        sw.set((tonumber(sw.get()) or sw.min or 0) + st)
                    end
                    Update_Slider(sb)
                else
                    slider_drag = sb
                    if sb.slider_track_w and sb.slider_track_w > 0 then
                        local frac = math.max(0, math.min(1, (x - sb.slider_track_x) / sb.slider_track_w))
                        local raw = sw.min + frac * (sw.max - sw.min)
                        if sw.step and sw.step > 0 then raw = math.floor(raw / sw.step + 0.5) * sw.step end
                        raw = math.max(sw.min, math.min(sw.max, raw))
                        if sw.set then sw.set(raw) end
                        Update_Slider(sb)
                    end
                end
                return true
            elseif target then
                pressed = { kind = target, idx = idx, x = x, y = y }
            else
                drag = { dx = x - pos.x, dy = y - pos.y }
            end
            return true
        end
        return -- outside Domo: leave for TrustSupport etc.
    end
    if kind == 2 and pressed then
        local p = pressed
        pressed = nil
        if target == p.kind and idx == p.idx then
            Activate(p.kind, p.idx)
        end
        return true -- press began on Domo
    end
    if kind == 10 and inside then
        scale = math.max(0.55, math.min(2.0, scale + ((delta or 0) > 0 and 0.05 or -0.05)))
        Layout(true)
        Schedule_Settle()
        Save_Pos()
        return true
    end
end)
-- SET UP
local function Create()
    if not windower.file_exists(ASSETS .. 'BarBG.png') then
        windower.add_to_chat(167, '[Domo] Button panel assets missing: expected ' .. ASSETS .. 'BarBG.png')
        return
    end
    Load_Pos()
    local skin = ASSETS .. SKINS[skin_index].dir .. '\\'
    -- Launcher icon (TrustSupport-style): always visible, click toggles panel.
    if windower.file_exists(ASSETS .. 'domologo.png') then
        O.icon = Make_Image(ASSETS .. 'domologo.png', ICON_SIZE, ICON_SIZE)
        Place_Icon()
    end
    -- Creation order is draw order: frame, glow, headers, tabs, pills, marks, strip.
    O.top = Make_Image(skin .. 'BgTop.png', BASE_W, 21)
    O.mid = Make_Image(skin .. 'BgMid.png', BASE_W, 100)
    O.bottom = Make_Image(skin .. 'BgBottom.png', BASE_W, 21)
    O.hover = Make_Image(ASSETS .. 'Hover.png', BTN_W, BTN_H,
        { alpha = 200, red = 110, green = 215, blue = 255 })
    O.headers = {}
    for si = 1, #SECTIONS do
        O.headers[si] = Make_Image(ASSETS .. 'BarBG.png', 128, 64)
    end
    O.tab_pills, O.tab_marks = {}, {}
    for ti = 1, #TABS do
        O.tab_pills[ti] = Make_Image(ASSETS .. 'BarBG.png', 128, 64)
        O.tab_marks[ti] = Make_Image(ASSETS .. 'Bar.png', 102, 64,
            { alpha = 80, red = 120, green = 230, blue = 140 })
    end
    O.pills, O.marks = {}, {}
    O.slider_tracks, O.slider_fills = {}, {}
    T.slider_vals, T.slider_minus, T.slider_plus = {}, {}, {}
    for _, b in ipairs(ALL) do
        O.pills[b.i] = Make_Image(ASSETS .. 'BarBG.png', 128, 64)
        O.marks[b.i] = Make_Image(ASSETS .. 'Bar.png', 102, 64,
            { alpha = 80, red = 120, green = 230, blue = 140 })
        if b.slider_widget then
            O.slider_tracks[b.i] = Make_Image(ASSETS .. 'Bar.png', 102, 64,
                { alpha = 180, red = 120, green = 125, blue = 135 })
            O.slider_fills[b.i] = Make_Image(ASSETS .. 'Bar.png', 102, 64,
                { alpha = 240, red = 165, green = 180, blue = 255 })
            T.slider_vals[b.i] = Make_Text('0.0', 9)
            T.slider_minus[b.i] = Make_Text('-', 11)
            T.slider_plus[b.i] = Make_Text('+', 11)
        end
    end
    O.track = Make_Image(ASSETS .. 'BarBG.png', 128, 64)
    O.fill = Make_Image(ASSETS .. 'Bar.png', 102, 64)
    T.title = Make_Text('Domo', 12)
    O.title_icons = {}
    for _, name in ipairs(TITLE_ICON_ORDER) do
        O.title_icons[name] = Make_Image(ASSETS .. 'icons\\' .. name .. '.png', TITLE_ICON_SIZE, TITLE_ICON_SIZE)
    end
    T.status = Make_Text('', 11, true)
    T.close = Make_Text('x', 12)
    T.close:color(190, 190, 200)
    T.minimize = Make_Text('-', 12)
    T.minimize:color(190, 190, 200)
    T.tab_labels = {}
    for ti = 1, #TABS do
        T.tab_labels[ti] = Make_Text(TABS[ti], 10)
    end
    T.headers, T.labels = {}, {}
    for si = 1, #SECTIONS do
        T.headers[si] = Make_Text('', 10)
        T.headers[si]:color(200, 200, 215)
    end
    for _, b in ipairs(ALL) do
        T.labels[b.i] = Make_Text(Current_Label(b), 11)
    end
    -- Last, so it draws above everything.
    T.tip = texts.new('', {
        pos = { x = -3000, y = -3000 },
        bg = { alpha = 245, red = 18, green = 18, blue = 36, visible = true },
        padding = 6,
        flags = { draggable = false },
        text = {
            font = 'Arial', size = TIP_SIZE, alpha = 255, red = 255, green = 255, blue = 255,
            stroke = { width = 1, alpha = 200, red = 0, green = 0, blue = 0 },
        },
    })
    T.tip:visible(false)
    built = true
    Render(true)
end
-- Event-driven UI: no permanent full-render or tooltip polling loops.
-- Lightweight status watcher only updates the top status strip when visible.
local last_status_str = nil
local last_confirm_armed = false
local W = { btn_sig = {}, slot_sig = nil, tick = 0 }
-- Cheap check of what the panel is showing right now. Nothing is redrawn
-- unless something actually changed, so an idle panel costs almost nothing.
local function Light_Refresh()
    Set_Text('title', T.title, Panel_Title())
    if minimized or slider_drag then
        return
    end
    local armed = os.clock() < confirm_until
    local changed = false
    for _, b in ipairs(ALL) do
        if layout.buttons[b.i] then
            local label = (b.confirm and armed) and 'Sure?' or Current_Label(b)
            local sig = tostring(label) .. '|' .. (Is_Active(b) and 1 or 0) .. (Is_Gated(b) and 1 or 0)
            if b.slider_widget then
                sig = sig .. '|' .. tostring(b.slider_widget.get())
            end
            if W.btn_sig[b.i] ~= sig then
                W.btn_sig[b.i] = sig
                changed = true
            end
        end
    end
    -- Trust / food lists: only looked at on the tab that shows them, once a second.
    if W.tick % 2 == 0 then
        local tab_name = TABS[current_tab]
        local sig
        if tab_name == 'Trusts' then
            sig = 'T' .. table.concat(Trusts_In_Party(), ',')
                .. '#' .. #((Get_Known_Trusts and Get_Known_Trusts()) or {})
        elseif tab_name == 'Job' then
            local parts = {}
            for _, e in ipairs((Scan_Inventory_Foods and Scan_Inventory_Foods()) or {}) do
                parts[#parts + 1] = e.name .. 'x' .. tostring(e.count)
            end
            local p = windower.ffxi.get_player()
            sig = 'J' .. table.concat(parts, ',') .. '#' .. tostring(p and p.main_job)
                .. '/' .. tostring(p and p.sub_job)
        end
        if sig and W.slot_sig and sig ~= W.slot_sig then
            changed = true
        end
        W.slot_sig = sig
    end
    if changed then
        Render()
    end
end
local function Watch_Status_Only()
    if not built or not shown then
        return
    end
    W.tick = W.tick + 1
    local status, color = Status()
    if status ~= last_status_str then
        last_status_str = status
        Set_Text('status', T.status, status)
        T.status:color(color[1], color[2], color[3])
        O.fill:color(color[1], color[2], color[3])
    end
    local armed = os.clock() < confirm_until
    if armed ~= last_confirm_armed then
        last_confirm_armed = armed
        Render()
    end
    Light_Refresh()
end
coroutine.schedule(function()
    while true do
        if built and shown then
            pcall(Watch_Status_Only)
        end
        coroutine.sleep(0.5)
    end
end, 1)
-- Tooltip wakes up only while hovering over a button or tab.
local tip_timer_running = false
function Schedule_Tip_Wake()
    if tip_timer_running then
        return
    end
    tip_timer_running = true
    coroutine.schedule(function()
        while built and shown and not minimized and (hover or hover_tab) do
            pcall(Update_Tooltip)
            coroutine.sleep(0.08)
        end
        tip_timer_running = false
        pcall(Update_Tooltip)
    end, TIP_DELAY)
end
windower.register_event('logout', function()
    local was = shown
    shown = false
    pcall(Layout)
    pcall(Update_Tooltip)
    shown = was
end)
windower.register_event('login', function()
    pcall(Render, true)
end)
windower.register_event('unload', function()
    if not built then
        return
    end
    built = false
    local function Kill(obj)
        if type(obj) == 'table' and obj.destroy then
            obj:destroy()
        elseif type(obj) == 'table' then
            for _, o in pairs(obj) do
                Kill(o)
            end
        end
    end
    Kill(O)
    Kill(T)
end)
function UI_Command(command, args)
    if command ~= 'ui' then
        return false
    end
    local sub = args and args[2]
    if sub == 'skin' then
        local want = tostring(args[3] or ''):lower()
        for i, sk in ipairs(SKINS) do
            if sk.dir == want then
                Apply_Skin(i)
                windower.add_to_chat(2, '[Domo] Panel skin: ' .. sk.name .. '.')
                return true
            end
        end
        windower.add_to_chat(167, '[Domo] //domo ui skin ffxi  or  //domo ui skin ffxiv')
        return true
    end
    if sub == 'reset' then
        pos.x, pos.y = DEFAULT_POS.x, DEFAULT_POS.y
        scale = 1.20
        shown = true
        minimized = false
        current_tab = 1
        collapsed = {}
        for si = 1, #SECTIONS do
            collapsed[si] = false
        end
        Apply_Skin(1)
    elseif sub == 'show' then
        shown = true
    elseif sub == 'hide' then
        shown = false
    else
        shown = not shown
    end
    hover, hover_tab = nil, nil
    if shown then
        Render()
    else
        Layout()
        Update_Tooltip()
    end
    Save_Pos()
    windower.add_to_chat(2, '[Domo] Panel ' .. (shown and 'shown.' or 'hidden.'))
end
Create()
