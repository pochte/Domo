
----------------------------------------------------------------------
-- DOMO CLEANUP SYSTEM
--
-- Sections:
--   CLEANUP CORE
--   SELL LOGIC
--   TRADE LOGIC
--   TRASH LOGIC
--   CHEST LOGIC
--   TOGGLES & TICK
--   COMMANDS & EVENTS
--
-- Session-only switches always OFF on load.
----------------------------------------------------------------------


----------------------------------------------------------------------
-- CLEANUP CORE
-- Shared variables, item lists, inventory helpers and zone checks.
----------------------------------------------------------------------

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

local packets = require('packets')

local function S()
    return settings
end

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
    if not info or not info.logged_in or info.mog_house or info.chat_open then
        return false
    end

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


----------------------------------------------------------------------
-- ITEM LIST FILES
----------------------------------------------------------------------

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

    for _, n in ipairs(trash_list) do
        Say('  ' .. n)
    end
end

function Cleanup_Sell_List()
    Say('Sell list (' .. #sell_list .. '):')

    for _, n in ipairs(sell_list) do
        Say('  ' .. n)
    end
end


----------------------------------------------------------------------
-- ZONE RESTRICTIONS
----------------------------------------------------------------------

local CHEST_ZONES = {
    [15] = true, [45] = true, [132] = true,
    [215] = true, [216] = true, [217] = true,
    [218] = true, [253] = true, [254] = true,
    [288] = true, [289] = true, [291] = true,
}

local CITY_ZONES = {
    [230] = true, [231] = true, [232] = true,
    [234] = true, [235] = true, [236] = true,
    [237] = true, [238] = true, [239] = true,
    [240] = true, [241] = true, [242] = true,
    [243] = true, [244] = true, [245] = true,
    [246] = true, [247] = true, [248] = true,
    [249] = true, [250] = true, [252] = true,
    [26] = true,
    [48] = true, [50] = true, [53] = true,
    [256] = true, [257] = true,
}

local function In_Chest_Zone()
    local z = Zone_Id()
    return z ~= nil and CHEST_ZONES[z] == true
end

local function Cleanup_In_City()
    local z = Zone_Id()
    return z ~= nil and CITY_ZONES[z] == true
end


----------------------------------------------------------------------
-- TRASH SET HELPER
-- Defined before Sell Logic because Sell Trash uses it.
----------------------------------------------------------------------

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


----------------------------------------------------------------------
-- SELL LOGIC
-- NPC shop detection, sell queue and selling packets.
--
-- Existing working sell packet implementation preserved.
----------------------------------------------------------------------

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

local function sell_all_items()
    local num = 0

    for index = 1, 80 do
        local item = windower.ffxi.get_items(0, index)

        if item and sales_que[item.id] and item.status == 0 then
            windower.packets.inject_outgoing(
                0x084,
                string.char(
                    0x084, 0x06, 0, 0,
                    item.count, 0, 0, 0,
                    item.id % 256,
                    math.floor(item.id / 256) % 256,
                    index, 0
                )
            )

            windower.packets.inject_outgoing(
                0x085,
                string.char(0x085, 0x04, 0, 0, 1, 0, 0, 0)
            )

            num = num + item.count
        end
    end

    sales_que = {}

    if num > 0 then
        Say('Selling ' .. num .. ' items.')
    end
end

windower.register_event('incoming chunk', function(id, data)
    if id == 0x03C and next(sales_que) then
        sell_all_items()
    end
end)


----------------------------------------------------------------------
-- TRADE LOGIC
--
-- TEMPORARILY MANUAL-ONLY.
--
-- The previous runner used repeated Enter key presses.
-- That implementation could hijack keyboard input and break macros.
--
-- No Enter automation.
-- No /tradenpc automation.
-- No background trade coroutine.
-- No automatic retries.
--
-- Trade queue management is retained for the future rebuild.
----------------------------------------------------------------------

trade_queue = trade_queue or {}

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

        Say('Trade queue updated: ' .. entry.name ..
            (entry.all and ' (all stacks)' or ''))

        return
    end

    trade_queue[#trade_queue + 1] = {
        name = name,
        all = all_flag and true or false,
    }

    Say('Trade queue add: ' .. name ..
        (all_flag and ' (all stacks)' or ''))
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
        Say(string.format(
            '  %d. %s%s',
            i,
            entry.name,
            entry.all and ' [all]' or ''
        ))
    end
end

local function Trade_Failed()
    Say('Trade Failed, Please trade manually.')
    return false
end

function Cleanup_Trade_Stop()
    Say('No automated trade running.')
end

function Cleanup_Trade_Target()
    Trade_Failed()
end

function Cleanup_Trade_List(names, label)
    Trade_Failed()
end

function Cleanup_Trade_Stacks(name_set, label)
    Trade_Failed()
end

function Cleanup_Trade_All_Item(item_name)
    Trade_Failed()
end

function Cleanup_Trade_Go()
    Trade_Failed()
end


----------------------------------------------------------------------
-- TRASH LOGIC
--
-- MANUAL DROP:
--   Button press takes an inventory snapshot.
--   Only items present in that snapshot are eligible.
--   Drops one stack at a time.
--   Re-scans inventory before each packet.
--   Verifies inventory changes before continuing.
--
-- AUTO-TRASH:
--   Uses the same trash list and drop process.
--   Independently controlled by Auto-Trash toggle.
--
-- NO KEYBOARD INPUT.
----------------------------------------------------------------------

local DROP_GAP = 1.2
local DROP_VERIFY_TIMEOUT = 3.0
local MAX_DROP_ATTEMPTS = 3

local last_drop_try = 0

local drop_job = nil
local drop_pending = nil

local drop_failed = {}

-- Take a snapshot of the inventory when the operation starts.
-- Each item ID is recorded once, with its original total quantity.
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
    if not it or not it.index or not it.id then
        return false
    end

    local ok, err = pcall(function()
        packets.inject(packets.new('outgoing', 0x028, {
            ['Count'] = it.count or 1,
            ['Bag'] = 0,
            ['Inventory Index'] = it.index,
        }))
    end)

    if not ok then
        Say('Drop packet error: ' .. tostring(err))
        return false
    end

    return true
end

local function Stop_Drop_Job(message)
    drop_job = nil
    drop_pending = nil

    if message then
        Say(message)
    end
end

local function Start_Drop_Job(manual)
    if drop_job then
        Say('A trash drop is already running.')
        return false
    end

    local snapshot = Build_Drop_Snapshot()

    if #snapshot.ids == 0 then
        Say('No trash items in inventory.')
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
                    -- Never drop more than the original snapshot quantity.
                    -- If the inventory has changed unexpectedly, stop on this
                    -- item rather than dropping newly acquired quantities.
                    if (it.count or 1) <= remaining then
                        return it
                    end

                    return nil, 'Inventory changed for ' .. name
                end
            end

            -- Item is no longer present.
            -- It may have been removed manually or by another process.
            drop_job.remaining[id] = 0
        end
    end

    return nil
end

local function Begin_Drop(it)
    if not drop_job or not Idle_And_Free() then return false end

    -- Re-check the actual inventory index immediately before dropping.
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

    if not Drop_Stack(fresh) then
        if attempts >= MAX_DROP_ATTEMPTS then
            Stop_Drop_Job(
                'Drop failed for ' .. fresh.name .. '. Stopping.'
            )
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

    last_drop_try = os.clock()

    return true
end

local function Process_Drop_Job()
    if not drop_job then return false end

    if not Idle_And_Free() then return false end

    --------------------------------------------------------------
    -- VERIFY PREVIOUS DROP
    --------------------------------------------------------------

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

            drop_pending = nil
            last_drop_try = os.clock()

            return true
        end

        if os.clock() - pending.started < DROP_VERIFY_TIMEOUT then
            return false
        end

        -- No inventory change. Retry only this item, with a fresh scan.
        if pending.attempts >= MAX_DROP_ATTEMPTS then
            local name = pending.name
            local manual = drop_job.manual

            if manual then
                Stop_Drop_Job(
                    'Drop failed for ' .. name .. '. Stopping operation.'
                )
                return false
            end

            drop_failed[pending.id] = true
            drop_job.remaining[pending.id] = 0
            drop_pending = nil

            Say('Could not drop ' .. name .. '. Skipping it.')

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

    --------------------------------------------------------------
    -- WAIT BETWEEN DROP PACKETS
    --------------------------------------------------------------

    if os.clock() - last_drop_try < DROP_GAP then
        return false
    end

    --------------------------------------------------------------
    -- FIND NEXT ITEM FROM ORIGINAL SNAPSHOT
    --------------------------------------------------------------

    local next_item, problem = Find_Next_Snapshot_Item()

    if problem then
        if drop_job.manual then
            Stop_Drop_Job(problem .. '. Stopping operation.')
        else
            Say(problem .. '. Skipping item.')
            drop_job.remaining[next_item and next_item.id or -1] = 0
        end

        return false
    end

    if not next_item then
        local count = drop_job.dropped
        local manual = drop_job.manual

        drop_job = nil
        drop_pending = nil

        if manual then
            Say('Drop Trash complete. ' .. count .. ' stack(s) dropped.')
        end

        return true
    end

    Begin_Drop(next_item)

    return true
end

-- Called by Auto-Trash toggle.
function Cleanup_Drop_Trash_Once()
    if not auto_trash_enabled then return false end

    if not drop_job then
        Start_Drop_Job(false)
    end

    return Process_Drop_Job()
end

-- Called by the UI Drop Trash button.
-- Takes its inventory snapshot immediately.
-- Does NOT require Auto-Trash to be ON.
function Cleanup_Drop_All_Trash()
    if not Start_Drop_Job(true) then
        return false
    end

    Process_Drop_Job()

    return true
end


----------------------------------------------------------------------
-- CHEST LOGIC
-- Abyssea Pyxis and Escha chests using Forbidden Key.
----------------------------------------------------------------------

local CHEST_GAP = 2.5
local last_chest_try = 0
local chest_tries = {}
local MAX_CHEST_TRIES = 3
local last_nokey_msg = 0

local function Chest_On(key, default_on)
    local s = S()

    if not s then return default_on end

    local v = s[key]

    if v == nil then return default_on end

    return v and true or false
end

function Cleanup_Chest_Blue()
    return Chest_On('chest_blue', true)
end

function Cleanup_Chest_Red()
    return Chest_On('chest_red', true)
end

function Cleanup_Chest_Gold()
    return Chest_On('chest_gold', true)
end

function Cleanup_Chest_White()
    return Chest_On('chest_white', true)
end

function Cleanup_Chest_Temp()
    return Chest_On('chest_temp', true)
end

function Cleanup_Toggle_Chest(key)
    if not S() then return false end

    local cur = S()[key]

    if cur == nil then cur = true end

    S()[key] = not cur

    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end

    return S()[key]
end

local function Any_Chest_Enabled()
    return Cleanup_Chest_Blue()
        or Cleanup_Chest_Red()
        or Cleanup_Chest_Gold()
        or Cleanup_Chest_White()
        or Cleanup_Chest_Temp()
end

local function Chest_Color_Allowed(name)
    local n = Lower(name)

    if n:find('blue', 1, true) or n:find('azure', 1, true) then
        return Cleanup_Chest_Blue()
    end

    if n:find('red', 1, true) or n:find('ruby', 1, true) then
        return Cleanup_Chest_Red()
    end

    if n:find('gold', 1, true)
        or n:find('golden', 1, true)
        or n:find('amber', 1, true) then
        return Cleanup_Chest_Gold()
    end

    if n:find('white', 1, true)
        or n:find('pearl', 1, true)
        or n:find('ivory', 1, true) then
        return Cleanup_Chest_White()
    end

    if n:find('temp', 1, true)
        or n:find('temporary', 1, true) then
        return Cleanup_Chest_Temp()
    end

    if n:find('pyxis', 1, true) or n:find('chest', 1, true) then
        return Any_Chest_Enabled()
    end

    return false
end

local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.valid_target then
        return false
    end

    local n = Lower(mob.name)

    return n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
end

function Cleanup_Open_Nearby_Chest()
    if not Any_Chest_Enabled() then return false end
    if not In_Chest_Zone() then return false end

    if os.clock() - last_chest_try < CHEST_GAP then
        return false
    end

    if not Idle_And_Free() then return false end

    local player = windower.ffxi.get_player()

    if not player then return false end

    local me = windower.ffxi.get_mob_by_id(player.id)

    if not me or type(me.x) ~= 'number' then
        return false
    end

    local best, best_d = nil, 12

    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob)
            and Chest_Color_Allowed(mob.name)
            and type(mob.x) == 'number'
            and (chest_tries[mob.id] or 0) < MAX_CHEST_TRIES then

            local dx = mob.x - me.x
            local dy = mob.y - me.y
            local d = math.sqrt(dx * dx + dy * dy)

            if d < best_d then
                best = mob
                best_d = d
            end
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
-- TOGGLES & TICK
-- Session-only switches and automatic cleanup.
----------------------------------------------------------------------

