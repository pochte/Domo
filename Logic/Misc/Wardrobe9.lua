local packets = require('packets')
local res = require('resources')

local W9 = {}

-- Adjust these strings to match the exact addon commands in your local Wardrobe9.lua
local W9_COMMANDS = {
    toggle_ui = 'w9',          -- e.g. 'w9' or 'w9 show'
    store     = 'w9 deposit',  -- e.g. your Validate Slips / deposit scan command
    retrieve  = 'w9 retrieve', -- e.g. your retrieve / RETR+FILL command
}

W9.SLIP_BAGS = {
    { key = 'safe1',   label = 'Safe 1',  bag_id = 1, need_mog = true  },
    { key = 'safe2',   label = 'Safe 2',  bag_id = 9, need_mog = true  },
    { key = 'storage', label = 'Storage', bag_id = 2, need_mog = true  },
    { key = 'locker',  label = 'Locker',  bag_id = 4, need_mog = true  },
    { key = 'satchel', label = 'Satchel', bag_id = 5, need_mog = false },
    { key = 'sack',    label = 'Sack',    bag_id = 6, need_mog = false },
    { key = 'case',    label = 'Case',    bag_id = 7, need_mog = false },
}

-- Default to Safe 1 (index 1). Persist settings.slip_bag_key in Domo if desired.
local state = {
    bag_index = 1,
    is_busy = false,
}

-- Build Storage Slip lookup table from Windower resources (Storage Slip 01 - 28+)
local SLIP_IDS = {}
do
    for id, item in pairs(res.items) do
        if item and item.en and item.en:match('^Storage Slip %d+$') then
            SLIP_IDS[id] = true
        end
    end
end

local function log_msg(msg, color)
    windower.add_to_chat(color or 123, 'Domo: ' .. msg)
end

local function is_addon_loaded(name)
    local info = windower.get_addon_info and windower.get_addon_info(name)
    return info ~= nil
end

local function ensure_w9_loaded()
    if not is_addon_loaded('wardrobe9') then
        windower.send_command('lua l wardrobe9')
        return false
    end
    return true
end

----------------------------------------------------------------------
-- Bag Selection Helpers
----------------------------------------------------------------------
function W9.get_slip_bag()
    return W9.SLIP_BAGS[state.bag_index] or W9.SLIP_BAGS[1]
end

function W9.get_slip_bag_label()
    return W9.get_slip_bag().label
end

function W9.set_slip_bag_by_key(key)
    for i, entry in ipairs(W9.SLIP_BAGS) do
        if entry.key == key then
            state.bag_index = i
            return entry
        end
    end
    return W9.get_slip_bag()
end

