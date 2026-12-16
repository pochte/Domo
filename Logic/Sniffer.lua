-- SNIFFER
-- A small research tool. It changes nothing in the game; it only reports which
-- packets the game sent and received while you did something, so Domo can learn how
-- a menu works (Abyssea chest "peek", chest loot lists, Campaign NPC shops, ...).
--
--   //domo sniff [seconds]                 count packet ids for N seconds (default 20, max 60)
--   //domo sniff 20 0x05B 0x05C            also print the bytes of those packet ids
--
-- Typical use: run it, then do the thing by hand (trade a key to a chest, open the
-- menu, take an item), and paste the output into the chat with Claude.

local NOISE = {
    [0x00D] = true, [0x00E] = true, [0x037] = true, [0x0DF] = true, [0x063] = true,
    [0x01B] = true, [0x015] = true, [0x017] = true, [0x0B5] = true, [0x0B6] = true,
}

local sniff = nil   -- { until = os.clock(), inc = {}, out = {}, dumps = {}, dump_ids = {}, dumped = 0 }

local function Say(msg)
    windower.add_to_chat(8, '[Domo] ' .. msg)
end

local function Hex(data, max)
    local bytes = {}
    for i = 1, math.min(#data, max) do
        bytes[#bytes + 1] = string.format('%02X', data:byte(i))
    end
    return table.concat(bytes, ' ') .. (#data > max and ' ...' or '')
end

local function Record(dir, id, data)
    if not sniff or os.clock() > sniff.stop_at then
        return
    end
    if not NOISE[id] then
        local t = sniff[dir]
        t[id] = (t[id] or 0) + 1
    end
    if sniff.dump_ids[id] and sniff.dumped < 12 and data then
        sniff.dumped = sniff.dumped + 1
        sniff.dumps[#sniff.dumps + 1] = string.format('%s 0x%03X (%d bytes): %s', dir == 'inc' and 'IN ' or 'OUT', id, #data, Hex(data, 48))
    end
end

windower.register_event('incoming chunk', function(id, data)
    Record('inc', id, data)
end)

windower.register_event('outgoing chunk', function(id, data)
    Record('out', id, data)
end)

local function List(t)
    local ids = {}
    for id, n in pairs(t) do
        ids[#ids + 1] = { id = id, n = n }
    end
    table.sort(ids, function(a, b) return a.id < b.id end)
    local parts = {}
    for _, e in ipairs(ids) do
        parts[#parts + 1] = string.format('0x%03X x%d', e.id, e.n)
    end
    return #parts > 0 and table.concat(parts, ', ') or '(none)'
end

function Sniffer_Command(raw_args)
    local seconds = tonumber(raw_args[2]) or 20
    seconds = math.max(3, math.min(60, seconds))
    local dump_ids = {}
    for i = 3, #raw_args do
        local id = tonumber(raw_args[i])
        if id then
            dump_ids[id] = true
        end
    end
    local mine = {
        stop_at = os.clock() + seconds, inc = {}, out = {}, dumps = {}, dump_ids = dump_ids, dumped = 0,
    }
    sniff = mine
    Say('Listening for ' .. seconds .. ' seconds. Do the thing now.')
    coroutine.schedule(function()
        coroutine.sleep(seconds + 0.3)
        if sniff ~= mine then
            return
        end
        sniff = nil
        Say('Received: ' .. List(mine.inc))
        Say('Sent: ' .. List(mine.out))
        for _, line in ipairs(mine.dumps) do
            Say(line)
        end
    end, 0)
end
