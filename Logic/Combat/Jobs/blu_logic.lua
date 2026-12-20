-- ============================================================================
-- Logic/Combat/Jobs/blu_logic.lua
-- Blue Mage WIP: spell-set caching (0x0AA + fallback), AzureSets cycle/hotkey,
-- and role/bucket-aware buff/cure/debuff/nuke helpers.
-- ============================================================================

local packets = require('packets')
local res = require('resources')

settings.blu_sets = settings.blu_sets or { 'tp_dw', 'cleave', 'sortie_a', 'sortie_b' }
settings.blu_set_index = tonumber(settings.blu_set_index) or 1
settings.blu_hotkey = settings.blu_hotkey or ''
settings.blu_aoe_nukes = (settings.blu_aoe_nukes == true)

local blu_set_spells = {}          -- [spell_id] = true (currently equipped BLU slots)
local blu_set_ready = false
local blu_set_swapping_until = 0
local blu_bound_hotkey = nil
local blu_last_swap_at = 0

BLU_BUFF_CANDIDATES = {
    'Erratic Flutter',
    'Occultation',
    'Mighty Guard',
    'Barrier Tusk',
    'Nat. Meditation',
    'Carcharian Verve',
    'Battery Charge',
    'Reactor Cool',
}
BLU_CURE_CANDIDATES = {
    'Magic Fruit',
    'Plenilune Embrace',
    'White Wind',
    'Restoral',
}
BLU_DEBUFF_CANDIDATES = {
    'Delta Thrust',
    'Barbed Crescent',
    'Reaving Wind',
    'Frightful Roar',
}
BLU_AOE_NUKES = {
    'Subduction',
    'Entomb',
    'Tenebral Crush',
    'Spectral Floe',
    'Searing Tempest',
    'Anvil Lightning',
}

BLU_SINGLE_TARGET_NUKES = {
    'Sinker Drill',
    'Delta Thrust',
    'Thrashing Assault',
    'Quadratic Continuum',
    'Amorphic Spikes',
    'Empty Thrash',
    'Rending Deluge',
    'Benthic Typhoon',
}

local function blu_save_settings()
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    elseif config then
        local p = windower.ffxi.get_player()
        if p then pcall(config.save, settings, p.name) end
    end
end

local function blu_is_main_job()
    local p = windower.ffxi.get_player()
    return p and p.main_job == 'BLU'
end

local function blu_has_job()
    local p = windower.ffxi.get_player()
    return p and (p.main_job == 'BLU' or p.sub_job == 'BLU')
end

local function blu_spell_id(name)
    if not name or not res or not res.spells then return nil end
    local s = res.spells:with('en', name) or res.spells:with('name', name)
    return s and s.id or nil
end

-- Refresh cached spell set from Windower's learned spells as a baseline if 0x0AA
-- hasn't fired yet; 0x0AA overwrites with exact equipped Blue Magic slots.
function BLU_Refresh_Set_Cache(force_clear)
    if force_clear then
        blu_set_spells = {}
    end
    local known = windower.ffxi.get_spells()
    if type(known) ~= 'table' then return end
    if not blu_set_ready then
        blu_set_spells = {}
        for id, ok in pairs(known) do
            if ok then
                local sp = res.spells[id]
                if sp and sp.type == 'BlueMagic' then
                    blu_set_spells[id] = true
                end
            end
        end
    end
end

function BLU_Is_Swapping()
    return os.clock() < (blu_set_swapping_until or 0)
end

function BLU_Is_Spell_Set(spell_name)
    if not blu_has_job() then return false end
    local id = blu_spell_id(spell_name)
    if not id then return false end
    if not next(blu_set_spells) then
        BLU_Refresh_Set_Cache(false)
    end
    return blu_set_spells[id] == true
end

local function blu_can_cast(spell_name)
    if BLU_Is_Swapping() then return false end
    if isCasting or (isBusy or 0) > 0 or pending_cast then return false end
    if Follower_Idle and Follower_Idle() then return false end
    if Weakness_Pause_Active and Weakness_Pause_Active() then return false end
    if not BLU_Is_Spell_Set(spell_name) then return false end
    if Can_Cast_Spell then
        return Can_Cast_Spell(spell_name)
    end
    local p = windower.ffxi.get_player()
    local id = blu_spell_id(spell_name)
    if not p or not id then return false end
    local recasts = windower.ffxi.get_spell_recasts() or {}
    if (recasts[id] or 0) > 0 then return false end
    local sp = res.spells[id]
    return (p.vitals and p.vitals.mp or 0) >= (sp and sp.mp_cost or 0)
end

