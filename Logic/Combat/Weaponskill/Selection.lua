-- ============================================================================
-- Logic/Combat/Weaponskill/Selection.lua
-- Profile-backed WS configuration, chain selection, and legacy mode adapters.
-- Kept separate from general spell/ability helpers in JobLogic.lua.
-- ============================================================================
-- Canonical WS behaviours: smart, preset, spam, none.
-- Legacy names are normalized here so old profiles/commands remain usable.
ws_mode = ws_mode or 'smart'
local WS_MODE_ALIASES = {
    smart = 'smart', ['smart chain'] = 'smart', party = 'smart', partychain = 'smart',
    ['party chain'] = 'smart', open = 'smart', ['opener only'] = 'smart',
    preset = 'preset', ['preset chain'] = 'preset', chain = 'preset',
    ['full chain'] = 'preset', spam = 'spam', ['spam ws'] = 'spam',
    none = 'none', ['no chain'] = 'none', off = 'none',
}
local function Normalize_WS_Mode(mode)
    local key = tostring(mode or 'smart'):lower():gsub('_', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$')
    return WS_MODE_ALIASES[key] or 'smart'
end
function Get_WS_Mode()
    local stored = settings and settings.ws_behavior
    ws_mode = Normalize_WS_Mode(stored or ws_mode)
    if ws_mode == 'preset' and Has_Configured_WS_Chain and not Has_Configured_WS_Chain() then
        ws_mode = 'smart'
        if settings then
            settings.ws_behavior = 'smart'
            if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
        end
    end
    return ws_mode
end

-- One shared threshold for fresh chain starts and non-chain WS behaviour.
-- Individual preset-chain entries may still specify their own TP requirement.
function Get_WS_TP_Threshold()
    local value = tonumber(settings and settings.ws_tp_threshold) or tonumber(ws_tp_threshold) or 1000
    value = math.max(1000, math.min(3000, value))
    return math.floor((value + 50) / 100) * 100
end
function Set_WS_TP_Threshold(value)
    value = tonumber(value) or 1000
    value = math.max(1000, math.min(3000, value))
    value = math.floor((value + 50) / 100) * 100
    if settings then settings.ws_tp_threshold = value end
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    windower.add_to_chat(2, '[Domo] WS TP threshold: ' .. value)
    return value
end
-- Ordered skillchain, up to 5 weaponskills: ws_sc_chain = { 'WS1', 'WS2',
-- 'WS3', 'WS4', 'WS5' }. An entry is a name, or { name, min_tp } (default
-- the shared WS TP threshold). Entry 1 opens the chain.
MAX_WS_CHAIN = 5
local Canonical_WS_Name, Knows_WS, Equipped_Main_Weapon_Skill, Equipped_WS_Weapon_Name
local function Normalize_WS_Entry_TP(value)
    value = tonumber(value) or Get_WS_TP_Threshold()
    value = math.max(1000, math.min(3000, value))
    return math.floor((value + 50) / 100) * 100
end
local function Raw_WS_Chain()
    local raw
    if settings and settings.ws_preset_chain ~= nil then
        raw = settings.ws_preset_chain
    else
        raw = (active_profile and active_profile.ws_sc_chain) or ws_sc_chain
    end
    if type(raw) ~= 'table' or #raw == 0 then
        return nil
    end
    local chain = {}
    for i = 1, math.min(#raw, MAX_WS_CHAIN) do
        local entry = raw[i]
        local name, tp
        if type(entry) == 'table' then
            if entry.kind == 'property' or entry.kind == 'element' then
                chain[#chain + 1] = { kind = entry.kind, value = entry.value, tp = Normalize_WS_Entry_TP(entry.tp) }
            else
                name, tp = entry.name or entry[1], entry.tp or entry[2]
            end
        else
            name = entry
        end
        if name then
            chain[#chain + 1] = { name, Normalize_WS_Entry_TP(tp), kind = 'ws' }
        end
    end
    return #chain > 0 and chain or nil
end
function Has_Configured_WS_Chain()
    return Raw_WS_Chain() ~= nil
end
function Get_Configured_WS_Chain()
    return Raw_WS_Chain()
end
-- { {name, min_tp}, ... } while in chain mode and a chain exists, else nil.
function Get_WS_Chain()
    if Get_WS_Mode() ~= 'preset' then return nil end
    return Raw_WS_Chain()
end

local WS_SKILL_DATA
local WS_SKILL_DATA_LOADED = false
local function Get_WS_Skill_Data()
    if not WS_SKILL_DATA_LOADED then
        WS_SKILL_DATA_LOADED = true
        local ok, data = pcall(dofile, windower.addon_path .. 'Logic/Combat/skills.lua')
        if ok then WS_SKILL_DATA = data end
    end
    return WS_SKILL_DATA
end
local WS_ELEMENT_PROPERTY = {
    Fire='Liquefaction', Ice='Induration', Blizzard='Induration', Wind='Detonation', Aero='Detonation',
    Earth='Scission', Stone='Scission', Lightning='Impaction', Thunder='Impaction',
    Water='Reverberation', Light='Transfixion', Dark='Compression', Darkness='Compression',
}
local function WS_Entry_Value(entry)
    if type(entry) ~= 'table' then return entry end
    if entry.kind == 'property' then return entry.value end
    if entry.kind == 'element' then return WS_ELEMENT_PROPERTY[entry.value] or entry.value end
    return entry.name or entry[1]
end
function Resolve_Preset_WS(entry, target_id)
    if not entry then return nil end
    local kind = type(entry) == 'table' and entry.kind or 'ws'
    local value = WS_Entry_Value(entry)
    if kind == 'ws' then
        return value and Knows_WS(value) and value or nil
    end
    if not value then return nil end
    -- During an active chain, use the packet-backed list of valid closers.
    if target_id and sc_rank_ws then
        for _, candidate in ipairs(sc_rank_ws(target_id, Get_Party_Prefer and Get_Party_Prefer()) or {}) do
            local skill = res.weapon_skills and res.weapon_skills:with('en', candidate.name)
            local props = skill and skill.skillchain or {}
            for _, prop in ipairs(props) do
                if prop == value and Knows_WS(candidate.name) then return candidate.name end
            end
            if candidate.result == value then return candidate.name end
        end
    end
    -- For the opening step, select a learned WS from the current profile's
    -- weapon rotations whose native skillchain property matches the request.
    local candidates = {}
    local p = active_profile or {}
    for _, rotation in ipairs((p.weaponskills and p.weaponskills.rotations) or {}) do
        for _, name in ipairs(rotation.required_ws or {}) do candidates[#candidates + 1] = name end
    end
    local skill_data = Get_WS_Skill_Data()
    if skill_data and skill_data.weapon_skills then
        if #candidates == 0 then
            local abilities = windower.ffxi.get_abilities and windower.ffxi.get_abilities()
            for _, id in ipairs((abilities and abilities.weapon_skills) or {}) do
                local resource = res.weapon_skills and res.weapon_skills[id]
                if resource and resource.en then candidates[#candidates + 1] = resource.en end
            end
        end
        local function Find_Matching_WS(list)
            for _, name in ipairs(list) do
                if Knows_WS(name) then
                    local ws = res.weapon_skills and res.weapon_skills:with('en', name)
                    local data = ws and skill_data.weapon_skills[ws.id]
                    for _, prop in ipairs((data and data.skillchain) or {}) do
                        if prop == value then return name end
                    end
                    if data and data.aeonic == value and data.weapon
                        and Equipped_WS_Weapon_Name and Equipped_WS_Weapon_Name() == data.weapon then
                        return name
                    end
                end
            end
            return nil
        end
        local match = Find_Matching_WS(candidates)
        if match then return match end
        local abilities = windower.ffxi.get_abilities and windower.ffxi.get_abilities()
        local available = {}
        for _, id in ipairs((abilities and abilities.weapon_skills) or {}) do
            local resource = res.weapon_skills and res.weapon_skills[id]
            if resource and resource.en then available[#available + 1] = resource.en end
        end
        return Find_Matching_WS(available)
    end
    return nil
end
function Set_WS_Preset_Chain(chain)
    if type(chain) ~= 'table' or #chain == 0 then return false end
    local out = {}
    for i = 1, math.min(#chain, MAX_WS_CHAIN) do
        local e = chain[i]
        if type(e) == 'table' and (e.kind == 'property' or e.kind == 'element') then
            if not WS_ENTRY_ALLOWED[e.value] then return false end
            out[#out + 1] = { kind = e.kind, value = e.value, tp = Normalize_WS_Entry_TP(e.tp) }
        else
            local name = type(e) == 'table' and (e.name or e[1]) or e
            name = Canonical_WS_Name(name)
            if not name or not Knows_WS(name) then return false end
            out[#out + 1] = { name = name, tp = Normalize_WS_Entry_TP(type(e) == 'table' and (e.tp or e[2])) }
        end
    end
    if #out == 0 then return false end
    settings.ws_preset_chain = out
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return true
end
WS_ENTRY_ALLOWED = {
    Light=true, Darkness=true, Radiance=true, Umbra=true, Fusion=true, Distortion=true,
    Fragmentation=true, Gravitation=true, Liquefaction=true, Induration=true,
    Reverberation=true, Transfixion=true, Compression=true, Scission=true,
    Detonation=true, Impaction=true,
    Fire=true, Ice=true, Blizzard=true, Wind=true, Aero=true, Earth=true, Stone=true,
    Lightning=true, Thunder=true, Water=true, Dark=true,
}
function Add_WS_Preset_Entry(kind, value, tp)
    local chain = Raw_WS_Chain() or {}
    if #chain >= MAX_WS_CHAIN then return false, 'Preset chains are limited to five steps.' end
    if kind == 'ws' then
        value = Canonical_WS_Name(value)
        if not value or not Knows_WS(value) then return false, 'That weaponskill is not learned or available with the equipped weapon.' end
        chain[#chain + 1] = { name = value, tp = Normalize_WS_Entry_TP(tp) }
    elseif kind == 'property' or kind == 'element' then
        local wanted = tostring(value or ''):lower()
        for allowed in pairs(WS_ENTRY_ALLOWED) do if allowed:lower() == wanted then value = allowed break end end
        if not WS_ENTRY_ALLOWED[value] then return false, 'Unknown skillchain property or element.' end
        chain[#chain + 1] = { kind = kind, value = value, tp = Normalize_WS_Entry_TP(tp) }
    else
        return false, 'Unknown weaponskill, skillchain property, or element.'
    end
    local ok = Set_WS_Preset_Chain(chain)
    return ok, ok and nil or 'Could not save preset chain.'
end
local function Ensure_WS_Mode_Has_Preset()
    if Get_WS_Mode() == 'preset' and not Raw_WS_Chain() then
        ws_mode = 'smart'
        settings.ws_behavior = 'smart'
    end
end
function Remove_WS_Preset_Entry(index)
    local chain = Raw_WS_Chain() or {}
    index = tonumber(index)
    if not index or index < 1 or index > #chain then return false end
    table.remove(chain, index)
    settings.ws_preset_chain = #chain > 0 and chain or {}
    Ensure_WS_Mode_Has_Preset()
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return true
end
function New_WS_Preset_Chain()
    settings.ws_preset_chain = {}
    Ensure_WS_Mode_Has_Preset()
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return true
end
function Clear_WS_Preset_Chain()
    settings.ws_preset_chain = nil
    Ensure_WS_Mode_Has_Preset()
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return true
end
-- { [weaponskill name] = position } from partychain_prefer, a list of names
-- in the order to favour when two weaponskills would make the same level of
-- skillchain. Profile first, then settings.lua.
function Get_Party_Prefer()
    local list = (active_profile and active_profile.partychain_prefer) or partychain_prefer
    if type(list) ~= 'table' then
        return nil
    end
    local map = {}
    for i, name in ipairs(list) do
        map[name] = i
    end
    return map
end
-- A profile that only defines a chain (no ws_sc_starter / ws_sc_closers of
-- its own) still has to do something in open mode: use the chain's first
-- two entries as the opener and closer.
local function Open_Pair_From_Chain()
    local p = active_profile
    if p and p.ws_sc_chain and not p.ws_sc_starter and not p.ws_sc_closers then
        return Raw_WS_Chain()
    end
    return nil
end
-- { name, min_tp } for the opening weaponskill.
function Get_WS_Starter()
    local mode = Get_WS_Mode()
    if mode == 'spam' or mode == 'none' then return nil end
    local p = active_profile
    -- Close-only profiles: never open a skillchain.
    -- ws_sc_starter = false  OR  ws_close_only = true  OR  starter omitted with closers set.
    if p then
        if p.ws_close_only or p.ws_sc_starter == false then
            return nil
        end
    end
    local chain = (mode == 'preset' and Raw_WS_Chain()) or Open_Pair_From_Chain()
    if chain then
        if mode == 'preset' then
            local first = chain[1]
            local name = Resolve_Preset_WS and Resolve_Preset_WS(first)
            if name then return { name, first.tp or first[2] or Get_WS_TP_Threshold() } end
            return nil
        end
        return { chain[1][1], Get_WS_TP_Threshold() }
    end
    if mode == 'smart' and (current_job == 'COR' or current_job == 'RNG') then
        local ok, ranged = pcall(require, 'Logic/Combat/rangedlogic')
        if ok and ranged and ranged.select_ws then
            if ranged.set_ws_mode then ranged.set_ws_mode((settings and settings.job_ranged_ws_mode) or 'Ranged') end
            local selected = ranged.select_ws(current_job, settings and settings.weaponskill)
            if selected and Knows_WS(selected) then return { selected, Get_WS_TP_Threshold() } end
        end
        return nil
    end
    local starter = (p and p.ws_sc_starter) or ws_sc_starter
    -- Explicit empty / false already handled; nil with only closers = close-only.
    if starter == nil and p and p.ws_sc_closers and not p.ws_sc_chain then
        return nil
    end
    if starter and starter[1] then
        -- Fresh starts use the shared threshold; explicit preset-step TP
        -- requirements remain on the entries returned by Get_WS_Chain().
        return { starter[1], Get_WS_TP_Threshold() }
    end
    return nil
end
function Get_WS_Closers()
    local pair = Open_Pair_From_Chain()
    if pair then
        return { (pair[2] or pair[1])[1] }
    end
    return active_profile and active_profile.ws_sc_closers or ws_sc_closers
end
-- True if main or sub is Scholar (storm spells).
function Has_Scholar()
    local player = windower.ffxi.get_player()
    if not player then return false end
    return player.main_job == 'SCH' or player.sub_job == 'SCH'
end
-- Resolve resource names case-insensitively so chat commands accept natural
-- casing while saved values always use the exact Windower resource spelling.
Canonical_WS_Name = function(name)
    if not name then return nil end
    local direct = res.weapon_skills and res.weapon_skills:with('en', name)
    if direct then return direct.en end
    local wanted = tostring(name):lower()
    for _, skill in pairs(res.weapon_skills or {}) do
        if type(skill) == 'table' and skill.en and skill.en:lower() == wanted then return skill.en end
    end
    return nil
end
-- Learned and currently available weaponskill?
Knows_WS = function(name)
    if not name then return false end
    local player = windower.ffxi.get_player()
    if not player or not player.weaponskills then return false end
    local ws = res.weapon_skills and res.weapon_skills:with('en', name)
    if not ws then return false end
    local equipped_skill = Equipped_Main_Weapon_Skill and Equipped_Main_Weapon_Skill()
    local required_skill = ws.skill or ws.skill_id
    if required_skill and equipped_skill and res.skills then
        local skill = type(required_skill) == 'number'
            and (res.skills[required_skill] or (res.skills.with and res.skills:with('id', required_skill)))
            or res.skills:with('en', required_skill)
        if skill and skill.en and skill.en:lower() ~= equipped_skill:lower() then return false end
    end
    local abilities = windower.ffxi.get_abilities and windower.ffxi.get_abilities()
    local available = abilities and abilities.weapon_skills
    if type(available) == 'table' then
        for _, id in ipairs(available) do
            if id == ws.id then return true end
        end
        return false
    end
    return player.weaponskills[ws.id] and true or false
end
function WS_Is_Available(name)
    return Knows_WS and Knows_WS(name) or false
end
-- Mage WS choices are split into MP recovery and ordinary damage. Myrkr is
-- preferred for recovery; Spirit Taker is the fallback when Myrkr is unknown.
local MAGE_RECOVERY_WS = { 'Myrkr', 'Spirit Taker' }
local MAGE_CLUB_SINGLE = { 'Black Halo', 'Hexa Strike', 'Judgement', 'Judgment' }
local MAGE_STAFF_SINGLE = { 'Spirit Taker', 'Rock Crusher', 'Shining Strike', 'Seraph Strike', 'Myrkr' }
local MAGE_CLUB_AOE = { 'Flash Nova', 'Realmrazer', 'Black Halo', 'Hexa Strike' }
local MAGE_STAFF_AOE = { 'Cataclysm', 'Sunburst', 'Earth Crusher', 'Retribution', 'Rock Crusher', 'Spirit Taker' }
-- Legacy internal name retained for existing callers. The UI now exposes one
-- universal Engage permission, so mage TP/WS logic follows that same switch.
function Mage_Engage_Enabled()
    return not (settings and settings.engage == false)
end
function AOE_Mode_Enabled()
    if settings and settings.aoe_mode then return true end
    if active_profile and active_profile.aoe_mode then return true end
    return false
end
local function Mage_Has_Staff_WS()
    for _, n in ipairs(MAGE_RECOVERY_WS) do if Knows_WS(n) then return true end end
    return false
end
function Pick_Mage_Recovery_WS()
    for _, name in ipairs(MAGE_RECOVERY_WS) do
        if Knows_WS(name) then return name end
    end
    return nil
end
function Pick_Mage_Damage_WS()
    local aoe = AOE_Mode_Enabled()
    local has_staff = Mage_Has_Staff_WS() or (Equipped_Main_Weapon_Skill and Equipped_Main_Weapon_Skill() == 'Staff')
    local list = has_staff and (aoe and MAGE_STAFF_AOE or MAGE_STAFF_SINGLE)
        or (aoe and MAGE_CLUB_AOE or MAGE_CLUB_SINGLE)
    for _, name in ipairs(list) do if Knows_WS(name) then return name end end
    list = has_staff and (aoe and MAGE_CLUB_AOE or MAGE_CLUB_SINGLE)
        or (aoe and MAGE_STAFF_AOE or MAGE_STAFF_SINGLE)
    for _, name in ipairs(list) do if Knows_WS(name) then return name end end
    return Pick_Strongest_WS and Pick_Strongest_WS() or nil
end
function Pick_Mage_WS()
    local player = windower.ffxi.get_player()
    if player and player.vitals and player.vitals.mpp and player.vitals.mpp < 70 then
        local recovery = Pick_Mage_Recovery_WS()
        if recovery then return recovery end
    end
    return Pick_Mage_Damage_WS()
end
-- First closer the player can use (name string), or nil.
function Pick_WS_Closer()
    local closers = Get_WS_Closers() or {}
    for _, e in ipairs(closers) do
        local name = type(e) == 'table' and e[1] or e
        if name and Knows_WS(name) then
            return name
        end
        -- If not in weaponskills table, still try (some servers lag unlock list).
        if name then return name end
    end
    return nil
end
local function WS_Names(list)
    local names = {}
    for _, e in ipairs(list or {}) do
        if type(e) == 'table' and e.kind then
            names[#names + 1] = tostring(e.value) .. ' (' .. tostring(e.kind) .. ')'
        else
            names[#names + 1] = type(e) == 'table' and (e.name or e[1]) or tostring(e)
        end
    end
    return table.concat(names, ' > ')
end
-- Preferred resulting skillchain properties for Smart Chain. The first three
-- tiers are the requested priorities; the remaining properties are ordered
-- explicitly so no valid skillchain property is silently excluded.
WS_SMART_PROPERTY_TIERS = {
    { 'Light', 'Darkness' },
    { 'Fusion' },
    { 'Distortion' },
    { 'Fragmentation' },
    { 'Gravitation' },
    { 'Liquefaction' },
    { 'Induration' },
    { 'Reverberation' },
    { 'Transfixion' },
    { 'Compression' },
    { 'Scission' },
    { 'Detonation' },
    { 'Impaction' },
}
local WS_SMART_PROPERTY_RANK = {}
for tier, names in ipairs(WS_SMART_PROPERTY_TIERS) do
    for _, name in ipairs(names) do WS_SMART_PROPERTY_RANK[name] = tier end
end
function Get_Smart_Chain_Priority() return WS_SMART_PROPERTY_RANK end

-- Spam WS uses an explicit profile priority when present. Existing profiles
-- without one fall back to their configured starter (their intended primary
-- WS), rather than guessing damage from skillchain properties.
Equipped_WS_Weapon_Name = function()
    local items = windower.ffxi.get_items and windower.ffxi.get_items()
    local slot = 'main'
    if (current_job == 'COR' or current_job == 'RNG')
        and ((settings and settings.job_ranged_ws_mode) or 'Ranged') == 'Ranged' then slot = 'range' end
    local index = items and items.equipment and items.equipment[slot]
    if not index or index == 0 then return nil end
    local item = windower.ffxi.get_items(0, index)
    local resource = item and item.id and res.items[item.id]
    return resource and resource.en or nil
end
Equipped_Main_Weapon_Skill = function()
    local items = windower.ffxi.get_items and windower.ffxi.get_items()
    local slot = 'main'
    if (current_job == 'COR' or current_job == 'RNG')
        and ((settings and settings.job_ranged_ws_mode) or 'Ranged') == 'Ranged' then
        slot = 'range'
    end
    local index = items and items.equipment and items.equipment[slot]
    if not index or index == 0 then return nil end
    local item = windower.ffxi.get_items(0, index)
    local resource = item and item.id and res.items[item.id]
    local skill_id = resource and (resource.skill or resource.skill_id)
    local skill
    if skill_id and res.skills then
        if type(skill_id) == 'number' then
            skill = res.skills[skill_id] or (res.skills.with and res.skills:with('id', skill_id))
        else
            skill = res.skills:with('en', skill_id)
        end
    end
    return skill and skill.en or nil
end
function Pick_Strongest_WS()
    -- COR/RNG have an established ranged/melee selector with job-specific
    -- priority lists; use it rather than a generic profile starter.
    if current_job == 'COR' or current_job == 'RNG' then
        local ok, ranged = pcall(require, 'Logic/Combat/rangedlogic')
        if ok and ranged then
            if ranged.set_ws_mode then ranged.set_ws_mode((settings and settings.job_ranged_ws_mode) or 'Ranged') end
            if ranged.select_ws then
                local selected = ranged.select_ws(current_job, settings and settings.weaponskill)
                if selected and Knows_WS(selected) then return selected end
            end
        end
        return nil
    end
    local p = active_profile or {}
    local candidates = p.ws_spam_priority
    if type(candidates) ~= 'table' or #candidates == 0 then
        candidates = {}
        local rotations = p.weaponskills and p.weaponskills.rotations
        if type(rotations) == 'table' then
            local ordered = {}
            for _, rotation in ipairs(rotations) do ordered[#ordered + 1] = rotation end
            table.sort(ordered, function(a, b) return (a.priority or 999) < (b.priority or 999) end)
            local equipped_skill = Equipped_Main_Weapon_Skill()
            local matched = false
            if equipped_skill then
                for _, rotation in ipairs(ordered) do
                    local weapon_aliases = { Bow = 'Archery', Crossbow = 'Marksmanship' }
                    local wanted_skill = weapon_aliases[rotation.weapon_type] or rotation.weapon_type
                    if not wanted_skill or wanted_skill:lower() == equipped_skill:lower() then
                        matched = true
                        for _, name in ipairs(rotation.required_ws or {}) do candidates[#candidates + 1] = name end
                    end
                end
            end
            if not matched then
                for _, rotation in ipairs(ordered) do
                    for _, name in ipairs(rotation.required_ws or {}) do candidates[#candidates + 1] = name end
                end
            end
        end
    end
    for _, name in ipairs(candidates) do if Knows_WS(name) then return name end end
    -- Profiles without an explicit spam list: use the highest-priority
    -- available rotation (priority 1 is the profile's preferred weapon set).
    local primary = p.weaponskills and p.weaponskills.primary_ws
    if primary and Knows_WS(primary) then return primary end
    local starter = p.ws_sc_starter or ws_sc_starter
    if starter and starter[1] and Knows_WS(starter[1]) then return starter[1] end
    local chain = Raw_WS_Chain()
    if chain and chain[1] and Knows_WS(chain[1][1]) then return chain[1][1] end
    return nil
end

function WS_Sequence_Window_Open(target_id)
    if not target_id then return false end
    if sc_active and sc_active(target_id) then return true end
    if sc_burst_window and sc_burst_window(target_id) then return true end
    return false
end

-- Spam WS normally stays out of an active chain. At the final continuation
-- stage only (step 4), it may contribute one compatible closing WS so the
-- party does not leave an otherwise closable chain hanging. Prefer the
-- profile's configured closer, then its strongest WS, then the best valid
-- packet-ranked continuation. No guessed timer or incompatible WS is used.
function Pick_Spam_WS_Closer(target_id)
    if not target_id or not sc_active or not sc_active(target_id)
        or not sc_ready or not sc_ready(target_id) then
        return nil
    end
    local step = sc_get_step and sc_get_step(target_id)
    if not step or step < 4 then return nil end
    local ranked = sc_rank_ws and sc_rank_ws(target_id, Get_Party_Prefer and Get_Party_Prefer()) or {}
    if #ranked == 0 then return nil end
    local preferred = Pick_WS_Closer and Pick_WS_Closer()
    if not preferred then preferred = Pick_Strongest_WS and Pick_Strongest_WS() end
    if preferred and Knows_WS(preferred) then
        for _, candidate in ipairs(ranked) do
            if candidate.name == preferred then return preferred end
        end
    end
    for _, candidate in ipairs(ranked) do
        if Knows_WS(candidate.name) then return candidate.name end
    end
    return nil
end

function Set_WS_Mode(mode, quiet)
    local normalized = Normalize_WS_Mode(mode)
    if normalized == 'preset' then
        local chain = Raw_WS_Chain()
        if not chain or not Resolve_Preset_WS or not Resolve_Preset_WS(chain[1]) then
            if not quiet then windower.add_to_chat(167, '[Domo] Preset Chain has no valid opening WS for the equipped weapon. Configure a learned WS or compatible property; staying in the current mode.') end
            return Get_WS_Mode()
        end
    end
    ws_mode = normalized
    if settings then
        settings.ws_behavior = normalized
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    if not quiet then
        local labels = { smart='Smart Chain', preset='Preset Chain', spam='Spam WS', none='No Chain' }
        windower.add_to_chat(2, '[Domo] WS behaviour: ' .. labels[normalized])
    end
    return normalized
end
function Get_WS_Mode_Text()
    local mode = Get_WS_Mode()
    local labels = { smart='Smart Chain', preset='Preset Chain', spam='Spam WS', none='No Chain' }
    if mode == 'preset' then
        local chain = Raw_WS_Chain()
        return labels[mode] .. (chain and (' (' .. #chain .. ' steps: ' .. WS_Names(chain) .. ')') or ' (no sequence configured)')
    end
    if mode == 'smart' then
        local starter = Get_WS_Starter()
        return labels[mode] .. ' (opener ' .. tostring(starter and starter[1]) .. ')'
    end
    return labels[mode]
end

-- Compatibility helper retained for callers that cycle configured closers.
local ws_index = 1
function Next_WS()
    local closers = Get_WS_Closers()
    if not closers or #closers == 0 then return nil end
    local ws = closers[ws_index]
    ws_index = (ws_index % #closers) + 1
    return ws
end

