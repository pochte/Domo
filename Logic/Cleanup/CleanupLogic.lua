         
-- DOMO CLEANUP SYSTEM
--
-- Sections:
--   CLEANUP CORE
--   ITEM LIST FILES
--   ZONE RESTRICTIONS
--   TRASH SET HELPER
--   SELL LOGIC
--   TRADE LOGIC
--   TRASH LOGIC
--   CHEST LOGIC
--   TOGGLES & TICK
--   COMMANDS & EVENTS
         


         
-- CLEANUP CORE
         

cleanup_enabled = false
auto_trash_enabled = false
drop_crystals_enabled = false
trade_enabled = false

local CRYSTAL_CLUSTER_ITEMS = {
    'Fire Crystal', 'Ice Crystal', 'Wind Crystal', 'Earth Crystal',
    'Lightning Crystal', 'Water Crystal', 'Light Crystal', 'Dark Crystal',
    'Fire Cluster', 'Ice Cluster', 'Wind Cluster', 'Earth Cluster',
    'Lightning Cluster', 'Water Cluster', 'Light Cluster', 'Dark Cluster',
}

local packets = require('packets')

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end

local function Lower(s)
    return string.lower(tostring(s or ''))
end

local function Zone_Id()
    local info = windower.ffxi.get_info()
    return info and info.zone or nil
end

local function Idle_And_Free()
    if isCasting or (isBusy or 0) > 0 then return false end

    local info = windower.ffxi.get_info()
    if not info or not info.logged_in or info.mog_house then
        return false
    end
    -- chat_open intentionally NOT checked: blocks chest/auto-trash too often.

    local player = windower.ffxi.get_player()
    if not player or player.status ~= 0 then return false end

    return true
end

local function Item_Name(id)
    if not id or not res or not res.items or not res.items[id] then
        return nil
    end

    return res.items[id].en or res.items[id].enl
end

local function Find_Inventory_Matches(name_set)
    local hits = {}
    local inv = windower.ffxi.get_items(0)

    if not inv then return hits end

    for index = 1, (inv.max or 80) do
        local it = inv[index]

        if it and it.id and it.id ~= 0 and (it.status or 0) == 0 then
            local name = Item_Name(it.id)

            if name and name_set[Lower(name)] then
                hits[#hits + 1] = {
                    index = index,
                    id = it.id,
                    count = it.count or 1,
                    name = name,
                }
            end
        end
    end

    return hits
end

local function Inventory_Count_By_Id(id)
    local total = 0
    local inv = windower.ffxi.get_items(0)

    if not inv then return total end

    for index = 1, (inv.max or 80) do
        local it = inv[index]

        if it and it.id == id and (it.status or 0) == 0 then
            total = total + (it.count or 1)
        end
    end

    return total
end

local function Has_Item_Named(want)
    return #Find_Inventory_Matches({
        [Lower(want)] = true,
    }) > 0
end


         
-- ITEM LIST FILES
         

local trash_list = {}
local sell_list = {}
local trash_set = {}
local sell_set = {}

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

