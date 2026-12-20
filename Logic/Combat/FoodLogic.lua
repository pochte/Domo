-- ============================================================================
-- Logic/Combat/FoodLogic.lua
-- Per-job 3-priority food selector backed by settings/foodsettings.xml.
-- Priority 1 -> Priority 2 -> Priority 3 (first item found in inventory wins).
-- Pulls any legacy profile food once into foodsettings.xml if p1 is unset.
-- ============================================================================

local FOOD_PATH = windower.addon_path .. 'data/foodsettings.xml'
local LEGACY_FOOD_PATH = windower.addon_path .. 'settings/foodsettings.xml'

FOOD_JOB_DEFAULTS = FOOD_JOB_DEFAULTS or {
    BLM = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
    BLU = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    BRD = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    BST = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    COR = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    DEFAULT = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    DNC = { p1 = 'Soy Ramen', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    DRG = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    DRK = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    GEO = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
    MNK = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    NIN = { p1 = 'Soy Ramen', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    PLD = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    PUP = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    RDM = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
    RNG = { p1 = 'Sublime Sushi', p2 = 'Grape Daifuku', p3 = 'Sublime Sushi +1' },
    RUN = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    SAM = { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    SCH = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
    SMN = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
    THF = { p1 = 'Soy Ramen', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    WAR = { p1 = 'Red Curry Bun', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' },
    WHM = { p1 = 'Tropical Crepe', p2 = 'Rolanberry Daifuku', p3 = 'Marine Stew' },
}

Food_Jobs = Food_Jobs or {}

local function xml_escape(s)
    return tostring(s or ''):gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;')
end

local function xml_unescape(s)
    return tostring(s or ''):gsub('&amp;', '&'):gsub('&lt;', '<'):gsub('&gt;', '>')
end

local function current_job()
    local p = windower.ffxi.get_player()
    if p and p.main_job and p.main_job ~= '' then
        return tostring(p.main_job):upper()
    end
    return 'DEFAULT'
end

local function clone_priorities(t, job)
    local base = FOOD_JOB_DEFAULTS[job] or { p1 = 'Sublime Sushi +1', p2 = 'Sublime Sushi', p3 = 'Grape Daifuku' }
    t = t or {}
    local p1 = (t.p1 and t.p1 ~= '') and t.p1 or base.p1
    local p2 = (t.p2 and t.p2 ~= '') and t.p2 or base.p2
    local p3 = (t.p3 and t.p3 ~= '') and t.p3 or base.p3
    -- If p2 equals p1, fall back to NQ variant when HQ, else keep distinct
    if p2 == p1 then
        if p1:sub(-3) == ' +1' then
            p2 = p1:sub(1, -4)
        elseif base.p2 ~= p1 then
            p2 = base.p2
        end
    end
    return { p1 = p1, p2 = p2, p3 = p3 }
end

local function ensure_dir(path)
    if windower and windower.create_path then
        pcall(windower.create_path, path)
        return
    end
    local win_path = tostring(path or ''):gsub('/', '\\')
    if win_path ~= '' then
        os.execute('mkdir "' .. win_path .. '" >nul 2>nul')
    end
end

function Food_Save_XML()
    ensure_dir(windower.addon_path .. 'data')
    ensure_dir(windower.addon_path .. 'settings')
    local keys = {}
    for k in pairs(Food_Jobs) do keys[#keys + 1] = k end
    table.sort(keys)

    local lines = { '<settings>', '    <global>', '        <jobs>' }
    for _, job in ipairs(keys) do
        local vals = clone_priorities(Food_Jobs[job], job)
        lines[#lines + 1] = string.format('            <%s>', job)
        lines[#lines + 1] = string.format('                <p1>%s</p1>', xml_escape(vals.p1))
        lines[#lines + 1] = string.format('                <p2>%s</p2>', xml_escape(vals.p2))
        lines[#lines + 1] = string.format('                <p3>%s</p3>', xml_escape(vals.p3))
        lines[#lines + 1] = string.format('            </%s>', job)
    end
    lines[#lines + 1] = '        </jobs>'
    lines[#lines + 1] = '    </global>'
    lines[#lines + 1] = '</settings>'

    local f = io.open(FOOD_PATH, 'w')
    if not f then
        if DomoLog and DomoLog.err then DomoLog.err('Failed to write settings/foodsettings.xml.') end
        return false
    end
    f:write(table.concat(lines, '\n') .. '\n')
    f:close()
    return true
end

function Food_Load_XML()
    Food_Jobs = {}
    for job, def in pairs(FOOD_JOB_DEFAULTS) do
        Food_Jobs[job] = clone_priorities(def, job)
    end

    local f = io.open(FOOD_PATH, 'r') or io.open(LEGACY_FOOD_PATH, 'r')
    if not f then
        Food_Save_XML()
        return
    end
    local content = f:read('*all') or ''
    f:close()

    local jobs_chunk = content:match('<jobs>(.-)</jobs>')
    if jobs_chunk then
        for tag, inner in jobs_chunk:gmatch('<([A-Za-z0-9_]+)>(.-)</%1>') do
            local job = tag:upper()
            local parsed = {
                p1 = xml_unescape(inner:match('<p1>(.-)</p1>') or ''),
                p2 = xml_unescape(inner:match('<p2>(.-)</p2>') or ''),
                p3 = xml_unescape(inner:match('<p3>(.-)</p3>') or ''),
            }
            Food_Jobs[job] = clone_priorities(parsed, job)
        end
    end
end

local function inventory_has_item(item_name)
    if not item_name or item_name == '' then return false end
    if Has_Food_Available then
        return Has_Food_Available(item_name)
    end
    local want = tostring(item_name):lower()
    local inv = windower.ffxi.get_bag_info(0)
    if not inv or not inv.enabled then return false end
    local items = windower.ffxi.get_items(0)
    if not items then return false end
    for i = 1, (inv.max or 80) do
        local entry = items[i]
        if entry and entry.id and entry.id > 0 and (entry.count or 0) > 0 then
            local item = res and res.items and res.items[entry.id]
            if item and item.en and tostring(item.en):lower() == want then
                return true
            end
        end
    end
    return false
end

function Food_Pick_For_Job(job)
    local code = (job or current_job()):upper()
    if not Food_Jobs[code] then Food_Load_XML() end
    local vals = clone_priorities(Food_Jobs[code], code)
    for _, slot in ipairs({ 'p1', 'p2', 'p3' }) do
        local name = vals[slot]
        if name and name ~= '' and inventory_has_item(name) then
            return name, slot
        end
    end
    return nil, nil
end

function Food_Set_Priority(job, slot, item_name)
    local code = (job or current_job()):upper()
    if slot ~= 'p1' and slot ~= 'p2' and slot ~= 'p3' then return false end
    if not Food_Jobs[code] then Food_Load_XML() end
    Food_Jobs[code] = clone_priorities(Food_Jobs[code], code)
    Food_Jobs[code][slot] = item_name
    Food_Jobs[code] = clone_priorities(Food_Jobs[code], code)
    return Food_Save_XML()
end

Food_Load_XML()

function Food_Get_Priorities(job)
    local code = (job or current_job()):upper()
    if not Food_Jobs[code] then Food_Load_XML() end
    return clone_priorities(Food_Jobs[code], code)
end

-- NQ/HQ counterpart of a food name ("X +1" <-> "X"). nil if there isn't one.
local function food_variant(name)
    if not name or name == '' then return nil end
    if name:sub(-3) == ' +1' then
        return name:sub(1, -4)
    end
    local ok, item = pcall(function()
        return res and res.items and res.items:with('en', name .. ' +1')
    end)
    if ok and item then return name .. ' +1' end
    return nil
end

-- Everything a priority slot can cycle through: this job's defaults and current
-- picks (plus NQ/HQ versions), the general food list, then whatever food is in
-- your inventory right now.
function Food_Candidates(job)
    local code = (job or current_job()):upper()
    local cur = Food_Get_Priorities(code)
    local base = FOOD_JOB_DEFAULTS[code] or FOOD_JOB_DEFAULTS.DEFAULT
    local list, seen = {}, {}
    local function add(name)
        if not name or name == '' then return end
        local key = name:lower()
        if seen[key] then return end
        seen[key] = true
        list[#list + 1] = name
    end
    local function add_with_variant(name)
        add(name)
        add(food_variant(name))
    end
    for _, n in ipairs({ base.p1, base.p2, base.p3 }) do
        add_with_variant(n)
    end
    for _, n in ipairs({ 'Sublime Sushi +1', 'Red Curry Bun', 'Soy Ramen', 'Grape Daifuku', 'Tropical Crepe', 'Rolanberry Daifuku', 'Marine Stew' }) do
        add_with_variant(n)
    end
    if Scan_Inventory_Foods then
        for _, e in ipairs(Scan_Inventory_Foods()) do
            add(e.name)
        end
    end
    -- Anything hand-edited into foodsettings.xml stays reachable (appended last
    -- so the cycle order doesn't change as you click).
    for _, n in ipairs({ cur.p1, cur.p2, cur.p3 }) do
        add(n)
    end
    return list
end

-- Step one priority slot to the next candidate (skips foods already used by
-- the other two slots). Returns the new food name.
function Food_Cycle_Priority(job, slot, candidates)
    local code = (job or current_job()):upper()
    local cur = Food_Get_Priorities(code)
    local list = candidates or Food_Candidates(code)
    if #list == 0 then return cur[slot] end
    local taken = {}
    for _, other in ipairs({ 'p1', 'p2', 'p3' }) do
        if other ~= slot and cur[other] then taken[cur[other]:lower()] = true end
    end
    local idx = 0
    for i, v in ipairs(list) do
        if v:lower() == (cur[slot] or ''):lower() then idx = i break end
    end
    for step = 1, #list do
        local cand = list[((idx - 1 + step) % #list) + 1]
        if not taken[cand:lower()] then
            Food_Set_Priority(code, slot, cand)
            return cand
        end
    end
    return cur[slot]
end

-- Which priority slot auto-eat is using right now (nil if none is in inventory).
function Food_Active_Slot(job)
    local _, slot = Food_Pick_For_Job(job)
    return slot
end
