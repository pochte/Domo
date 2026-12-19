                 --
-- CU_trade  -  NPC trade queue (Ivaar TradeNPC 0x36 logic)
-- //domo trade ...   Trade button group in the Cleanup tab.
                 --
local CU = CU
local Say, Lower = CU.Say, CU.Lower
local Has_Item_Named = CU.Has_Item_Named
local Parse_Item_Name = CU.Parse_Item_Name
local packets = require('packets')
trade_enabled = false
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
        in_city = CU.CITY_ZONES[zone_id] == true
    else
        in_city = Cleanup_In_City()
    end
    if trade_enabled and not in_city then
        trade_enabled = false
        Say('Not in a safe area. Trade disabled.')
    end
end
CU.on_tick[#CU.on_tick + 1] = function()
    Cleanup_Trade_Enforce_Area()
end
CU.commands.trade = function(args, sub)
    if sub == 'moogle' or sub == 'ephemeral' or sub == 'crystals' then
        Cleanup_Trade_Ephemeral()
        return true
    elseif sub == 'shami' or sub == 'seals' then
        Cleanup_Trade_Shami()
        return true
    elseif sub == 'all' then
        local name = Parse_Item_Name(args, 2)
        if name == '' then
            print('//domo trade all "Item Name"')
            return true
        end
        Cleanup_Trade_All_Item(name)
    elseif sub == 'add' then
        local name = Parse_Item_Name(args, 2)
        if name == '' then
            print('//domo trade add "Item Name"')
        else
            Cleanup_Trade_Add(name, false)
        end
    elseif sub == 'remove' or sub == 'rem' then
        local name = Parse_Item_Name(args, 2)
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
        local name = Parse_Item_Name(args, 1)
        if name ~= '' then
            Trade_One(name)
        else
            Cleanup_Trade_Go()
        end
    end
    return true
end
windower.register_event('load', function()
    trade_enabled = false
end)
windower.register_event('zone change', function(new_id)
    Cleanup_Trade_Enforce_Area(new_id)
end)


local TRADE_SAVED_NPCS_PATH = windower.addon_path .. 'data/TradeSavedNpcs.lua'
local trade_saved_npcs = {}
do
    if windower.file_exists and windower.file_exists(TRADE_SAVED_NPCS_PATH) then
        local ok, t = pcall(dofile, TRADE_SAVED_NPCS_PATH)
        if ok and type(t) == 'table' then trade_saved_npcs = t end
    end
end
function Cleanup_Trade_Remember_NPC()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not npc or not npc.name or not npc.is_npc then
        windower.add_to_chat(167, '[Domo] Target an NPC first, then click Remember NPC.')
        return false
    end
    local name = tostring(npc.name)
    for _, existing in ipairs(trade_saved_npcs) do
        if string.lower(existing) == string.lower(name) then
            windower.add_to_chat(2, '[Domo] Trade NPC already remembered: ' .. name)
            return true
        end
    end
    trade_saved_npcs[#trade_saved_npcs + 1] = name
    local f = io.open(TRADE_SAVED_NPCS_PATH, 'w')
    if f then
        f:write('-- NPCs remembered for Trade via UI Remember NPC button.\nreturn {\n')
        for _, n in ipairs(trade_saved_npcs) do
            f:write(string.format('    %q,\n', n))
        end
        f:write('}\n')
        f:close()
    end
    windower.add_to_chat(2, '[Domo] Remembered Trade NPC: ' .. name)
    return true
end