function Cleanup_Reload_Lists()
    Load_List_File('data/Trash.lua', trash_list, trash_set)
    Load_List_File('data/NpcSell.lua', sell_list, sell_set)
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
        if Lower(n) ~= l then
            out[#out + 1] = n
        end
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
        if Lower(n) ~= l then
            out[#out + 1] = n
        end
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


         
-- ZONE RESTRICTIONS
         

local CHEST_ZONES = {
    [15] = true, [45] = true, [132] = true,
    [215] = true, [216] = true, [217] = true,
    [218] = true, [253] = true, [254] = true,
    [288] = true, [289] = true, [291] = true,
}

-- Prefer zone *name* so we still work if an ID is wrong/missing.
local function In_Abyssea_By_Name()
    local z = Zone_Id()
    if not z or not res or not res.zones or not res.zones[z] then
        return false
    end
    local n = Lower(res.zones[z].en or res.zones[z].english or '')
    return n:find('abyssea', 1, true) ~= nil
end

local CITY_ZONES = {
    [230] = true, [231] = true, [232] = true,
    [234] = true, [235] = true, [236] = true,
    [237] = true, [238] = true, [239] = true,
    [240] = true, [241] = true, [242] = true,
    [243] = true, [244] = true, [245] = true,
    [246] = true, [247] = true, [248] = true,
    [249] = true, [250] = true, [252] = true,
    [26] = true, [48] = true, [50] = true, [53] = true,
    [256] = true, [257] = true,
    [280] = true, -- Mog Garden
}

local function In_Chest_Zone()
    if In_Abyssea_By_Name() then return true end
    local z = Zone_Id()
    return z ~= nil and CHEST_ZONES[z] == true
end

function Cleanup_In_City()
    local z = Zone_Id()
    return z ~= nil and CITY_ZONES[z] == true
end


         
-- TRASH SET HELPER
         

function Cleanup_Drop_Crystals_On()
    return drop_crystals_enabled and true or false
end

local function Effective_Trash_Set()
    local set = {}

    for k, v in pairs(trash_set) do
        if v then set[k] = true end
    end

    if Cleanup_Drop_Crystals_On() then
        for _, name in ipairs(CRYSTAL_CLUSTER_ITEMS) do
            set[Lower(name)] = true
        end
    end

    return set
end


         
-- SELL LOGIC
-- Existing NPC shop packet workflow.
         

local sales_que = {}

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

    local msg = 'Sell Trash: ' .. stacks .. ' stack(s) queued (' ..
        types .. ' item type(s)). Open an NPC shop to sell.'

    if unsellable > 0 then
        msg = msg .. ' ' .. unsellable ..
            ' stack(s) cannot be sold - use Drop Trash.'
    end

    Say(msg)
    return stacks
end

-- NPC sales are sent in batches of 32 inventory slots. This matches the
-- largest burst that has been observed to work reliably in-game, with a
-- short pause between batches so the shop can process them.
local sell_job = nil
local SELL_BATCH_SIZE = 32
local SELL_BATCH_PAUSE = 0.5

local function Current_Gil()
    local items = windower.ffxi.get_items()
    return items and tonumber(items.gil) or 0
end

local function Format_Gil(value)
    local text = tostring(math.floor(math.max(0, tonumber(value) or 0)))
    local out = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return out:gsub('^,', '')
end

local function Finish_Sell_Job()
    local job = sell_job
    if not job then return end

    sell_job = nil

    -- Only report the final total once the entire queue has been sent.
    -- Allow the final gil update to settle before reading the wallet.
    coroutine.schedule(function()
        local earned = math.max(0, Current_Gil() - job.start_gil)
        Say('Sell complete. Total gil made: ' .. Format_Gil(earned) .. '.')
    end, 0.75)
end

local function Send_Next_Sell_Batch()
    local job = sell_job
    if not job then return end

    local sent = 0
    while job.next_index <= #job.items and sent < SELL_BATCH_SIZE do
        local entry = job.items[job.next_index]
        job.next_index = job.next_index + 1

        -- Refresh each slot immediately before sending its sale request.
        local item = windower.ffxi.get_items(0, entry.index)
        if item and item.id == entry.id and (item.status or 0) == 0 then
            local count = item.count or 1
            windower.packets.inject_outgoing(
                0x084,
                string.char(
                    0x084, 0x06, 0, 0,
                    count % 256, math.floor(count / 256) % 256,
                    math.floor(count / 65536) % 256,
                    math.floor(count / 16777216) % 256,
                    entry.id % 256,
                    math.floor(entry.id / 256) % 256,
                    entry.index, 0
                )
            )
            windower.packets.inject_outgoing(
                0x085,
                string.char(0x085, 0x04, 0, 0, 1, 0, 0, 0)
            )
            sent = sent + 1
        end
    end

    if job.next_index <= #job.items then
        coroutine.schedule(function()
            if sell_job == job then Send_Next_Sell_Batch() end
        end, SELL_BATCH_PAUSE)
    else
        Finish_Sell_Job()
    end
end

local function sell_all_items()
    if sell_job then return end

    local items = {}
    local total = 0
    local inv = windower.ffxi.get_items(0)
    if not inv then
        sales_que = {}
        Say('Could not read inventory for selling.')
        return
    end

    for index = 1, (inv.max or 80) do
        local item = inv[index]
        if item and item.id and sales_que[item.id] and (item.status or 0) == 0 then
            local name = Item_Name(item.id) or ('Item ' .. tostring(item.id))
            items[#items + 1] = {
                index = index,
                id = item.id,
                name = name,
            }
            total = total + (item.count or 1)
        end
    end

    sales_que = {}

    if #items == 0 then
        Say('No queued sell items found in inventory.')
        return
    end

    sell_job = {
        items = items,
        next_index = 1,
        start_gil = Current_Gil(),
        total_items = total,
    }

    Say('Selling ' .. total .. ' items across ' .. #items .. ' inventory slot(s)...')
    Send_Next_Sell_Batch()
end

windower.register_event('incoming chunk', function(id, data)
    if id == 0x03C and next(sales_que) then
        sell_all_items()
        return
    end
end)


         
-- TRADE LOGIC (Exact Ivaar TradeNPC 0x36 packet logic, built natively into Domo)
         

require('pack')
local bit = require('bit')

trade_queue = trade_queue or {}

local EPHEMERAL_ITEMS = {
    'Fire Crystal', 'Ice Crystal', 'Wind Crystal', 'Earth Crystal',
    'Lightning Crystal', 'Water Crystal', 'Light Crystal', 'Dark Crystal',
    'Fire Cluster', 'Ice Cluster', 'Wind Cluster', 'Earth Cluster',
    'Lightning Cluster', 'Water Cluster', 'Light Cluster', 'Dark Cluster',
}

local SHAMI_SEALS = {
    "Beastmen's Seal",
    "Kindred's Seal",
    "Kindred's Crest",
    "High Kindred's Crest",
    "Sacred Kindred's Crest",
}

local function Trade_Queue_Find(name)
    local l = Lower(name)
    for i, entry in ipairs(trade_queue) do
        if Lower(entry.name) == l then
            return i, entry
        end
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

    local idx, entry = Trade_Queue_Find(name)
    if idx then
        if all_flag then entry.all = true end
        Say('Trade queue updated: ' .. entry.name .. (entry.all and ' (all stacks)' or ''))
        return
    end

    trade_queue[#trade_queue + 1] = {
        name = name,
        all = all_flag and true or false,
    }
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
    for i, entry in ipairs(trade_queue) do
        Say(string.format('  %d. %s%s', i, entry.name, entry.all and ' [all]' or ''))
    end
end

local TRADE_SLOTS = 8
local TRADE_WAIT = 4.2
local TRADE_MAX_ROUNDS = 60
local trade_running = false
local trade_abort = false
local trade_text_skip_until = 0

local function Trade_Valid_Target(npc)
    if not npc or not npc.id or not npc.index then return false end
    local d = type(npc.distance) == 'number' and math.sqrt(npc.distance) or 999
    if d < 6 and npc.valid_target and npc.is_npc and bit.band(npc.spawn_type or 0, 0xDF) == 2 then
        return true
    end
    return false
end

local function Trade_Get_Item_Res(name)
    if not res or not res.items then return nil end
    local want = Lower(windower.convert_auto_trans and windower.convert_auto_trans(name) or name)
    for _, v in pairs(res.items) do
        if v and (Lower(v.en) == want or Lower(v.enl or '') == want) then
            return v
        end
    end
    return nil
end

local function Trade_Find_Item_Slot(inventory, item_id, count, exclude)
    for k, v in ipairs(inventory) do
        if v and v.id == item_id and (v.count or 0) >= count and (v.status or 0) == 0 and not exclude[k] then
            return k
        end
    end
    return nil
end

-- Exact Ivaar TradeNPC packet builder & injector:
-- Builds up to 8 inventory slots from 'wanted' and injects 0x36 directly.
-- Returns: sent (bool), inv_total (number of matching items still in bag)
local function Trade_Inject_Round(target, wanted)
    local inventory = windower.ffxi.get_items(0)
    if not inventory then return false, 0 end

    local ind = {}
    local qty = {}
    local exclude = {}
    local inv_total = 0

    for _, want in ipairs(wanted) do
        local item = Trade_Get_Item_Res(want.name)
        if item and not (item.flags and item.flags['Linkshell'] == true) then
            local stack = item.stack or item.stack_size or 1
            -- Count total available in bag for progress verification
            local available = 0
            for idx = 1, (inventory.max or 80) do
                local slot = inventory[idx]
                if slot and slot.id == item.id and (slot.status or 0) == 0 then
                    available = available + (slot.count or 1)
                end
            end
            inv_total = inv_total + available

            local units = want.all and available or math.min(stack, available)
            while units > 0 and #ind < TRADE_SLOTS do
                local count = units > stack and stack or units
                local index = Trade_Find_Item_Slot(inventory, item.id, count, exclude)
                if not index then
                    -- Partial stack smaller than full stack size: find whatever count is in that slot
                    for k, v in ipairs(inventory) do
                        if v and v.id == item.id and (v.count or 0) > 0 and (v.status or 0) == 0 and not exclude[k] then
                            index = k
                            count = math.min(units, v.count)
                            break
                        end
                    end
                end
                if not index then break end
                exclude[index] = true
                ind[#ind + 1] = index
                qty[#qty + 1] = count
                units = units - count
            end
        end
    end

    local num = #ind
    if num == 0 then
        return false, inv_total
    end

    for x = num, 8 do
        ind[x + 1] = 0
        qty[x + 1] = 0
    end

    local menu_item = ('C4I11C10HI'):pack(
        0x36, 0x20, 0x00, 0x00, target.id,
        qty[1], qty[2], qty[3], qty[4], qty[5], qty[6], qty[7], qty[8], qty[9], 0x00,
        ind[1], ind[2], ind[3], ind[4], ind[5], ind[6], ind[7], ind[8], ind[9], 0x00,
        target.index, num
    )
    windower.packets.inject_outgoing(0x36, menu_item)
    return true, inv_total
end

local function Trade_Run(wanted, label, auto_enable)
    if trade_running then
        Say('A trade is already running. //domo trade stop cancels it.')
        return false
    end
    if not trade_enabled then
        if auto_enable and Cleanup_In_City() then
            trade_enabled = true
        else
            Say('Trade is OFF. Turn Trade ON first (it only works in a city or Mog Garden).')
            return false
        end
    end
    if not wanted or #wanted == 0 then
        Say('Nothing to trade.')
        return false
    end
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Trade_Valid_Target(npc) then
        Say('No valid NPC target or too far away (must be within 6 yalms).')
        return false
    end

    -- Check if we have at least 1 matching item before starting
    local _, initial_total = Trade_Inject_Round(npc, {})
    -- Do a dry check without injecting by inspecting Trade_Inject_Round on a dry copy or checking inventory
    local has_any = false
    for _, want in ipairs(wanted) do
        if Has_Item_Named(want.name) then
            has_any = true
            break
        end
    end
    if not has_any then
        Say('None of those items are in your inventory' .. (label and (' (' .. label .. ')') or '') .. '.')
        return false
    end

    trade_running = true
    trade_abort = false
    Say('Trading ' .. (label or 'items') .. ' to ' .. tostring(npc.name) .. ' ...')

    coroutine.schedule(function()
        local rounds, stalled, last_total = 0, 0, nil
        while not trade_abort do
            local t = windower.ffxi.get_mob_by_target('t')
            if not Trade_Valid_Target(t) or t.id ~= npc.id then
                Say('Target changed or moved out of range. Stopping trade.')
                break
            end
            local me = windower.ffxi.get_mob_by_target('me')
            if not me or me.status ~= 0 then
                coroutine.sleep(0.5)
            else
                local sent, before_total = Trade_Inject_Round(t, wanted)
                if not sent or before_total <= 0 then
                    Say('Trade complete.')
                    break
                end
                if last_total and before_total >= last_total then
                    stalled = stalled + 1
                    if stalled >= 3 then
                        Say('NPC did not accept the items. Stopping trade.')
                        break
                    end
                else
                    stalled = 0
                end
                last_total = before_total
                rounds = rounds + 1
                if rounds > TRADE_MAX_ROUNDS then
                    Say('Too many trade rounds. Stopping.')
                    break
                end
                trade_text_skip_until = os.time() + 10
                coroutine.sleep(TRADE_WAIT)
            end
        end
        trade_running = false
        trade_abort = false
    end, 0)
    return true
end

windower.register_event('incoming text', function(original, modified, mode)
    if os.time() > trade_text_skip_until then
        return
    end
    if mode == 150 or mode == 151 then
        modified = modified:gsub(string.char(0x7F, 0x31), '')
    end
    return modified
end)

function Cleanup_Trade_Stop()
    if trade_running then
        trade_abort = true
        Say('Trade stopping.')
    else
        Say('No trade is running.')
    end
end

function Cleanup_Trade_Go()
    return Trade_Run(trade_queue, 'queue', false)
end

function Cleanup_Trade_Target()
    return Cleanup_Trade_Go()
end

-- One button for Trade Go / Trade Stop (UI): stops when a trade is running, else starts.
function Cleanup_Trade_Running()
    return trade_running and true or false
end

function Cleanup_Trade_Toggle()
    if trade_running then
        return Cleanup_Trade_Stop()
    end
    return Cleanup_Trade_Go()
end

function Cleanup_Trade_List(names, label)
    local wanted = {}
    for _, n in ipairs(names or {}) do
        wanted[#wanted + 1] = { name = n, all = true }
    end
    return Trade_Run(wanted, label, true)
end

function Cleanup_Trade_Stacks(name_set, label)
    local wanted = {}
    for n in pairs(name_set or {}) do
        wanted[#wanted + 1] = { name = n, all = true }
    end
    return Trade_Run(wanted, label, true)
end

function Cleanup_Trade_All_Item(item_name)
    return Trade_Run({ { name = item_name, all = true } }, item_name, true)
end

local function Trade_One(item_name)
    return Trade_Run({ { name = item_name, all = false } }, item_name, true)
end

function Cleanup_Trade_Ephemeral()
    local wanted = {}
    for _, name in ipairs(EPHEMERAL_ITEMS) do
        wanted[#wanted + 1] = { name = name, all = true }
    end
    return Trade_Run(wanted, 'Crystals & Clusters', true)
end

function Cleanup_Trade_Shami()
    local wanted = {}
    for _, name in ipairs(SHAMI_SEALS) do
        wanted[#wanted + 1] = { name = name, all = true }
    end
    return Trade_Run(wanted, 'Shami Seals & Crests', true)
end

function Cleanup_Trade_Saved_NPC()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not npc or not npc.name then
        Say('Target Ephemeral Moogle, Shami, or Monisette first.')
        return false
    end
    local n = Lower(npc.name)
    if n:find('ephemeral', 1, true) then
        return Cleanup_Trade_Ephemeral()
    elseif n:find('shami', 1, true) then
        return Cleanup_Trade_Shami()
    elseif n:find('monisette', 1, true) then
        local t1 = {
            { name = "Rem's Tale Ch.1", all = true },
            { name = "Rem's Tale Ch.2", all = true },
            { name = "Rem's Tale Ch.3", all = true },
            { name = "Rem's Tale Ch.4", all = true },
            { name = "Rem's Tale Ch.5", all = true },
        }
        local t2 = {
            { name = "Rem's Tale Ch.6", all = true },
            { name = "Rem's Tale Ch.7", all = true },
            { name = "Rem's Tale Ch.8", all = true },
            { name = "Rem's Tale Ch.9", all = true },
            { name = "Rem's Tale Ch.10", all = true },
        }
        Say("Trading Rem's Tales 1-5...")
        Trade_Run(t1, "Rem's Tales 1-5", true)
        coroutine.schedule(function()
            while trade_running do
                coroutine.sleep(0.5)
            end
            Say("Trading Rem's Tales 6-10...")
            Trade_Run(t2, "Rem's Tales 6-10", true)
        end, 2.5)
        return true
    end
    Say('Unsupported NPC: ' .. tostring(npc.name))
    return false
end


         
-- TRASH LOGIC
--
-- MANUAL DROP:
--   Scans immediately when the UI button is clicked.
--   Processes only items captured in that initial snapshot.
--   Independent of Auto-Trash.
--   Takes priority over an automatic cleanup job.
--
-- AUTO-TRASH:
--   First scan is five minutes after enabling.
--   Further scans occur five minutes after each automatic job finishes
--   (or five minutes after an empty scan).
--   If busy, fighting, or another job is running, the scan waits.
--   Empty scans are silent.
--
-- DROP SAFETY:
--   One stack at a time, fresh inventory index, verified quantity change.
--   No keyboard simulation.
         

local DROP_GAP = 1.2
local DROP_VERIFY_TIMEOUT = 3.0
local MAX_DROP_ATTEMPTS = 3

-- Auto-Trash uses real-world time, not os.clock().
local AUTO_TRASH_INTERVAL = 300

local last_drop_try = 0
local next_auto_trash_scan = nil

local drop_job = nil
local drop_pending = nil

local function Stop_Drop_Job(message)
    drop_job = nil
    drop_pending = nil

    if message then Say(message) end
end

local function Build_Drop_Snapshot()
    local hits = Find_Inventory_Matches(Effective_Trash_Set())

    local snapshot = {
        ids = {},
        remaining = {},
        names = {},
        dropped = 0,
        stacks = #hits,
    }

    for _, it in ipairs(hits) do
        if snapshot.remaining[it.id] == nil then
            snapshot.ids[#snapshot.ids + 1] = it.id
            snapshot.remaining[it.id] = 0
            snapshot.names[it.id] = it.name
        end

        snapshot.remaining[it.id] =
            snapshot.remaining[it.id] + (it.count or 1)
    end

    return snapshot
end

local function Drop_Stack(it)
    if not it or not it.index or not it.id then return false end

    local ok, err = pcall(function()
        packets.inject(packets.new('outgoing', 0x028, {
            ['Count'] = it.count or 1,
            ['Bag'] = 0,
            ['Inventory Index'] = it.index,
        }))
    end)

    if not ok then
        if drop_job and drop_job.manual then
            Say('Drop packet error: ' .. tostring(err))
        end
        return false
    end

    return true
end

local function Start_Drop_Job(manual)
    if drop_job then
        if manual and not drop_job.manual then
            -- A manual request always takes priority over an auto job.
            Stop_Drop_Job()
        else
            if manual then Say('A manual trash drop is already running.') end
            return false
        end
    end

    -- The inventory snapshot is taken exactly once for this job.
    local snapshot = Build_Drop_Snapshot()

    if #snapshot.ids == 0 then
        if manual then Say('No trash items in inventory.') end
        return false
    end

    drop_job = {
        manual = manual and true or false,
        ids = snapshot.ids,
        remaining = snapshot.remaining,
        names = snapshot.names,
        dropped = 0,
        attempts = {},
        stacks = snapshot.stacks,
    }

    drop_pending = nil

    if manual then
        Say('Drop Trash: found ' .. snapshot.stacks .. ' matching stack(s).')
    end

    return true
end

local function Find_Next_Snapshot_Item()
    if not drop_job then return nil end

    for _, id in ipairs(drop_job.ids) do
        local remaining = drop_job.remaining[id] or 0

        if remaining > 0 then
            local name = drop_job.names[id]
            local hits = Find_Inventory_Matches({
                [Lower(name)] = true,
            })

            for _, it in ipairs(hits) do
                if it.id == id then
                    if (it.count or 1) <= remaining then
                        return it
                    end

                    -- A stack has grown since the snapshot. Do not risk
                    -- dropping items that were acquired after the scan.
                    return nil, id
                end
            end

            -- The captured item no longer exists in inventory.
            drop_job.remaining[id] = 0
        end
    end

    return nil
end

local function Begin_Drop(it)
    if not drop_job or not Idle_And_Free() then return false end

    -- Refresh the inventory index immediately before sending the packet.
    local fresh = nil

    for _, h in ipairs(Find_Inventory_Matches({
        [Lower(it.name)] = true,
    })) do
        if h.id == it.id then
            fresh = h
            break
        end
    end

    if not fresh then return false end

    local remaining = drop_job.remaining[fresh.id] or 0
    if remaining <= 0 or (fresh.count or 1) > remaining then
        return false
    end

    local before = Inventory_Count_By_Id(fresh.id)
    if before <= 0 then return false end

    local attempts = (drop_job.attempts[fresh.id] or 0) + 1
    drop_job.attempts[fresh.id] = attempts

    -- Apply the packet spacing even if packet injection itself errors.
    last_drop_try = os.clock()

    if not Drop_Stack(fresh) then
        if attempts >= MAX_DROP_ATTEMPTS then
            if drop_job.manual then
                Stop_Drop_Job('Drop failed for ' .. fresh.name .. '. Stopping.')
            else
                drop_job.remaining[fresh.id] = 0
            end
        end
        return false
    end

    drop_pending = {
        id = fresh.id,
        name = fresh.name,
        before = before,
        started = os.clock(),
        attempts = attempts,
    }

    return true
end

local function Process_Drop_Job()
    if not drop_job then return false end
    if not Idle_And_Free() then return false end

           
    -- VERIFY THE PREVIOUS DROP
           

    if drop_pending then
        local pending = drop_pending
        local current = Inventory_Count_By_Id(pending.id)

        if current < pending.before then
            local removed = pending.before - current

            drop_job.remaining[pending.id] = math.max(
                0,
                (drop_job.remaining[pending.id] or 0) - removed
            )

            drop_job.dropped = drop_job.dropped + 1
            drop_job.attempts[pending.id] = 0
            drop_pending = nil
            last_drop_try = os.clock()
            return true
        end

        if os.clock() - pending.started < DROP_VERIFY_TIMEOUT then
            return false
        end

        -- The packet did not produce a verified inventory change.
        if pending.attempts >= MAX_DROP_ATTEMPTS then
            if drop_job.manual then
                Stop_Drop_Job(
                    'Drop failed for ' .. pending.name .. '. Stopping operation.'
                )
            else
                -- Auto-Trash silently abandons this item after bounded attempts.
                drop_job.remaining[pending.id] = 0
                drop_pending = nil
            end
            return false
        end

        drop_pending = nil

        if os.clock() - last_drop_try >= DROP_GAP then
            local fresh = nil

            for _, h in ipairs(Find_Inventory_Matches(Effective_Trash_Set())) do
                if h.id == pending.id then
                    fresh = h
                    break
                end
            end

            if fresh then
                Begin_Drop(fresh)
            else
                drop_job.remaining[pending.id] = 0
            end
        end

        return false
    end

           
    -- WAIT BETWEEN DROP PACKETS
           

    if os.clock() - last_drop_try < DROP_GAP then
        return false
    end

           
    -- FIND THE NEXT ITEM FROM THE ORIGINAL SNAPSHOT
           

    local next_item, changed_id = Find_Next_Snapshot_Item()

    if changed_id then
        if drop_job.manual then
            Stop_Drop_Job(
                'Inventory changed for ' ..
                tostring(drop_job.names[changed_id]) ..
                '. Stopping operation.'
            )
        else
            -- Do not risk dropping a changed/new stack.
            drop_job.remaining[changed_id] = 0
        end
        return false
    end

           
    -- FINISHED
           

    if not next_item then
        local count = drop_job.dropped
        local manual = drop_job.manual

        drop_job = nil
        drop_pending = nil

        if manual then
            Say('Drop Trash complete. ' .. count .. ' stack(s) dropped.')
        elseif auto_trash_enabled then
            -- Begin a fresh five-minute interval after auto cleanup ends.
            next_auto_trash_scan = os.time() + AUTO_TRASH_INTERVAL
        end

        return true
    end

    Begin_Drop(next_item)
    return true
end

         
-- MANUAL DROP TRASH
         

function Cleanup_Drop_All_Trash()
    if not Start_Drop_Job(true) then
        return false
    end

    -- Start immediately when safe; otherwise the regular tick resumes it.
    Process_Drop_Job()
    return true
end

         
-- AUTO-TRASH DROP PROCESSOR
-- Compatibility function for existing callers.
-- It never starts an unscheduled inventory scan.
         

function Cleanup_Drop_Trash_Once()
    if not auto_trash_enabled then return false end
    if not drop_job or drop_job.manual then return false end

    return Process_Drop_Job()
end


         


-- CHEST LOGIC (Abyssea)
-- Uses the older working /target + Forbidden Key workflow.
-- Model IDs (0x00E Model1): 965 Blue, 968 Red, 969 Gold, 970 Giant Gold.
-- Auto-open only enabled models. Manual Enter overrides colour settings.

local CHEST_GAP = 2.5
local CHEST_FORGET = 90
local CHEST_OPEN_RANGE = 4
local CHEST_KEY_ATTEMPTS = 3
local CHEST_KEY_DELAY = 0.4

local last_chest_try = 0
local chest_tried = {}
local chest_opening = false
local chest_model_by_id = {}
local last_target_chest_id = nil

abyssea_chests_opened = abyssea_chests_opened or 0

local function S()
    return settings
end

local function Normalize_Chest_Key(key)
    local s = S()
    if not s or not key then return nil end

    local v = s[key]
    if type(v) == 'string' then
        s[key] = (v == 'on')
        s[key .. '_ignore'] = (v == 'ignore')
    end

    return key
end

function Cleanup_Chest_State(key)
    local s = S()
    if not s or not key then return 'on' end

    Normalize_Chest_Key(key)

    if s[key .. '_ignore'] then return 'ignore' end
    if s[key] == false then return 'off' end

    return 'on'
end

local function Chest_On(key, default_on)
    local s = S()
    if not s then return default_on end

    Normalize_Chest_Key(key)

    if s[key .. '_ignore'] then return false end

    local v = s[key]
    if v == nil then return default_on end

    return v and true or false
end

function Cleanup_Chest_Label(key, name)
    local st = Cleanup_Chest_State(key)
    local label = tostring(name or key or '')

    if st == 'ignore' then
        return label .. ': IGN'
    elseif st == 'off' then
        return label .. ': OFF'
    end

    return label .. ': ON'
end

function Cleanup_Chest_Blue()       return Chest_On('chest_blue', true) end
function Cleanup_Chest_Red()        return Chest_On('chest_red', true) end
function Cleanup_Chest_Gold()       return Chest_On('chest_gold', true) end
function Cleanup_Chest_Giant()      return Chest_On('chest_gold_giant', true) end
function Cleanup_Chest_White()      return Chest_On('chest_white', true) end
function Cleanup_Chest_Temp()       return Chest_On('chest_temp', true) end
function Cleanup_Chest_Skip_Mimic() return Chest_On('chest_skip_mimic', false) end

local CHEST_THREE_STATE_KEYS = {
    chest_blue = true,
    chest_red = true,
    chest_gold = true,
    chest_gold_giant = true,
}

function Cleanup_Toggle_Chest(key)
    local s = S()
    if not s or not key then return false end

    Normalize_Chest_Key(key)

    if CHEST_THREE_STATE_KEYS[key] then
        local cur_state = Cleanup_Chest_State(key)
        local next_state = (cur_state == 'on') and 'off'
            or (cur_state == 'off') and 'ignore'
            or 'on'

        s[key] = (next_state == 'on')
        s[key .. '_ignore'] = (next_state == 'ignore')

        if Domo_Save_Player_Settings then
            Domo_Save_Player_Settings(true)
        end

        return next_state
    end

    local cur = s[key]
    if cur == nil then cur = true end

    s[key] = not (cur and true or false)

    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end

    return s[key]
end

function Cleanup_Chest_Count()
    return abyssea_chests_opened or 0
end

function Cleanup_Chest_Count_Reset()
    abyssea_chests_opened = 0
    return 0
end

local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.id then return false end

    local n = Lower(mob.name)

    return n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
        or n:find('casket', 1, true)
end

local CHEST_MODEL_KEY = {
    [965] = 'chest_blue',
    [968] = 'chest_red',
    [969] = 'chest_gold',
    [970] = 'chest_gold_giant',
}

local function Get_Chest_Model(mob)
    if not mob or not mob.id then return nil end

    if chest_model_by_id[mob.id] then
        return chest_model_by_id[mob.id]
    end

    if type(mob.model) == 'number' and mob.model > 0 then
        return mob.model
    end

    return nil
end

local function Chest_Model_Enabled(mob)
    local model = Get_Chest_Model(mob)
    if not model then return true end

    local key = CHEST_MODEL_KEY[model]
    if not key then return true end

    return Chest_On(key, true)
end

local function Mob_Dist(mob, me)
    if type(mob.distance) == 'number' and mob.distance >= 0 then
        return math.sqrt(mob.distance)
    end

    if not me or type(mob.x) ~= 'number' then return 999 end

    local dx = mob.x - me.x
    local dy = (mob.y or 0) - (me.y or 0)

    return math.sqrt(dx * dx + dy * dy)
end

local function Chest_Recently_Tried(id)
    local t = chest_tried[id]
    if not t then return false end

    return (os.clock() - t) < CHEST_FORGET
end

local function Find_Nearest_Chest(max_d)
    local player = windower.ffxi.get_player()
    if not player then return nil end

    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me then return nil end

    local skip_mimic = Cleanup_Chest_Skip_Mimic()
    local best, best_d = nil, max_d

    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob)
            and Chest_Model_Enabled(mob)
            and not Chest_Recently_Tried(mob.id)
            and not (skip_mimic and Lower(mob.name):find('mimic', 1, true)) then

            local d = Mob_Dist(mob, me)

            if d < best_d then
                best = mob
                best_d = d
            end
        end
    end

    return best
end

-- Use the normal Windower target command, as in the older working version.
local function Target_Mob(mob)
    if not mob or not mob.id then return false end

    windower.send_command('input /target ' .. tostring(mob.id))
    return true
end

-- Key the currently targeted chest up to three times.
-- The target is checked before every attempt; never key another target.
local function Fire_Key(id)
    if not id or chest_opening then return false end

    if not Has_Item_Named('Forbidden Key') then
        return false
    end

    chest_opening = true
    chest_tried[id] = os.clock()
    last_chest_try = os.clock()
    last_target_chest_id = id

    abyssea_chests_opened = (abyssea_chests_opened or 0) + 1

    local function Attempt_Key(attempt)
        local target = windower.ffxi.get_mob_by_target('t')

        if not target or target.id ~= id then
            chest_opening = false
            return
        end

        if not In_Chest_Zone() or not Has_Item_Named('Forbidden Key') then
            chest_opening = false
            return
        end

        windower.send_command('input /item "Forbidden Key" <t>')
        isBusy = math.max(isBusy or 0, 1)

        if attempt < CHEST_KEY_ATTEMPTS then
            coroutine.schedule(function()
                Attempt_Key(attempt + 1)
            end, CHEST_KEY_DELAY)
        else
            chest_opening = false
        end
    end

    Attempt_Key(1)
    return true
end

-- Manually open the current target. force=true ignores colour settings.
function Cleanup_Open_Target_Chest(force)
    local target = windower.ffxi.get_mob_by_target('t')

    if not target or not Is_Chest_Mob(target) then
        if not force then Say('Target a Sturdy Pyxis first.') end
        return false
    end

    if not force and not Chest_Model_Enabled(target) then
        return false
    end

    if chest_opening then return false end

    if not Has_Item_Named('Forbidden Key') then
        Say('No Forbidden Key in inventory.')
        return false
    end

    return Fire_Key(target.id)
end

-- Automatically target the nearest enabled pyxis and use the key.
function Cleanup_Open_Nearby_Chest()
    if not cleanup_enabled or chest_opening then return false end
    if os.clock() - last_chest_try < CHEST_GAP then return false end
    if not In_Chest_Zone() or not Idle_And_Free() then return false end
    if not Has_Item_Named('Forbidden Key') then return false end

    local best = Find_Nearest_Chest(CHEST_OPEN_RANGE)
    if not best then return false end

    -- Mark it before targeting so another tick cannot select it again.
    chest_tried[best.id] = os.clock()
    last_target_chest_id = best.id
    chest_opening = true

    Target_Mob(best)

    coroutine.schedule(function()
        local target = windower.ffxi.get_mob_by_target('t')

        if target and target.id == best.id then
            -- Release the selection lock; Fire_Key takes over the lock.
            chest_opening = false
            Fire_Key(best.id)
        else
            chest_opening = false
        end
    end, 0.3)

    return true
end

-- Sel-style: target an enabled pyxis and Domo opens it.
function Cleanup_On_Target_Change()
    if not cleanup_enabled or chest_opening then return false end
    if not In_Chest_Zone() then return false end
    if os.clock() - last_chest_try < CHEST_GAP then return false end

    local target = windower.ffxi.get_mob_by_target('t')

    if not target or not Is_Chest_Mob(target) then
        last_target_chest_id = nil
        return false
    end

    if target.id == last_target_chest_id then return false end

    if Chest_Recently_Tried(target.id) then
        last_target_chest_id = target.id
        return false
    end

    last_target_chest_id = target.id

    if not Chest_Model_Enabled(target) then return false end
    if not Has_Item_Named('Forbidden Key') then return false end

    local player = windower.ffxi.get_player()
    local me = player and windower.ffxi.get_mob_by_id(player.id)

    if Mob_Dist(target, me) > CHEST_OPEN_RANGE then return false end
    if not Idle_And_Free() then return false end

    return Fire_Key(target.id)
end


-- TOGGLES & TICK
         

function Cleanup_Toggle_Enabled()
    cleanup_enabled = not cleanup_enabled
    if settings then
        settings.cleanup_enabled = cleanup_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    Say(cleanup_enabled and 'Chests: ON' or 'Chests: OFF')
    return cleanup_enabled
end

function Cleanup_Toggle_Auto_Trash()
    auto_trash_enabled = not auto_trash_enabled

    if settings then
        settings.auto_trash_enabled = auto_trash_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end

    if not auto_trash_enabled then
        next_auto_trash_scan = nil
        if drop_job and not drop_job.manual then
            Stop_Drop_Job()
        end
        Say('Auto-Trash OFF.')
    else
        next_auto_trash_scan = os.time() + AUTO_TRASH_INTERVAL
        Say('Auto-Trash ON. Inventory cleanup every 5 minutes.')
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
    Say('Trade ON. Target an NPC, then use Trade Go (queue) or //domo trade all "Item".')
    return true
end

function Cleanup_Trade_Enforce_Area(zone_id)
    if not trade_enabled then
        return
    end

    local in_city

    if zone_id then
        in_city = CITY_ZONES[zone_id] == true
    else
        in_city = Cleanup_In_City()
    end

    if trade_enabled and not in_city then
        trade_enabled = false
        Say('Not in a safe area. Trade disabled.')
    end
end

function Cleanup_Tick()
    Cleanup_Trade_Enforce_Area()

    if cleanup_enabled then
        Cleanup_Open_Nearby_Chest()
        pcall(Cleanup_On_Target_Change)
    end

    -- Process any existing job first.
    -- Manual jobs continue even if Auto-Trash is turned OFF.
    if drop_job then
        Process_Drop_Job()
    end

    -- Auto-Trash only takes a snapshot when the timer is due AND the
    -- character is idle and free. If busy, fighting, or another job is
    -- running, the due scan waits rather than snapshotting too early.
    if auto_trash_enabled
        and next_auto_trash_scan
        and os.time() >= next_auto_trash_scan
        and not drop_job
        and Idle_And_Free() then

        local started = Start_Drop_Job(false)

        if started then
            Process_Drop_Job()
        else
            -- No matching trash: remain silent and wait another five minutes.
            next_auto_trash_scan = os.time() + AUTO_TRASH_INTERVAL
        end
    end
end


         
-- COMMANDS
-- //domo trash
-- //domo sell
-- //domo trade
         

local function Cleanup_Parse_Item_Name(args, start_i)
    start_i = start_i or 1

    local parts = {}

    for i = start_i, #(args or {}) do
        parts[#parts + 1] = args[i]
    end

    local name = table.concat(parts, ' ')
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''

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
    local sub = Lower((args or {})[1] or '')

    if cmd == 'trash' then
        local name = Cleanup_Parse_Item_Name(args, 2)

        if sub == 'add' then
            if name == '' then
                print('//domo trash add "Item Name"')
            else
                Cleanup_Trash_Add(name)
            end

        elseif sub == 'remove' or sub == 'rem' then
            if name == '' then
                print('//domo trash remove "Item Name"')
            else
                Cleanup_Trash_Remove(name)
            end

        elseif sub == 'list' then
            Cleanup_Trash_List()

        elseif sub == 'drop' then
            Cleanup_Drop_All_Trash()

        else
            print('//domo trash add|remove|list|drop "Item Name"')
        end

        return true

    elseif cmd == 'sell' then
        local name = Cleanup_Parse_Item_Name(args, 2)

        if sub == 'add' then
            if name == '' then
                print('//domo sell add "Item Name"')
            else
                Cleanup_Sell_Add(name)
            end

        elseif sub == 'remove' or sub == 'rem' then
            if name == '' then
                print('//domo sell remove "Item Name"')
            else
                Cleanup_Sell_Remove(name)
            end

        elseif sub == 'list' then
            Cleanup_Sell_List()

        elseif sub == 'queue' or sub == '' then
            Say('Use the Sell (queue) button in the Cleanup tab.')

        else
            Cleanup_Sell_Add(Cleanup_Parse_Item_Name(args, 1))
        end

        return true

    elseif cmd == 'trade' then
        if sub == 'moogle' or sub == 'ephemeral' or sub == 'crystals' then
            Cleanup_Trade_Ephemeral()
            return true
        elseif sub == 'shami' or sub == 'seals' then
            Cleanup_Trade_Shami()
            return true
        elseif sub == 'all' then
            local name = Cleanup_Parse_Item_Name(args, 2)

            if name == '' then
                print('//domo trade all "Item Name"')
                return true
            end

            Cleanup_Trade_All_Item(name)

        elseif sub == 'add' then
            local name = Cleanup_Parse_Item_Name(args, 2)

            if name == '' then
                print('//domo trade add "Item Name"')
            else
                Cleanup_Trade_Add(name, false)
            end

        elseif sub == 'remove' or sub == 'rem' then
            local name = Cleanup_Parse_Item_Name(args, 2)

            if name == '' then
                print('//domo trade remove "Item Name"')
            else
                Cleanup_Trade_Remove(name)
            end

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
            local name = Cleanup_Parse_Item_Name(args, 1)
            if name ~= '' then
                Trade_One(name)
            else
                Cleanup_Trade_Go()
            end
        end

        return true

    elseif cmd == 'mimic' then
        local on = Cleanup_Toggle_Chest('chest_skip_mimic')
        Say('Skip mimics: ' .. (on and 'ON' or 'OFF'))
        return true

    elseif cmd == 'cleanup' then
        Say('Cleanup is UI-only. Use the Cleanup tab buttons.')
        return true
    end

    return false
end


         
-- EVENTS
         

windower.register_event('load', function()
    Cleanup_Reload_Lists()

    -- Restore toggles from saved settings (working build behavior).
    cleanup_enabled = false
    auto_trash_enabled = false
    drop_crystals_enabled = false
    trade_enabled = false
    if settings then
        if settings.cleanup_enabled ~= nil then
            cleanup_enabled = settings.cleanup_enabled and true or false
        end
        if settings.auto_trash_enabled ~= nil then
            auto_trash_enabled = settings.auto_trash_enabled and true or false
        end
        if settings.drop_crystals_enabled ~= nil then
            drop_crystals_enabled = settings.drop_crystals_enabled and true or false
        end
    end

    drop_job = nil
    drop_pending = nil
    last_drop_try = 0
    next_auto_trash_scan = auto_trash_enabled
        and (os.time() + AUTO_TRASH_INTERVAL)
        or nil

    chest_tried = {}
    last_chest_try = 0
    chest_opening = false
    abyssea_chests_opened = 0
    last_target_chest_id = nil
    chest_model_by_id = {}
end)

windower.register_event('zone change', function(new_id)
    chest_tried = {}
    last_chest_try = 0
    chest_opening = false
    abyssea_chests_opened = 0
    chest_model_by_id = {}
    last_target_chest_id = nil

    -- Never carry an inventory snapshot into another zone.
    drop_job = nil
    drop_pending = nil

    -- If Auto-Trash remains enabled, begin a fresh five-minute interval
    -- after zoning rather than immediately scanning the new zone.
    next_auto_trash_scan = auto_trash_enabled
        and (os.time() + AUTO_TRASH_INTERVAL)
        or nil

    Cleanup_Trade_Enforce_Area(new_id)
end)

-- Also load list files when this module is loaded into an active session.
pcall(Cleanup_Reload_Lists)

-- Cache pyxis model from NPC Update (0x00E). Models: 965 Blue, 968 Red, 969 Gold, 970 Giant.
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x00E or not data then return end
    local mid, model
    local ok, p = pcall(packets.parse, 'incoming', data)
    if ok and p then
        mid = p['NPC'] or p['Actor'] or p['ID']
        model = p['Model'] or p['Model ID'] or p['Model1']
    end
    if (not mid or not model) and type(data) == 'string' and #data >= 0x34 then
        mid = mid or (data:byte(5) + data:byte(6) * 256 + data:byte(7) * 65536 + data:byte(8) * 16777216)
        model = model or (data:byte(0x33) + data:byte(0x34) * 256)
    end
    if mid and model and model >= 965 and model <= 970 then
        chest_model_by_id[mid] = model
    end
end)

-- Player Enter/examine on a pyxis: open even if that colour toggle is OFF.
windower.register_event('outgoing chunk', function(id, data)
    if id ~= 0x01A or not data then return end
    local ok, action = pcall(packets.parse, 'outgoing', data)
    if not ok or not action then return end
    local cat = action.Category or action['Category']
    if cat ~= 0 and cat ~= 0x00 then return end
    local tid = action.Target or action['Target']
    if not tid then return end
    local mob = windower.ffxi.get_mob_by_id(tid)
    if not mob or not Is_Chest_Mob(mob) then return end
    if not In_Chest_Zone() then return end
    if not Has_Item_Named('Forbidden Key') then return end
    coroutine.schedule(function()
        Cleanup_Open_Target_Chest(true)
    end, 0.15)
end)