function Cleanup_Toggle_Enabled()
    cleanup_enabled = not cleanup_enabled
    return cleanup_enabled
end

function Cleanup_Toggle_Auto_Trash()
    auto_trash_enabled = not auto_trash_enabled

    if auto_trash_enabled then
        -- Scan immediately when enabled.
        -- This starts an automatic drop job from the current inventory.
        if not drop_job then
            Start_Drop_Job(false)
        end

        if drop_job and not drop_job.manual then
            Process_Drop_Job()
        end

    else
        -- Turning Auto-Trash OFF cancels only an automatic job.
        -- A manually requested Drop Trash operation is allowed to finish.
        if drop_job and not drop_job.manual then
            Stop_Drop_Job()
        end
    end

    return auto_trash_enabled
end

function Cleanup_Toggle_Drop_Crystals()
    drop_crystals_enabled = not drop_crystals_enabled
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

    Say('Trade ON (manual trades only; automation disabled for safety).')

    return true
end

function Cleanup_Trade_Enforce_Area(zone_id)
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
    end

    -- Continue an existing manual or automatic drop job.
    if drop_job then
        Process_Drop_Job()

    -- Once the current automatic batch is finished, periodically
    -- scan again for newly acquired trash.
    elseif auto_trash_enabled then
        Start_Drop_Job(false)

        if drop_job then
            Process_Drop_Job()
        end
    end
