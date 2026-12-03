-- CLEANUP LOGIC
-- Chests (Abyssea Pyxis + Forbidden Key), trash drops, NPC shop sell, trades
-- (Ephemeral Moogle crystals/clusters, Shami seals/crests).

cleanup_enabled = cleanup_enabled or false
auto_trash_enabled = auto_trash_enabled or false
drop_crystals_enabled = drop_crystals_enabled or false  -- OFF = keep crystals/clusters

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

function Cleanup_Open_Nearby_Chest()
    if not Any_Chest_Enabled() then return false end
    if os.clock() - (last_chest_try or 0) < CHEST_GAP then return false end
    if isCasting or (isBusy or 0) > 0 then return false end
    local player = windower.ffxi.get_player()
    if not player then return false end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me or type(me.x) ~= 'number' then return false end

    local best, best_d = nil, 12
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob) and Chest_Color_Allowed(mob.name) and type(mob.x) == 'number' then
            local dx, dy = mob.x - me.x, mob.y - me.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < best_d then best, best_d = mob, d end
        end
    end
    if not best then return false end

    last_chest_try = os.clock()
    windower.send_command('input /target ' .. best.id)
    coroutine.schedule(function()
        if Has_Item_Named('Forbidden Key') then
            windower.send_command('input /item "Forbidden Key" <t>')
        else
            windower.send_command('input /item "Forbidden Key" <t>')
        end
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

function Cleanup_Drop_Trash_Once()
    if os.clock() - (last_drop_try or 0) < DROP_GAP then return false end
    local hits = Find_Inventory_Matches(Effective_Trash_Set())
    if #hits == 0 then return false end
    local it = hits[1]
    last_drop_try = os.clock()
    -- /drop by name is unreliable; use command that works in Windower:
    windower.send_command('input /item "' .. it.name .. '" <me>')
    -- Prefer packet-style drop if available via simple chat:
    windower.send_command('discard ' .. tostring(it.index))
    windower.send_command('setkey enter down; wait 0.15; setkey enter up')
    coroutine.schedule(function()
        windower.send_command('setkey enter down; wait 0.1; setkey enter up')
    end, 0.4)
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
            windower.send_command('discard ' .. tostring(it.index))
            windower.send_command('setkey enter down; wait 0.12; setkey enter up')
            coroutine.sleep(0.8)
            windower.send_command('setkey enter down; wait 0.1; setkey enter up')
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

local function Trade_Items_Named(names)
    local set = {}
    for _, n in ipairs(names) do set[Lower(n)] = true end
    local hits = Find_Inventory_Matches(set)
    if #hits == 0 then
        Say('Nothing to trade for this target.')
        return false
    end
    -- Trade up to 8 slots per window (FFXI trade limit)
    local slot = 0
    for _, it in ipairs(hits) do
        if slot >= 8 then break end
        slot = slot + 1
        -- /item trade pattern varies; use tradenpc style commands
        windower.send_command(string.format('input /item "%s" <t>', it.name))
    end
    -- Build trade via windower trade if available
    -- Fallback: open trade and confirm
    coroutine.schedule(function()
        -- Use classic approach: multiple /tradenpc is handled by game when trade open
        windower.send_command('setkey enter down; wait 0.15; setkey enter up')
    end, 0.5)
    Say('Trade attempt: ' .. slot .. ' stack(s) toward ' .. tostring(Target_Name() or 'target'))
    return true
end

-- More reliable trade: inject trade menu items by index using packets when possible.
-- Simple robust approach used by many addons: /trade then add items.
function Cleanup_Trade_Target()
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
    if not Target_Name() then
        Say('Target an NPC first.')
        return
    end
    local hits = Find_Inventory_Matches(name_set)
    if #hits == 0 then
        Say('Nothing to trade (' .. tostring(label) .. ').')
        return
    end
    Say('Trading all ' .. tostring(label) .. ' (' .. #hits .. ' stack(s)) to ' .. tostring(Target_Name()) .. '...')

    coroutine.schedule(function()
        local guard = 0
        while guard < 60 do
            guard = guard + 1
            hits = Find_Inventory_Matches(name_set)
            if #hits == 0 then break end

            -- Up to 8 stacks per trade window; full stack counts
            local n = math.min(8, #hits)
            local cmd = 'input /tradenpc'
            for i = 1, n do
                local it = hits[i]
                -- /tradenpc <qty> "Item Name"  (repeat for multi-slot)
                cmd = cmd .. string.format(' %d "%s"', it.count or 1, it.name)
            end
            windower.send_command(cmd)
            coroutine.sleep(1.4)
            -- Confirm trade window
            windower.send_command('setkey enter down; wait 0.2; setkey enter up')
            coroutine.sleep(0.8)
            windower.send_command('setkey enter down; wait 0.15; setkey enter up')
            coroutine.sleep(1.0)
        end
        Say('Trade done: ' .. tostring(label) .. '.')
    end, 0.15)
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
    Say('Combined trade → ' .. Target_Name() .. ' (' .. #trade_queue .. ' queued type(s))...')

    coroutine.schedule(function()
        local guard = 0
        while guard < 80 do
            guard = guard + 1
            if not Queue_Materials_Remaining() and not Queue_Has_Any_Inventory() then
                break
            end
            local batch = Build_Trade_Batch_From_Queue()
            if #batch == 0 then break end

            local cmd = 'input /tradenpc'
            for _, it in ipairs(batch) do
                cmd = cmd .. string.format(' %d "%s"', it.count or 1, it.name)
            end
            windower.send_command(cmd)
            coroutine.sleep(1.5)
            windower.send_command('setkey enter down; wait 0.2; setkey enter up')
            coroutine.sleep(0.9)
            windower.send_command('setkey enter down; wait 0.15; setkey enter up')
            coroutine.sleep(1.2)

            -- If no materials (all) left, stop even if weapon remains
            local mats_left = false
            local has_all = false
            for _, e in ipairs(trade_queue) do
                if e.all then
                    has_all = true
                    if #Find_Inventory_Matches({ [Lower(e.name)] = true }) > 0 then
                        mats_left = true
                    end
                end
            end
            if has_all and not mats_left then
                break
            end
            if not Queue_Has_Any_Inventory() then break end
        end
        Say('Combined trade finished.')
    end, 0.15)
end

----------------------------------------------------------------------
-- Toggles / tick
----------------------------------------------------------------------

function Cleanup_Toggle_Enabled()
    cleanup_enabled = not cleanup_enabled
    if settings then
        settings.cleanup_enabled = cleanup_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return cleanup_enabled
end

function Cleanup_Toggle_Auto_Trash()
    auto_trash_enabled = not auto_trash_enabled
    if settings then
        settings.auto_trash_enabled = auto_trash_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return auto_trash_enabled
end

function Cleanup_Toggle_Drop_Crystals()
    drop_crystals_enabled = not drop_crystals_enabled
    if settings then
        settings.drop_crystals_enabled = drop_crystals_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return drop_crystals_enabled
end

function Cleanup_Drop_Crystals_On()
    if settings and settings.drop_crystals_enabled ~= nil then
        drop_crystals_enabled = settings.drop_crystals_enabled
    end
    return drop_crystals_enabled and true or false
end

function Cleanup_Tick()
    if settings then
        if settings.cleanup_enabled ~= nil then cleanup_enabled = settings.cleanup_enabled end
        if settings.auto_trash_enabled ~= nil then auto_trash_enabled = settings.auto_trash_enabled end
        if settings.drop_crystals_enabled ~= nil then drop_crystals_enabled = settings.drop_crystals_enabled end
    end
    if cleanup_enabled then
        Cleanup_Open_Nearby_Chest()
    end
    if auto_trash_enabled or cleanup_enabled then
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
        elseif sub == 'drop' then Cleanup_Drop_All_Trash()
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
        elseif sub == 'queue' or sub == '' then Cleanup_Queue_Sell_List()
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
        Cleanup_Queue_Sell_List()
        Cleanup_Drop_All_Trash()
        Cleanup_Open_Nearby_Chest()
        return true
    end
    return false
end

windower.register_event('load', function()
    Cleanup_Reload_Lists()
    if settings then
        if settings.cleanup_enabled ~= nil then cleanup_enabled = settings.cleanup_enabled end
        if settings.auto_trash_enabled ~= nil then auto_trash_enabled = settings.auto_trash_enabled end
        if settings.drop_crystals_enabled ~= nil then drop_crystals_enabled = settings.drop_crystals_enabled end
    end
end)

-- Reload lists at load time if addon already running
pcall(Cleanup_Reload_Lists)