local function blu_pick_first(candidates)
    for _, name in ipairs(candidates or {}) do
        if blu_can_cast(name) then
            return name
        end
    end
    return nil
end

function BLU_Active_Set_Name()
    local list = settings.blu_sets or {}
    if #list == 0 then return 'default' end
    local idx = tonumber(settings.blu_set_index) or 1
    if idx < 1 or idx > #list then idx = 1 end
    settings.blu_set_index = idx
    return list[idx]
end

local function blu_unbind_hotkey()
    if blu_bound_hotkey then
        windower.send_command('unbind ' .. blu_bound_hotkey)
        blu_bound_hotkey = nil
    end
end

function BLU_Bind_Hotkey()
    blu_unbind_hotkey()
    if not blu_is_main_job() then return end
    local key = tostring(settings.blu_hotkey or ''):gsub('%s+', '')
    if key == '' then return end
    local mods, base = key:match('^([%^!@#~]*)(.+)$')
    if not mods then return end
    local wkey = (base:sub(1, 1) == '%') and (mods .. base) or (mods .. '%' .. base)
    windower.send_command('unbind ' .. mods .. base)
    windower.send_command('bind ' .. wkey .. ' //domo bluset cycle')
    blu_bound_hotkey = wkey
end

function BLU_Apply_Set(name)
    if not blu_is_main_job() then
        windower.add_to_chat(167, '[Domo] AzureSets swap skipped: not on BLU.')
        return false
    end
    local p = windower.ffxi.get_player()
    if p and p.status == 1 then
        windower.add_to_chat(207, '[Domo] AzureSets swap blocked while engaged.')
        return false
    end
    local now = os.clock()
    if now - blu_last_swap_at < 2 then return false end
    blu_last_swap_at = now
    blu_set_swapping_until = now + 14
    pending_cast = nil
    windower.send_command('input //aset set ' .. tostring(name))
    windower.add_to_chat(207, '[Domo] AzureSets: applying "' .. tostring(name) .. '" (pausing BLU casts).')
    coroutine.schedule(function()
        blu_set_ready = false
        BLU_Refresh_Set_Cache(true)
    end, 14)
    return true
end

function BLU_Cycle_Set()
    local list = settings.blu_sets or {}
    if #list == 0 then
        windower.add_to_chat(167, '[Domo] No BLU sets configured. Use //domo bluset add <name>.')
        return false
    end
    local idx = (tonumber(settings.blu_set_index) or 0) + 1
    if idx > #list then idx = 1 end
    settings.blu_set_index = idx
    blu_save_settings()
    local name = list[idx]
    return BLU_Apply_Set(name)
end