end


----------------------------------------------------------------------
-- COMMANDS
-- //domo trash
-- //domo sell
-- //domo trade
----------------------------------------------------------------------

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

        if sub == 'all' then
            local name = Cleanup_Parse_Item_Name(args, 2)

            if name == '' then
                print('//domo trade all "Item Name"')
                return true
            end

            Cleanup_Trade_Add(name, true)
            Trade_Failed()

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

            Cleanup_Trade_Add(name, false)
            Trade_Failed()
        end

        return true

    elseif cmd == 'cleanup' then
        Say('Cleanup is UI-only. Use the Cleanup tab buttons.')
        return true
    end

    return false
end


----------------------------------------------------------------------
-- EVENTS
----------------------------------------------------------------------

windower.register_event('load', function()
    Cleanup_Reload_Lists()

    cleanup_enabled = false
    auto_trash_enabled = false
    drop_crystals_enabled = false
    trade_enabled = false

    drop_job = nil
    drop_pending = nil
    drop_failed = {}

    chest_tries = {}
    last_chest_try = 0
    last_drop_try = 0
end)

windower.register_event('zone change', function(new_id)
    chest_tries = {}

    -- Cancel pending drop work on zone change.
    drop_job = nil
    drop_pending = nil
    drop_failed = {}

    Cleanup_Trade_Enforce_Area(new_id)
end)

-- Reload lists if this file is loaded while Domo is already running.
pcall(Cleanup_Reload_Lists)
