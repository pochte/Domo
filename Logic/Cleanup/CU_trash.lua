                 --
-- CU_trash  -  trash list, manual drop, Auto-Trash
-- //domo trash ...   Trash / Auto-Trash / Drop Crystals buttons.
                 --
local CU = CU
local Say, Lower = CU.Say, CU.Lower
local Idle_And_Free = CU.Idle_And_Free
local Find_Inventory_Matches, Inventory_Count_By_Id = CU.Find_Inventory_Matches, CU.Inventory_Count_By_Id
local Load_List_File, Save_List_File = CU.Load_List_File, CU.Save_List_File
local Parse_Item_Name = CU.Parse_Item_Name
local packets = require('packets')
auto_trash_enabled = false
drop_crystals_enabled = false
local CRYSTAL_CLUSTER_ITEMS = {
    'Fire Crystal', 'Ice Crystal', 'Wind Crystal', 'Earth Crystal',
    'Lightning Crystal', 'Water Crystal', 'Light Crystal', 'Dark Crystal',
    'Fire Cluster', 'Ice Cluster', 'Wind Cluster', 'Earth Cluster',
    'Lightning Cluster', 'Water Cluster', 'Light Cluster', 'Dark Cluster',
}
local trash_list = {}
local trash_set = {}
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
function Cleanup_Trash_List()
    Say('Trash list (' .. #trash_list .. '):')
    for _, n in ipairs(trash_list) do Say('  ' .. n) end
end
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
CU.Effective_Trash_Set = Effective_Trash_Set
CU.on_reload[#CU.on_reload + 1] = function()
    Load_List_File('data/Trash.lua', trash_list, trash_set)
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
CU.on_tick[#CU.on_tick + 1] = function()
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
CU.commands.trash = function(args, sub)
    local name = Parse_Item_Name(args, 2)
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
end
windower.register_event('load', function()
    auto_trash_enabled = false
    drop_crystals_enabled = false
    if settings then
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
end)
windower.register_event('zone change', function(new_id)
    -- Never carry an inventory snapshot into another zone.
    drop_job = nil
    drop_pending = nil
    -- A fresh five-minute interval after zoning rather than scanning at once.
    next_auto_trash_scan = auto_trash_enabled
        and (os.time() + AUTO_TRASH_INTERVAL)
        or nil
end)