function BLU_Command(args)
    local sub = args and args[2] and args[2]:lower() or 'status'
    if sub == 'cycle' then
        BLU_Cycle_Set()
        return true
    elseif sub == 'apply' or sub == 'set' then
        local name = args[3]
        if not name or name == '' then
            BLU_Cycle_Set()
            return true
        end
        for i, n in ipairs(settings.blu_sets or {}) do
            if n:lower() == name:lower() then
                settings.blu_set_index = i
                blu_save_settings()
                break
            end
        end
        BLU_Apply_Set(name)
        return true
    elseif sub == 'add' then
        local name = table.concat(args, ' ', 3):match('^%s*(.-)%s*$')
        if name and name ~= '' then
            settings.blu_sets = settings.blu_sets or {}
            settings.blu_sets[#settings.blu_sets + 1] = name
            settings.blu_set_index = #settings.blu_sets
            blu_save_settings()
            windower.add_to_chat(207, '[Domo] Added BLU set "' .. name .. '".')
        end
        return true
    elseif sub == 'list' then
        windower.send_command('input //aset setlist')
        return true
    elseif sub == 'hotkey' then
        local key = args[3] and args[3]:gsub('%s+', '') or ''
        if key == 'clear' or key == 'off' then
            settings.blu_hotkey = ''
            blu_unbind_hotkey()
            blu_save_settings()
            windower.add_to_chat(207, '[Domo] Cleared BLU set hotkey.')
            return true
        end
        if key == '' then
            windower.add_to_chat(207, '[Domo] Usage: //domo bluset hotkey <^e|!g|clear>')
            return true
        end
        settings.blu_hotkey = key
        blu_save_settings()
        BLU_Bind_Hotkey()
        windower.add_to_chat(207, '[Domo] BLU set cycle hotkey set to ' .. key .. '.')
        return true
    elseif sub == 'aoe' then
        settings.blu_aoe_nukes = not settings.blu_aoe_nukes
        blu_save_settings()
        windower.add_to_chat(207, '[Domo] BLU AOE nukes: ' .. (settings.blu_aoe_nukes and 'ON' or 'OFF'))
        return true
    end
    windower.add_to_chat(207, '[Domo] Active set: ' .. BLU_Active_Set_Name()
        .. ' | hotkey: ' .. (settings.blu_hotkey ~= '' and settings.blu_hotkey or 'none')
        .. ' | AOE: ' .. (settings.blu_aoe_nukes and 'ON' or 'OFF'))
    return true
end

-- Light combat/utility tick called by Domo's utility loop when on BLU.
function BLU_Tick()
    if not blu_has_job() or not Start_Engine or BLU_Is_Swapping() then
        return
    end
    if isCasting or (isBusy or 0) > 0 or pending_cast then
        return
    end
    if Follower_Idle and Follower_Idle() then
        return
    end
    if Weakness_Pause_Active and Weakness_Pause_Active() then
        return
    end
    local p = windower.ffxi.get_player()
    if not p or not p.vitals then return end
    -- Emergency self-cure only when set
    if settings.cure_active ~= false and (p.vitals.hpp or 100) <= 55 then
        local cure = blu_pick_first(BLU_CURE_CANDIDATES)
        if cure and Cast_Spell_On then
            Cast_Spell_On(cure, '<me>')
            return
        end
    end
    -- Core buffs only when set
    if settings.buffs_active ~= false then
        for _, name in ipairs(BLU_BUFF_CANDIDATES) do
            if BLU_Is_Spell_Set(name) then
                local has = buffactive and (buffactive[name] or (name == 'Erratic Flutter' and buffactive['Haste']))
                if not has and blu_can_cast(name) and Cast_Spell_On then
                    Cast_Spell_On(name, '<me>')
                    return
                end
            end
        end
    end
    -- Optional AOE cleave nuke when engaged + enabled + set
    if settings.blu_aoe_nukes and p.status == 1 then
        local t = windower.ffxi.get_mob_by_target('t')
        if t and t.hpp and t.hpp > 0 and t.distance and math.sqrt(t.distance) <= 18 then
            local nuke = blu_pick_first(BLU_AOE_NUKES)
            if nuke and Cast_Spell_On then
                Cast_Spell_On(nuke, '<t>')
                return
            end
        end
    end
end

-- Packet 0x0AA: spell list / equipped Blue Magic set update.
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x0AA then return end
    if not blu_has_job() then return end
    local ok, parsed = pcall(packets.parse, 'incoming', data)
    if not ok or type(parsed) ~= 'table' then return end
    local updated = {}
    for k, v in pairs(parsed) do
        local slot = tostring(k):match('^Spell%s*(%d+)$') or tostring(k):match('^Slot%s*(%d+)$')
        if slot then
            local sid = tonumber(v)
            if sid and sid > 0 then
                updated[sid] = true
            end
        end
    end
    if next(updated) then
        blu_set_spells = updated
        blu_set_ready = true
        blu_set_swapping_until = 0
    end
end)

windower.register_event('job change', function(new_job, new_lvl, old_job, old_lvl)
    local res_jobs = res and res.jobs
    local main_name = res_jobs and res_jobs[new_job] and res_jobs[new_job].short
    local p = windower.ffxi.get_player()
    local sub_name = p and p.sub_job
    if main_name == 'BLU' or sub_name == 'BLU' then
        if not loaded_job_logic or not loaded_job_logic.BLU then
            pcall(dofile, windower.addon_path .. 'Logic/Combat/Jobs/blu_logic.lua')
            if loaded_job_logic then loaded_job_logic.BLU = true end
        end
        blu_set_ready = false
        BLU_Refresh_Set_Cache(true)
        if main_name == 'BLU' then
            BLU_Bind_Hotkey()
        else
            blu_unbind_hotkey()
        end
    else
        blu_unbind_hotkey()
    end
end)

windower.register_event('unload', function()
    blu_unbind_hotkey()
end)

BLU_Refresh_Set_Cache(false)
BLU_Bind_Hotkey()


function BLU_Get_Nuke_Candidates()
    local prof = active_profile or (JOB_PROFILES and JOB_PROFILES.BLU) or {}
    local aoe_on = (settings and settings.blu_aoe_nukes == true)
        or (settings and settings.blu_aoe_enabled == true)
        or (prof and prof.blu_aoe_enabled == true)
    if aoe_on then
        if type(prof.blu_aoe_spells) == 'table' and #prof.blu_aoe_spells > 0 then
            return prof.blu_aoe_spells
        end
        return BLU_AOE_NUKES
    end
    if type(prof.blu_single_target_spells) == 'table' and #prof.blu_single_target_spells > 0 then
        return prof.blu_single_target_spells
    end
    return BLU_SINGLE_TARGET_NUKES
end
