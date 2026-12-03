-- CLEANUP LOGIC
-- Chests (Abyssea Pyxis + Forbidden Key), trash drops, NPC shop sell, trades
-- (Ephemeral Moogle crystals/clusters, Shami seals/crests).

-- All cleanup switches are session-only: always OFF on load, never read back from
-- settings, and only flipped by the UI toggles.
cleanup_enabled = false        -- chests
auto_trash_enabled = false
drop_crystals_enabled = false  -- OFF = keep crystals/clusters
trade_enabled = false          -- cities only

local CRYSTAL_CLUSTER_ITEMS = {
    'Fire Crystal', 'Ice Crystal', 'Wind Crystal', 'Earth Crystal',
    'Lightning Crystal', 'Water Crystal', 'Light Crystal', 'Dark Crystal',
    'Fire Cluster', 'Ice Cluster', 'Wind Cluster', 'Earth Cluster',
    'Lightning Cluster', 'Water Cluster', 'Light Cluster', 'Dark Cluster',
}

local last_chest_try = 0
local last_drop_try = 0
local CHEST_GAP = 2.5
local DROP_GAP = 1.2
local sales_que = {}

local trash_list = {}
local sell_list = {}
local trash_set = {}
local sell_set = {}

local MOOGLE_ITEMS = {
    'Fire Crystal', 'Ice Crystal', 'Wind Crystal', 'Earth Crystal',
    'Lightning Crystal', 'Water Crystal', 'Light Crystal', 'Dark Crystal',
    'Fire Cluster', 'Ice Cluster', 'Wind Cluster', 'Earth Cluster',
    'Lightning Cluster', 'Water Cluster', 'Light Cluster', 'Dark Cluster',
}

local SHAMI_ITEMS = {
    "Beastmen's Seal",
    "Kindred's Seal",
    "Kindred's Crest",
    "High Kindred's Crest",
    "Sacred Kindred's Crest",
}

local function S()
    return settings
end

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end

local function Lower(s)
    return string.lower(tostring(s or ''))
end

local packets = require('packets')

-- Safe-to-act gate for anything automatic (chests, trash drops).
-- Only fires when idle, not casting/busy, not typing in chat, not in a mog house.
local function Idle_And_Free()
    if isCasting or (isBusy or 0) > 0 then return false end
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in or info.mog_house or info.chat_open then return false end
    local player = windower.ffxi.get_player()
    if not player or player.status ~= 0 then return false end -- 0 = idle only
    return true
end

local function Press_Enter(hold)
    windower.send_command(string.format('setkey enter down; wait %.2f; setkey enter up', hold or 0.15))
end

-- Drop a whole stack with the real drop packet (0x028). No /item, no Enter spam.
-- Chests: Abyssea + Escha zones only.
local CHEST_ZONES = {
    [15] = true, [45] = true, [132] = true, [215] = true, [216] = true,   -- Abyssea: Konschtat, Tahrongi, La Theine, Attohwa, Misareaux
    [217] = true, [218] = true, [253] = true, [254] = true,               -- Abyssea: Vunkerl, Altepa, Uleguerand, Grauberg
    [288] = true, [289] = true, [291] = true,                             -- Escha - Zi'Tah, Escha - Ru'Aun, Reisenjima
}