function W9.cycle_slip_bag()
    state.bag_index = (state.bag_index % #W9.SLIP_BAGS) + 1
    local bag = W9.get_slip_bag()
    log_msg('Slip Location set to ' .. bag.label, 207)
    return bag
end

----------------------------------------------------------------------
-- Nomad Moogle Detection, Beeline & Interaction
----------------------------------------------------------------------
local function find_nomad_moogle(max_yalms)
    local max_dist_sq = max_yalms and (max_yalms ^ 2) or nil
    local closest, closest_dist = nil, math.huge

    for _, npc in pairs(windower.ffxi.get_mob_array() or {}) do
        if npc and npc.is_npc and npc.name == 'Nomad Moogle' then
            if (not max_dist_sq or npc.distance <= max_dist_sq) and npc.distance < closest_dist then
                closest = npc
                closest_dist = npc.distance
            end
        end
    end

    return closest
end

local function interact_with_moogle(npc)
    if not npc then return false end
    packets.inject(packets.new('outgoing', 0x01A, {
        ['Target']       = npc.id,
        ['Target Index'] = npc.index,
        ['Category']     = 0,
        ['Param']        = 0,
        ['_unknown1']    = 0,
    }))
    return true
end

local function beeline_to_npc(target_npc, stop_yalms, timeout_sec)
    stop_yalms = stop_yalms or 5
    timeout_sec = timeout_sec or 10

    local stop_dist_sq = stop_yalms ^ 2
    local deadline = os.clock() + timeout_sec
    local last_dist = math.huge
    local stuck_ticks = 0

    while os.clock() < deadline do
        local me = windower.ffxi.get_mob_by_target('me')
        local npc = windower.ffxi.get_mob_by_id(target_npc.id)
        if not me or not npc then
            windower.ffxi.run(false)
            return false
        end

        if npc.distance <= stop_dist_sq then
            windower.ffxi.run(false)
            return true
        end

        windower.ffxi.run(npc.x - me.x, npc.y - me.y)

        if npc.distance >= last_dist - 0.1 then
            stuck_ticks = stuck_ticks + 1
            if stuck_ticks >= 10 then
                windower.ffxi.run(false)
                return false
            end
        else
            stuck_ticks = 0
            last_dist = npc.distance
        end

        coroutine.sleep(0.1)
    end

    windower.ffxi.run(false)
    return false
end

local function ensure_moogle_open(bag_id)
    local info = windower.ffxi.get_bag_info(bag_id)
    if info and info.enabled then
        return true
    end

    local npc = find_nomad_moogle(50)
    if not npc then
        log_msg('Your Moogle is in Another Castle.')
        return false
    end

    -- Straight beeline if out of interact range
    if npc.distance > 36 then
        local reached = beeline_to_npc(npc, 5, 10)
        if not reached then
            log_msg('Moogle out of range. Please move closer.')
        end
    end

    -- Retry interact up to 5 times before canceling
    for attempt = 1, 5 do
        local current = windower.ffxi.get_mob_by_id(npc.id)
        if current and current.distance <= 36 then
            interact_with_moogle(current)
            for _ = 1, 10 do
                coroutine.sleep(0.15)
                local updated = windower.ffxi.get_bag_info(bag_id)
                if updated and updated.enabled then
                    return true
                end
            end
        else
            log_msg(('Moogle out of range. Please move closer (%d/5)'):format(attempt))
            coroutine.sleep(1.5)
        end
    end

    log_msg('Could not reach Nomad Moogle. Command canceled.')
    return false
end

----------------------------------------------------------------------
-- Public Button Handlers
----------------------------------------------------------------------
function W9.open_ui()
    if ensure_w9_loaded() then
        windower.send_command(W9_COMMANDS.toggle_ui)
    end
end

function W9.store_items()
    if not ensure_w9_loaded() then
        coroutine.schedule(function()
            windower.send_command(W9_COMMANDS.store)
        end, 1.5)
        return
    end
    windower.send_command(W9_COMMANDS.store)
end

function W9.retrieve_items()
    if not ensure_w9_loaded() then
        coroutine.schedule(function()
            windower.send_command(W9_COMMANDS.retrieve)
        end, 1.5)
        return
    end
    windower.send_command(W9_COMMANDS.retrieve)
end

function W9.retrieve_slips()
    if state.is_busy then
        log_msg('Already retrieving slips, please wait.')
        return
    end

    state.is_busy = true
    coroutine.schedule(function()
        local ok, err = pcall(function()
            local bag = W9.get_slip_bag()
            local bag_info = windower.ffxi.get_bag_info(bag.bag_id)

            if bag.need_mog and not (bag_info and bag_info.enabled) then
                if not ensure_moogle_open(bag.bag_id) then
                    return
                end
            end

            local items = windower.ffxi.get_items(bag.bag_id)
            local inv_info = windower.ffxi.get_bag_info(0)
            if not items or not inv_info then
                log_msg('Could not read bag contents.')
                return
            end

            local free_slots = (inv_info.max or 80) - (inv_info.count or 0)
            local moved = 0

            for slot = 1, (items.max or 80) do
                local item = items[slot]
                if item and item.id and item.count and item.count > 0 and SLIP_IDS[item.id] then
                    if free_slots <= 0 then
                        log_msg(('Inventory full after pulling %d slip(s) from %s.'):format(moved, bag.label))
                        return
                    end

                    windower.ffxi.get_item(bag.bag_id, slot, item.count)
                    free_slots = free_slots - 1
                    moved = moved + 1
                    coroutine.sleep(0.25)
                end
            end

            if moved == 0 then
                log_msg(('No Storage Slips found in %s.'):format(bag.label), 207)
            else
                log_msg(('Moved %d Storage Slip(s) from %s -> Inventory.'):format(moved, bag.label), 207)
            end
        end)

        windower.ffxi.run(false)
        state.is_busy = false
        if not ok then
            log_msg('Slip retrieval error: ' .. tostring(err))
        end
    end, 0)
end

return W9