-- Trade: cities only.
local CITY_ZONES = {
    [230] = true, [231] = true, [232] = true,                             -- San d'Oria (Southern/Northern/Port; no Chateau)
    [234] = true, [235] = true, [236] = true, [237] = true,               -- Bastok (Mines/Markets/Port/Metalworks)
    [238] = true, [239] = true, [240] = true, [241] = true, [242] = true, -- Windurst (Waters/Walls/Port/Woods/Heavens Tower)
    [243] = true, [244] = true, [245] = true, [246] = true,               -- Jeuno (Ru'Lude/Upper/Lower/Port)
    [247] = true, [248] = true, [249] = true, [250] = true, [252] = true, -- Rabao, Selbina, Mhaura, Kazham, Norg
    [26] = true,                                                          -- Tavnazian Safehold
    [48] = true, [50] = true, [53] = true,                                -- Al Zahbi, Whitegate, Nashmau
    [256] = true, [257] = true,                                           -- Western / Eastern Adoulin
}

local function Zone_Id()
    local info = windower.ffxi.get_info()
    return info and info.zone or nil
end

local function In_Chest_Zone()
    local z = Zone_Id()
    return z ~= nil and CHEST_ZONES[z] == true
end

local function Cleanup_In_City()
    local z = Zone_Id()
    return z ~= nil and CITY_ZONES[z] == true
end

local function Drop_Stack(it)
    packets.inject(packets.new('outgoing', 0x028, {
        ['Count'] = it.count or 1,
        ['Bag'] = 0,
        ['Inventory Index'] = it.index,
    }))
end


local function Load_List_File(rel, dest, set)
    for k in pairs(set) do set[k] = nil end
    for i = #dest, 1, -1 do dest[i] = nil end
    local path = windower.addon_path .. rel
    local ok, data = pcall(dofile, path)
    if ok and type(data) == 'table' then
        for _, name in ipairs(data) do
            if type(name) == 'string' and name ~= '' then
                dest[#dest + 1] = name
                set[Lower(name)] = true
            end
        end
    end
end

function Cleanup_Reload_Lists()
    Load_List_File('data/Trash.lua', trash_list, trash_set)
    Load_List_File('data/NpcSell.lua', sell_list, sell_set)
end

local function Save_List_File(rel, list)
    local path = windower.addon_path .. rel
    local f = io.open(path, 'w')
    if not f then
        Say('Could not write ' .. rel)
        return false
    end
    f:write('-- Auto-managed by Domo. Prefer //domo trash/sell add|remove\n')
    f:write('return {\n')
    for _, name in ipairs(list) do
        f:write(string.format('    %q,\n', name))
    end
    f:write('}\n')
    f:close()
    return true
end

function Cleanup_Trash_Add(name)
    name = windower.convert_auto_trans and windower.convert_auto_trans(name) or name
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    if name == '' then return false end
    if trash_set[Lower(name)] then
        Say('Already in trash: ' .. name)
        return false
    end
    trash_list[#trash_list + 1] = name
    trash_set[Lower(name)] = true
    Save_List_File('data/Trash.lua', trash_list)
    Say('Trash add: ' .. name)
    return true
end

function Cleanup_Trash_Remove(name)
    name = tostring(name or '')
    local l = Lower(name)
    local out = {}
    for _, n in ipairs(trash_list) do
        if Lower(n) ~= l then out[#out + 1] = n end
    end
    trash_list = out
    trash_set[l] = nil
    Save_List_File('data/Trash.lua', trash_list)
    Say('Trash remove: ' .. name)
end

function Cleanup_Sell_Add(name)
    name = windower.convert_auto_trans and windower.convert_auto_trans(name) or name
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    if name == '' then return false end
    if sell_set[Lower(name)] then
        Say('Already in sell list: ' .. name)
        return false
    end
    sell_list[#sell_list + 1] = name
    sell_set[Lower(name)] = true
    Save_List_File('data/NpcSell.lua', sell_list)
    Say('Sell add: ' .. name)
    return true
end

function Cleanup_Sell_Remove(name)
    name = tostring(name or '')
    local l = Lower(name)
    local out = {}
    for _, n in ipairs(sell_list) do
        if Lower(n) ~= l then out[#out + 1] = n end
    end
    sell_list = out
    sell_set[l] = nil
    Save_List_File('data/NpcSell.lua', sell_list)
    Say('Sell remove: ' .. name)
end

function Cleanup_Trash_List()
    Say('Trash list (' .. #trash_list .. '):')
    for _, n in ipairs(trash_list) do Say('  ' .. n) end
end

function Cleanup_Sell_List()
    Say('Sell list (' .. #sell_list .. '):')
    for _, n in ipairs(sell_list) do Say('  ' .. n) end
end

----------------------------------------------------------------------
-- Chests
----------------------------------------------------------------------

local function Chest_On(key, default_on)
    local s = S()
    if not s then return default_on end
    local v = s[key]
    if v == nil then return default_on end
    return v and true or false
end

function Cleanup_Chest_Blue()   return Chest_On('chest_blue', true) end
function Cleanup_Chest_Red()    return Chest_On('chest_red', true) end
function Cleanup_Chest_Gold()   return Chest_On('chest_gold', true) end
function Cleanup_Chest_White()  return Chest_On('chest_white', true) end
function Cleanup_Chest_Temp()   return Chest_On('chest_temp', true) end

function Cleanup_Toggle_Chest(key)
    if not S() then return false end
    local cur = S()[key]
    if cur == nil then cur = true end
    S()[key] = not cur
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return S()[key]
end

local function Any_Chest_Enabled()
    return Cleanup_Chest_Blue() or Cleanup_Chest_Red() or Cleanup_Chest_Gold()
        or Cleanup_Chest_White() or Cleanup_Chest_Temp()
end

local function Chest_Color_Allowed(name)
    local n = Lower(name)
    if n:find('blue', 1, true) or n:find('azure', 1, true) then return Cleanup_Chest_Blue() end
    if n:find('red', 1, true) or n:find('ruby', 1, true) then return Cleanup_Chest_Red() end
    if n:find('gold', 1, true) or n:find('golden', 1, true) or n:find('amber', 1, true) then return Cleanup_Chest_Gold() end
    if n:find('white', 1, true) or n:find('pearl', 1, true) or n:find('ivory', 1, true) then return Cleanup_Chest_White() end
    if n:find('temp', 1, true) or n:find('temporary', 1, true) then return Cleanup_Chest_Temp() end
    if n:find('pyxis', 1, true) or n:find('chest', 1, true) then return Any_Chest_Enabled() end
    return false
end

local function Item_Name(id)
    if not id or not res or not res.items or not res.items[id] then return nil end
    return res.items[id].en or res.items[id].enl
end

local function Has_Item_Named(want)
    want = Lower(want)
    local inv = windower.ffxi.get_items(0)
    if not inv then return false end
    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 then
            local n = Item_Name(it.id)
            if n and Lower(n) == want then return true end
        end
    end
    return false
end

local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.valid_target then return false end
    local n = Lower(mob.name)
    return n:find('pyxis', 1, true) or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
end

local chest_tries = {}
local MAX_CHEST_TRIES = 3
local last_nokey_msg = 0

function Cleanup_Open_Nearby_Chest()
    if not Any_Chest_Enabled() then return false end
    if not In_Chest_Zone() then return false end          -- Abyssea / Escha only
    if os.clock() - (last_chest_try or 0) < CHEST_GAP then return false end
    if not Idle_And_Free() then return false end          -- never while engaged / casting / busy
    local player = windower.ffxi.get_player()
    if not player then return false end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me or type(me.x) ~= 'number' then return false end

    local best, best_d = nil, 12
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob) and Chest_Color_Allowed(mob.name) and type(mob.x) == 'number'
            and (chest_tries[mob.id] or 0) < MAX_CHEST_TRIES then
            local dx, dy = mob.x - me.x, mob.y - me.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < best_d then best, best_d = mob, d end
        end
    end
    if not best then return false end

    if not Has_Item_Named('Forbidden Key') then
        if os.clock() - last_nokey_msg > 30 then
            last_nokey_msg = os.clock()
            Say('Chest nearby but no Forbidden Key in inventory - skipping.')
        end
        return false
    end

    chest_tries[best.id] = (chest_tries[best.id] or 0) + 1
    last_chest_try = os.clock()
    windower.send_command('input /target ' .. best.id)
    coroutine.schedule(function()
        windower.send_command('input /item "Forbidden Key" <t>')
        isBusy = math.max(isBusy or 0, 2)
    end, 0.3)
    return true
end

----------------------------------------------------------------------
-- Trash drops
----------------------------------------------------------------------

local function Find_Inventory_Matches(name_set)
    local hits = {}
    local inv = windower.ffxi.get_items(0)
    if not inv then return hits end
    for index = 1, (inv.max or 80) do
        local it = inv[index]
        if it and it.id and it.id ~= 0 and (it.status or 0) == 0 then
            local n = Item_Name(it.id)
            if n and name_set[Lower(n)] then
                hits[#hits + 1] = { index = index, id = it.id, count = it.count or 1, name = n }
            end
        end
    end
    return hits
end

-- Drop one stack; confirm dialogs are accepted via enter key spam.
local function Effective_Trash_Set()
    local set = {}
    for k, v in pairs(trash_set) do
        if v then set[k] = true end
    end
    if Cleanup_Drop_Crystals_On and Cleanup_Drop_Crystals_On() then
        for _, n in ipairs(CRYSTAL_CLUSTER_ITEMS) do
            set[string.lower(n)] = true
        end
    end
    return set
end

local drop_tries = {}
local MAX_DROP_TRIES = 3
local last_drop_fail_msg = 0

function Cleanup_Drop_Trash_Once()
    if os.clock() - (last_drop_try or 0) < DROP_GAP then return false end
    if not Idle_And_Free() then return false end
    local hits = Find_Inventory_Matches(Effective_Trash_Set())
    if #hits == 0 then drop_tries = {} return false end
    local it
    for _, h in ipairs(hits) do
        if (drop_tries[h.id .. ':' .. h.index] or 0) < MAX_DROP_TRIES then it = h break end
    end
    if not it then
        -- everything left already failed repeatedly: stop retrying instead of looping forever
        if os.clock() - last_drop_fail_msg > 60 then
            last_drop_fail_msg = os.clock()
            Say('Trash drop keeps failing for ' .. hits[1].name .. ' - giving up until zone change.')
        end
        return false
    end
    local key = it.id .. ':' .. it.index
    drop_tries[key] = (drop_tries[key] or 0) + 1
    last_drop_try = os.clock()
    Drop_Stack(it)
    return true
end

function Cleanup_Drop_All_Trash()
    local hits = Find_Inventory_Matches(Effective_Trash_Set())
    if #hits == 0 then
        Say('No trash items in inventory.')
        return
    end
    Say('Dropping ' .. #hits .. ' trash stack(s)...')
    coroutine.schedule(function()
        for _, it in ipairs(hits) do
            Drop_Stack(it)
            coroutine.sleep(0.4)
        end
        Say('Trash drop pass done.')
    end, 0.2)
end

----------------------------------------------------------------------
-- NPC sell (SellNPC-style packets when shop opens)
----------------------------------------------------------------------

local function get_item_res(item)
    if not res or not res.items then return nil end
    local want = Lower(item)
    for _, v in pairs(res.items) do
        if v and (Lower(v.en) == want or Lower(v.enl or '') == want) then
            if not (v.flags and v.flags['No NPC Sale']) then
                return v
            end
        end
    end
    return nil
end

function Cleanup_Queue_Sell_List()
    sales_que = {}
    local n = 0
    for _, name in ipairs(sell_list) do
        local item = get_item_res(name)
        if item then
            sales_que[item.id] = true
            n = n + 1
        end
    end
    Say('Sell queue: ' .. n .. ' item type(s). Open an NPC shop to sell.')
    return n
end

-- Queue everything on the Trash list (plus crystals if Drop Crystals is ON) that is
-- sitting in the bag, for sale at the next shop you open. Adds to the existing queue.
function Cleanup_Queue_Sell_Trash()
    local hits = Find_Inventory_Matches(Effective_Trash_Set())
    if #hits == 0 then
        Say('No trash items in inventory.')
        return 0
    end
    local types, stacks, unsellable = 0, 0, 0
    for _, it in ipairs(hits) do
        local r = res and res.items and res.items[it.id]
        if r and not (r.flags and r.flags['No NPC Sale']) then
            if not sales_que[it.id] then
                sales_que[it.id] = true
                types = types + 1
            end
            stacks = stacks + 1
        else
            unsellable = unsellable + 1
        end
    end
    local msg = 'Sell Trash: ' .. stacks .. ' stack(s) queued (' .. types .. ' item type(s)). Open an NPC shop to sell.'
    if unsellable > 0 then
        msg = msg .. ' ' .. unsellable .. ' stack(s) cannot be sold - use Drop Trash.'
    end
    Say(msg)
    return stacks
end

local function sell_all_items()
    local num = 0
    for index = 1, 80 do
        local item = windower.ffxi.get_items(0, index)
        if item and sales_que[item.id] and item.status == 0 then
            windower.packets.inject_outgoing(0x084, string.char(0x084, 0x06, 0, 0, item.count, 0, 0, 0, item.id % 256, math.floor(item.id / 256) % 256, index, 0))
            windower.packets.inject_outgoing(0x085, string.char(0x085, 0x04, 0, 0, 1, 0, 0, 0))
            num = num + item.count
        end
    end
    sales_que = {}
    if num > 0 then
        Say('Selling ' .. num .. ' items.')
    end
end

windower.register_event('incoming chunk', function(id, data)
    if id == 0x03C then
        -- Shop open: sell queued list
        if next(sales_que) then
            sell_all_items()
        end
    end
end)

----------------------------------------------------------------------
-- Trade helpers (Moogle crystals / Shami seals)
----------------------------------------------------------------------

local function Target_Name()
    local t = windower.ffxi.get_mob_by_target('t')
    return t and t.name or nil
end

----------------------------------------------------------------------
-- Shared trade runner.
-- Guards: one run at a time, target + range re-checked every loop, aborts if
-- chat is open, aborts when a batch doesn't reduce inventory (stall), and
-- //domo trade stop cancels it.
----------------------------------------------------------------------
local TRADE_RANGE_SQ = 36      -- mob.distance is SQUARED yalms (36 = 6 yalms)
local TRADE_MAX_LOOPS = 10     -- max trade windows per run (inventory cap)
local TRADE_MAX_STALLS = 2
local trade_running = false
local trade_abort = false
local trade_started = 0

-- Every trade entry point goes through this: UI toggle must be ON and we must be in a city.
local function Trade_Gate()
    if not Cleanup_In_City() then
        trade_enabled = false
        Say('Not in a safe area. Trade disabled.')
        return false
    end
    if not trade_enabled then
        Say('Trade is OFF. Turn it on with the Trade toggle in the Cleanup tab.')
        return false
    end
    return true
end

local function Sum_Counts(name_set)
    local total = 0
    for _, it in ipairs(Find_Inventory_Matches(name_set)) do
        total = total + (it.count or 1)
    end
    return total
end

local function Trade_Target_Ok(expected)
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not t.name then return false, 'lost target' end
    if expected and t.name ~= expected then return false, 'target changed to ' .. t.name end
    if t.distance and t.distance > TRADE_RANGE_SQ then return false, 'too far from ' .. t.name end
    return true
end

function Cleanup_Trade_Stop()
    if trade_running then
        trade_abort = true
        Say('Stopping trade after the current step...')
    else
        Say('No trade running.')
    end
end

-- build_batch() -> { {name=, count=}, ... }   signature() -> number that should shrink
-- done() -> optional extra stop check (true = stop)
local function Run_Trade(label, build_batch, signature, done)
    if trade_running and os.clock() - trade_started < 300 then
        Say('A trade is already running. //domo trade stop to cancel.')
        return
    end
    local expected = Target_Name()
    if not expected then
        Say('Target an NPC first.')
        return
    end
    trade_running, trade_abort, trade_started = true, false, os.clock()

    coroutine.schedule(function()
        local loops, stalls, reason = 0, 0, nil
        while loops < TRADE_MAX_LOOPS do
            loops = loops + 1
            if trade_abort then reason = 'stopped' break end
            if not Cleanup_In_City() then
                trade_enabled = false
                Say('Not in a safe area. Trade disabled.')
                reason = 'aborted: not in a safe area'
                break
            end
            if not trade_enabled then reason = 'aborted: trade switched off' break end
            local ok, why = Trade_Target_Ok(expected)
            if not ok then reason = 'aborted: ' .. why break end
            local info = windower.ffxi.get_info()
            if info and info.chat_open then reason = 'aborted: chat is open' break end

            local batch = build_batch()
            if #batch == 0 then break end
            local before = signature()

            local cmd = 'input /tradenpc'
            for _, it in ipairs(batch) do
                cmd = cmd .. string.format(' %d "%s"', it.count or 1, it.name)
            end
            windower.send_command(cmd)
            coroutine.sleep(1.5)
            if trade_abort then reason = 'stopped' break end
            Press_Enter(0.2)
            coroutine.sleep(0.9)
            Press_Enter(0.15)
            coroutine.sleep(1.2)

            if signature() >= before then
                stalls = stalls + 1
                if stalls >= TRADE_MAX_STALLS then
                    reason = 'aborted: nothing is getting traded (range? wrong NPC? /tradenpc addon not loaded?)'
                    break
                end
            else
                stalls = 0
            end
            if done and done() then break end
        end
        trade_running = false
        Say('Trade ' .. (reason or 'finished') .. ': ' .. tostring(label) .. '.')
    end, 0.15)
end

-- More reliable trade: inject trade menu items by index using packets when possible.
-- Simple robust approach used by many addons: /trade then add items.
function Cleanup_Trade_Target()
    if not Trade_Gate() then return end
    local name = Target_Name()
    if not name then
        Say('Target Shami or an Ephemeral Moogle first.')
        return
    end
    local l = Lower(name)
    if l:find('ephemeral moogle', 1, true) or l == 'ephemeral moogle' then
        Cleanup_Trade_List(MOOGLE_ITEMS, 'Ephemeral Moogle')
    elseif l:find('shami', 1, true) then
        Cleanup_Trade_List(SHAMI_ITEMS, 'Shami')
    else
        Say('Target is not Shami or Ephemeral Moogle (' .. name .. ').')
    end
end

function Cleanup_Trade_List(names, label)
    local set = {}
    for _, n in ipairs(names) do set[Lower(n)] = true end
    local hits = Find_Inventory_Matches(set)
    if #hits == 0 then
        Say('No ' .. tostring(label) .. ' items in inventory.')
        return
    end
    Cleanup_Trade_Stacks(set, tostring(label))
end

-- Trade every matching stack to current target until inventory is clear.
-- FFXI trade window = max 8 slots; each slot gets one full stack (count).
function Cleanup_Trade_Stacks(name_set, label)
    if not Trade_Gate() then return end
    if not Target_Name() then
        Say('Target an NPC first.')
        return
    end
    if #Find_Inventory_Matches(name_set) == 0 then
        Say('Nothing to trade (' .. tostring(label) .. ').')
        return
    end
    Say('Trading all ' .. tostring(label) .. ' to ' .. tostring(Target_Name()) .. '...')
    Run_Trade(label,
        function()
            local batch = {}
            for i, it in ipairs(Find_Inventory_Matches(name_set)) do
                if i > 8 then break end
                batch[#batch + 1] = { name = it.name, count = it.count or 1 }
            end
            return batch
        end,
        function() return Sum_Counts(name_set) end)
end

-- //domo trade all Item Name  — trade every stack of that item to <t>
function Cleanup_Trade_All_Item(item_name)
    item_name = windower.convert_auto_trans and windower.convert_auto_trans(item_name) or item_name
    item_name = tostring(item_name or ''):match('^%s*(.-)%s*$') or ''
    item_name = item_name:gsub('^"(.*)"$', '%1')
    item_name = item_name:gsub("^'(.*)'$", '%1')
    if item_name == '' then
        Say('Usage: //domo trade all Item Name')
        return
    end
    if not Target_Name() then
        Say('Target the NPC first, then //domo trade all ' .. item_name)
        return
    end
    local set = { [Lower(item_name)] = true }
    -- Resolve exact inventory name casing if present
    local hits = Find_Inventory_Matches(set)
    if #hits == 0 then
        -- try fuzzy: any inventory item whose name equals ignore case
        Say('No "' .. item_name .. '" in inventory.')
        return
    end
    Cleanup_Trade_Stacks(set, hits[1].name)
end

----------------------------------------------------------------------
-- Trade queue (Oboro-style combined trades)
-- //domo trade add <item>   — queue this item type (weapon, Pluton, …)
-- //domo trade remove <item>
-- //domo trade clear
-- //domo trade list
-- //domo trade go           — trade combined queue to <t> until materials gone
-- Materials (stackable) refill each window; singles (weapons) included 1/slot when present.
----------------------------------------------------------------------

trade_queue = trade_queue or {}  -- list of { name = 'Pluton', all = true/false }

local function Trade_Queue_Find(name)
    local l = Lower(name)
    for i, e in ipairs(trade_queue) do
        if Lower(e.name) == l then return i, e end
    end
    return nil, nil
end

function Cleanup_Trade_Add(name, all_flag)
    name = windower.convert_auto_trans and windower.convert_auto_trans(name) or name
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    name = name:gsub('^"(.*)"$', '%1')
    name = name:gsub("^'(.*)'$", '%1')
    if name == '' then
        Say('Usage: //domo trade add Item Name')
        return
    end
    local idx, ent = Trade_Queue_Find(name)
    if idx then
        if all_flag then ent.all = true end
        Say('Trade queue updated: ' .. ent.name .. (ent.all and ' (all stacks)' or ''))
        return
    end
    trade_queue[#trade_queue + 1] = { name = name, all = all_flag and true or false }
    Say('Trade queue add: ' .. name .. (all_flag and ' (all stacks)' or ''))
end

function Cleanup_Trade_Remove(name)
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    name = name:gsub('^"(.*)"$', '%1')
    name = name:gsub("^'(.*)'$", '%1')
    local idx = Trade_Queue_Find(name)
    if not idx then
        Say('Not in trade queue: ' .. name)
        return
    end
    table.remove(trade_queue, idx)
    Say('Trade queue remove: ' .. name)
end

function Cleanup_Trade_Clear()
    trade_queue = {}
    Say('Trade queue cleared.')
end

function Cleanup_Trade_List_Queue()
    if #trade_queue == 0 then
        Say('Trade queue empty. //domo trade add <item>')
        return
    end
    Say('Trade queue:')
    for i, e in ipairs(trade_queue) do
        Say(string.format('  %d. %s%s', i, e.name, e.all and ' [all]' or ''))
    end
end

-- Build one trade window from queue: prefer 1 of each non-all (weapon), then fill with all-stacks materials.
local function Build_Trade_Batch_From_Queue()
    local batch = {} -- {name, count}
    local used = 0
    -- Pass 1: singles (weapons / one-off) — one stack each if present
    for _, e in ipairs(trade_queue) do
        if used >= 8 then break end
        if not e.all then
            local set = { [Lower(e.name)] = true }
            local hits = Find_Inventory_Matches(set)
            if #hits > 0 then
                local it = hits[1]
                batch[#batch + 1] = { name = it.name, count = 1 }  -- weapons usually qty 1
                used = used + 1
            end
        end
    end
    -- Pass 2: materials marked all — full stacks until 8 slots
    for _, e in ipairs(trade_queue) do
        if used >= 8 then break end
        if e.all then
            local set = { [Lower(e.name)] = true }
            local hits = Find_Inventory_Matches(set)
            for _, it in ipairs(hits) do
                if used >= 8 then break end
                batch[#batch + 1] = { name = it.name, count = it.count or 1 }
                used = used + 1
            end
        end
    end
    -- Pass 3: any remaining queue entries not yet included (treat as material stacks)
    for _, e in ipairs(trade_queue) do
        if used >= 8 then break end
        local already = false
        for _, b in ipairs(batch) do
            if Lower(b.name) == Lower(e.name) then already = true break end
        end
        if not already then
            local set = { [Lower(e.name)] = true }
            local hits = Find_Inventory_Matches(set)
            for _, it in ipairs(hits) do
                if used >= 8 then break end
                batch[#batch + 1] = { name = it.name, count = it.count or 1 }
                used = used + 1
            end
        end
    end
    return batch
end

local function Queue_Has_Any_Inventory()
    for _, e in ipairs(trade_queue) do
        local hits = Find_Inventory_Matches({ [Lower(e.name)] = true })
        if #hits > 0 then return true end
    end
    return false
end

-- True if every "all" material still has inventory (continue loop).
-- Stop when any all-material is empty (hit the wall / out of mats) OR nothing left.
local function Queue_Materials_Remaining()
    local any_all = false
    for _, e in ipairs(trade_queue) do
        if e.all then
            any_all = true
            local hits = Find_Inventory_Matches({ [Lower(e.name)] = true })
            if #hits > 0 then return true end
        end
    end
    if not any_all then
        return Queue_Has_Any_Inventory()
    end
    return false
end

function Cleanup_Trade_Go()
    if not Trade_Gate() then return end
    if not Target_Name() then
        Say('Target the NPC first, then //domo trade go')
        return
    end
    if #trade_queue == 0 then
        Say('Trade queue empty. Add items: //domo trade add "Weapon" | //domo trade all Pluton')
        return
    end
    if not Queue_Has_Any_Inventory() then
        Say('None of the queued items are in inventory.')
        return
    end
    Say('Combined trade -> ' .. Target_Name() .. ' (' .. #trade_queue .. ' queued type(s))...')

    Run_Trade('combined queue',
        Build_Trade_Batch_From_Queue,
        function()
            local set = {}
            for _, e in ipairs(trade_queue) do set[Lower(e.name)] = true end
            return Sum_Counts(set)
        end,
        function()
            -- Stop when all "all" materials are gone (even if a weapon remains) or nothing is left.
            local has_all, mats_left = false, false
            for _, e in ipairs(trade_queue) do
                if e.all then
                    has_all = true
                    if #Find_Inventory_Matches({ [Lower(e.name)] = true }) > 0 then mats_left = true end
                end
            end
            if has_all and not mats_left then return true end
            return not Queue_Has_Any_Inventory()
        end)
end

----------------------------------------------------------------------
-- Toggles / tick
----------------------------------------------------------------------

function Cleanup_Toggle_Enabled()
    cleanup_enabled = not cleanup_enabled
    return cleanup_enabled
end

function Cleanup_Toggle_Auto_Trash()
    auto_trash_enabled = not auto_trash_enabled
    return auto_trash_enabled
end

function Cleanup_Toggle_Drop_Crystals()
    drop_crystals_enabled = not drop_crystals_enabled
    return drop_crystals_enabled
end

function Cleanup_Drop_Crystals_On()
    return drop_crystals_enabled and true or false
end

function Cleanup_Trade_On()
    return trade_enabled and true or false
end

function Cleanup_Toggle_Trade()
    if trade_enabled then
        trade_enabled = false
        Say('Trade OFF.')
        return false
    end
    if not Cleanup_In_City() then
        trade_enabled = false
        Say('Not in a safe area. Trade disabled.')
        return false
    end
    trade_enabled = true
    Say('Trade ON (cities only, max ' .. TRADE_MAX_LOOPS .. ' trades per run).')
    return true
end

-- Called every tick and on zone change: leaving a city forces trade OFF.
function Cleanup_Trade_Enforce_Area(zone_id)
    local in_city
    if zone_id then in_city = CITY_ZONES[zone_id] == true else in_city = Cleanup_In_City() end
    if trade_enabled and not in_city then
        trade_enabled = false
        trade_abort = true
        Say('Not in a safe area. Trade disabled.')
    end
end

function Cleanup_Tick()
    Cleanup_Trade_Enforce_Area()
    if cleanup_enabled then
        Cleanup_Open_Nearby_Chest()
    end
    -- Trash only drops on its own Auto-Trash toggle (the Chests toggle no longer turns it on).
    if auto_trash_enabled then
        Cleanup_Drop_Trash_Once()
    end
end

-- //domo subcommands handled from Party_Command or Domo addon command
local function Cleanup_Parse_Item_Name(args, start_i)
    start_i = start_i or 1
    local parts = {}
    for i = start_i, #(args or {}) do
        parts[#parts + 1] = args[i]
    end
    local name = table.concat(parts, ' ')
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    -- strip matching quotes: "Foo Bar" or 'Foo Bar'
    name = name:gsub('^"(.*)"$', '%1')
    name = name:gsub("^'(.*)'$", '%1')
    name = name:match('^%s*(.-)%s*$') or ''
    if windower.convert_auto_trans then
        name = windower.convert_auto_trans(name) or name
    end
    return name
end

function Cleanup_Command(cmd, args)
    cmd = Lower(cmd or '')
    local rest = table.concat(args or {}, ' ')
    if cmd == 'trash' then
        local sub = Lower(args[1] or '')
        local name = Cleanup_Parse_Item_Name(args, 2)
        if sub == 'add' then
            if name == '' then print('//domo trash add "Item Name"') else Cleanup_Trash_Add(name) end
        elseif sub == 'remove' or sub == 'rem' then
            if name == '' then print('//domo trash remove "Item Name"') else Cleanup_Trash_Remove(name) end
        elseif sub == 'list' then Cleanup_Trash_List()
        elseif sub == 'drop' then Say('Use the Drop Trash button in the Cleanup tab.')
        else
            print('//domo trash add|remove|list|drop "Item Name"')
        end
        return true
    elseif cmd == 'sell' then
        local sub = Lower(args[1] or '')
        local name = Cleanup_Parse_Item_Name(args, 2)
        if sub == 'add' then
            if name == '' then print('//domo sell add "Item Name"') else Cleanup_Sell_Add(name) end
        elseif sub == 'remove' or sub == 'rem' then
            if name == '' then print('//domo sell remove "Item Name"') else Cleanup_Sell_Remove(name) end
        elseif sub == 'list' then Cleanup_Sell_List()
        elseif sub == 'queue' or sub == '' then Say('Use the Sell (queue) button in the Cleanup tab.')
        else
            if args[1] then Cleanup_Sell_Add(Cleanup_Parse_Item_Name(args, 1)) end
        end
        return true
    elseif cmd == 'trade' then
        local sub = Lower(args[1] or '')
        if sub == 'all' then
            local name = Cleanup_Parse_Item_Name(args, 2)
            if name == '' then
                print('//domo trade all "Item Name"')
                return true
            end
            Cleanup_Trade_Add(name, true)
            if Target_Name() then
                Cleanup_Trade_Go()
            else
                Say('Queued. Target NPC and //domo trade go  (or trade all again while targeted).')
            end
        elseif sub == 'add' then
            local name = Cleanup_Parse_Item_Name(args, 2)
            if name == '' then print('//domo trade add "Item Name"') else Cleanup_Trade_Add(name, false) end
        elseif sub == 'remove' or sub == 'rem' then
            local name = Cleanup_Parse_Item_Name(args, 2)
            if name == '' then print('//domo trade remove "Item Name"') else Cleanup_Trade_Remove(name) end
        elseif sub == 'stop' or sub == 'cancel' then
            Cleanup_Trade_Stop()
        elseif sub == 'clear' then
            Cleanup_Trade_Clear()
        elseif sub == 'list' then
            Cleanup_Trade_List_Queue()
        elseif sub == 'go' or sub == 'start' then
            Cleanup_Trade_Go()
        elseif sub == '' or sub == 'target' then
            Cleanup_Trade_Target()
        else
            -- //domo trade Item Name → add single + go if targeted
            Cleanup_Trade_Add(table.concat(args, ' '), false)
            if Target_Name() then Cleanup_Trade_Go() end
        end
        return true
    elseif cmd == 'cleanup' then
        Say('Cleanup is UI-only. Use the Cleanup tab buttons.')
        return true
    end
    return false
end

windower.register_event('load', function()
    Cleanup_Reload_Lists()
    cleanup_enabled, auto_trash_enabled, drop_crystals_enabled, trade_enabled = false, false, false, false
end)

windower.register_event('zone change', function(new_id)
    chest_tries = {}
    drop_tries = {}
    Cleanup_Trade_Enforce_Area(new_id)
end)

-- Reload lists at load time if addon already running
pcall(Cleanup_Reload_Lists)
