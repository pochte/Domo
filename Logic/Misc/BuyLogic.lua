-- BUYLOGIC
--
--   //domo buy <item name> <count>       e.g.  //domo buy selbina butter 30
--   //domo buy <item name> fill          fill the whole bag with it (also: max / all)
--   //domo buy <count> <item name>       old order still works
--   add  nocap  at the end to skip the gil check (Campaign / points shops)
--
--   //domo buy stop                      cancel
--   //domo buy last                      repeat the last buy (UI: Buy Last)
--   //domo buy list                      saved NPC items + learned menus
--   //domo buy learn <item> <units>      teach Domo a special NPC menu (see below)
--   //domo buy learn done                finish learning
--   //domo buy sniff                     list packet ids for 15 s (research)
--
-- WHICH NPC?
--   * The item is in data/BuyNpcs.lua (Prize Powder, Acheron Shield, Forbidden Key):
--     Domo finds the nearest listed NPC within 6 yalms.
--   * Otherwise: target the merchant (<t>), stand within 6 yalms.
--
-- HOW IT BUYS (same idea as the Shopper addon by Sammeh):
--   1. Domo "clicks" the NPC. The shop's own window is blocked for that moment.
--   2. A normal shop sends its item list. Domo finds the item, then sends the buy
--      packet, one stack at a time.
--   3. FILL = free slots x stack size (plus room in half-full stacks), then cut down
--      to what your gil / Cruor / Sparks / Accolades can pay for.
--
-- SPECIAL NPCs (Unity, Sparks, any menu that is not a plain shop):
--   Menus differ per zone and there is no way to guess them, so Domo learns them
--   from you ONCE:
--     //domo buy learn prize powder 99     (99 = how many you will buy by hand)
--     ... open the NPC yourself and buy exactly 99 Prize Powder ...
--     //domo buy learn done
--   After that, //domo buy prize powder fill repeats that purchase over and over,
--   up to the bag / currency limit. Buy the biggest batch the menu allows, so it
--   needs fewer repeats. Saved in data/BuyRoutes.lua. EXPERIMENTAL: not tested in-game.
local MAX_COUNT          = 99999
local POKE_RANGE         = 6      -- yalms
local WAIT_FIRST         = 6      -- seconds to wait for the NPC to answer
local LIST_QUIET_SECONDS = 2.5    -- no new shop-list packet for this long = list complete
local PURCHASE_GAP       = 0.15   -- fast packet cadence; leave a small server-safe gap
local STEP_DELAY         = 0.6    -- between menu steps in a learned route
local CYCLE_WAIT         = 1.8    -- after a learned route, let the server hand over the goods
local FILL_KEEP_FREE     = 0      -- bag slots Fill leaves empty
local FINAL_SETTLE       = 0.35   -- let the final purchase update inventory
local bit = require('bit')
buy_job   = nil    -- the running purchase
buy_learn = nil    -- { key, name, units, steps }
buy_last  = nil    -- { name, want, nocap }
buy_stack_amount = buy_stack_amount or 1  -- UI Amount slider (1-80 stacks; 80 = fill)
buy_data   = { items = {} }
buy_routes = {}
local balances = {}
local saved_npcs = {}
local SAVED_NPCS_PATH = windower.addon_path .. 'data/BuySavedNpcs.lua'
local function Say(msg)  windower.add_to_chat(2, '[Domo] ' .. msg) end
local function Warn(msg) windower.add_to_chat(167, '[Domo] ' .. msg) end
-- data files
local ROUTES_PATH = windower.addon_path .. 'data/BuyRoutes.lua'
local function Load_Data()
    local ok, t = pcall(dofile, windower.addon_path .. 'data/BuyNpcs.lua')
    if ok and type(t) == 'table' and type(t.items) == 'table' then
        buy_data = t
    end
    if windower.file_exists(SAVED_NPCS_PATH) then
        local ok3, n = pcall(dofile, SAVED_NPCS_PATH)
        if ok3 and type(n) == 'table' then saved_npcs = n end
    end
    if windower.file_exists(ROUTES_PATH) then
        local ok2, r = pcall(dofile, ROUTES_PATH)
        if ok2 and type(r) == 'table' then
            buy_routes = r
        end
    end
end
local function Save_Routes()
    local f = io.open(ROUTES_PATH, 'w')
    if not f then
        Warn('Could not write data/BuyRoutes.lua.')
        return false
    end
    f:write('-- Learned by //domo buy learn. Delete a block to forget that route.\nreturn {\n')
    for key, r in pairs(buy_routes) do
        f:write(string.format('    [%q] = { units = %d, steps = {\n', key, r.units))
        for _, s in ipairs(r.steps) do
            f:write(string.format('        { opt = %d, u1 = %d, auto = %s, u2 = %d },\n',
                s.opt, s.u1, s.auto and 'true' or 'false', s.u2))
        end
        f:write('    } },\n')
    end
    f:write('}\n')
    f:close()
    return true
end
Load_Data()
local function Save_Saved_Npcs()
    local f = io.open(SAVED_NPCS_PATH, 'w')
    if not f then
        Warn('Could not write data/BuySavedNpcs.lua.')
        return false
    end
    f:write('-- Merchants remembered with Buy Mode > Remember Merchant.\nreturn {\n')
    for _, name in ipairs(saved_npcs) do
        f:write(string.format('    %q,\n', name))
    end
    f:write('}\n')
    f:close()
    return true
end
-- helpers
local function Lower(s) return string.lower(tostring(s or '')) end
local function Clean_Name(name)
    name = tostring(name or '')
    if windower.convert_auto_trans then
        name = windower.convert_auto_trans(name)
    end
    name = name:gsub('^%s*"?(.-)"?%s*$', '%1')
    return name
end
local function Find_Item(name)
    local want = Lower(Clean_Name(name))
    for id, it in pairs(res.items) do
        if (it.en and Lower(it.en) == want) or (it.enl and Lower(it.enl) == want) then
            return id, it
        end
    end
    return nil
end
local function Stack_Of(item)
    return math.max(1, item.stack or item.stack_size or 1)
end
-- Room for more of this item: free slots x stack, plus space in part-full stacks.
local function Capacity(item_id, stack)
    local items = windower.ffxi.get_items()
    local inv = items and items.inventory
    if not inv then return 0, 0 end
    local free = (inv.max or 0) - (inv.count or 0) - FILL_KEEP_FREE
    if free < 0 then free = 0 end
    local cap = free * stack
    if stack > 1 then
        for i = 1, (inv.max or 80) do
            local s = inv[i]
            if s and s.id == item_id and (s.count or 0) < stack then
                cap = cap + (stack - s.count)
            end
        end
    end
    return cap, free
end
local function Have_Count(item_id)
    local items = windower.ffxi.get_items()
    local inv = items and items.inventory
    if not inv then return 0 end
    local n = 0
    for i = 1, (inv.max or 80) do
        local s = inv[i]
        if s and s.id == item_id then n = n + (s.count or 1) end
    end
    return n
end
local function Gil()
    local items = windower.ffxi.get_items()
    return items and items.gil or 0
end
local function Dist(m)
    return type(m.distance) == 'number' and math.sqrt(m.distance) or 999
end
local function Is_Npc(m)
    return m and m.id and m.index and m.valid_target and m.is_npc
        and bit.band(m.spawn_type or 0, 0xDF) == 2
end
local function Poke(npc)
    packets.inject(packets.new('outgoing', 0x01A, {
        ['Target'] = npc.id,
        ['Target Index'] = npc.index,
        ['Category'] = 0,
        ['Param'] = 0,
        ['_unknown1'] = 0,
    }))
end
-- Lua 5.1 cannot pause (coroutine.sleep) inside a pcall, which is what caused
-- "attempt to yield across metamethod/C-call boundary". So the buy job runs in
-- its own coroutine: errors are caught by coroutine.resume, and every pause
-- inside the job goes through Nap, which hands the wait back to Run_Protected.
local job_co = nil
local function Nap(seconds)
    if job_co and coroutine.running() == job_co then
        coroutine.yield(seconds)
    else
        coroutine.sleep(seconds)
    end
end
local function Run_Protected(fn, ...)
    local co = coroutine.create(fn)
    job_co = co
    local ok, wait = coroutine.resume(co, ...)
    while ok and coroutine.status(co) ~= 'dead' do
        coroutine.sleep(tonumber(wait) or 0)
        ok, wait = coroutine.resume(co)
    end
    job_co = nil
    return ok, wait   -- on failure: false, error message
end
local function Refresh_Balances()
    pcall(function() packets.inject(packets.new('outgoing', 0x10F)) end)
    Nap(0.3)
end
-- Which NPC to talk to. Returns npc, nil  or  nil, reason
local function Pick_NPC(job)
    -- An explicitly targeted NPC always wins. This is important for Campaign
    -- vendors whose weekly stock changes and cannot be tied to one item entry.
    local t = windower.ffxi.get_mob_by_target('t')
    if Is_Npc(t) then
        if Dist(t) >= POKE_RANGE then
            return nil, string.format('%s is too far away. Within %d yalms please.', t.name, POKE_RANGE)
        end
        return t
    end
    local names = job.saved and job.saved.npcs
    local function Find_Named(list)
        if not list or #list == 0 then return nil, nil, nil, nil end
        local best, best_d, far, far_d
        for i, v in pairs(windower.ffxi.get_mob_array() or {}) do
            local ln = v.name and Lower(v.name)
            local hit = false
            if ln then
                for _, n in ipairs(list) do
                    if ln:find(Lower(n), 1, true) then hit = true break end
                end
            end
            local m = hit and windower.ffxi.get_mob_by_index(i)
            if m and Is_Npc(m) then
                local d = Dist(m)
                if d < POKE_RANGE then
                    if not best or d < best_d then best, best_d = m, d end
                elseif not far or d < far_d then
                    far, far_d = m, d
                end
            end
        end
        return best, best_d, far, far_d
    end
    local best, _, far, far_d = Find_Named(names)
    if best then return best end
    if far then
        return nil, string.format('%s is %.0f yalms away. Walk up to within %d yalms.', far.name, far_d, POKE_RANGE)
    end
    local generic = Find_Named(saved_npcs)
    if generic then return generic end
    if names and #names > 0 then
        return nil, 'No saved NPC for ' .. job.name .. ' here: ' .. table.concat(names, ', ')
    end
    if #saved_npcs > 0 then
        return nil, 'No remembered merchant nearby. Target one, or use Remember Merchant.'
    end
    return nil, 'Target a merchant first, or use Remember Merchant.'
end
-- packets in
local function Scan_List(job, data)
    local ok, p = pcall(packets.parse, 'incoming', data)
    if not ok or not p then return nil end
    local n = 1
    while p['Shop Slot ' .. n] ~= nil do
        if p['Item ' .. n] == job.id then
            return p['Shop Slot ' .. n], p['Price ' .. n]
        end
        n = n + 1
    end
    return nil
end
local function U16(data, off) return data:byte(off + 1) + data:byte(off + 2) * 256 end
local function Read_Event(id, data)
    local ok, p = pcall(packets.parse, 'incoming', data)
    local menu, zone
    if ok and p then
        menu, zone = p['Menu ID'], p['Zone']
    end
    if not menu or not zone then
        if id == 0x032 then
            menu, zone = U16(data, 0x0C), U16(data, 0x0A)
        else
            menu, zone = U16(data, 0x2C), U16(data, 0x2A)
        end
    end
    return menu, zone
end
windower.register_event('incoming chunk', function(id, data)
    -- currency balances (Cruor, Sparks, Unity Accolades)
    if id == 0x113 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p then
            balances['Cruor'] = p['Cruor'] or balances['Cruor']
            balances['Sparks of Eminence'] = p['Sparks of Eminence'] or balances['Sparks of Eminence']
            balances['Unity Accolades'] = p['Unity Accolades'] or balances['Unity Accolades']
        end
        return
    elseif id == 0x110 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p and p['Sparks Total'] then balances['Sparks of Eminence'] = p['Sparks Total'] end
        return
    end
    if buy_sniff_until and os.clock() < buy_sniff_until then
        if id ~= 0x00D and id ~= 0x00E and id ~= 0x037 and id ~= 0x0DF and id ~= 0x063 and id ~= 0x01B then
            buy_sniff_seen[id] = (buy_sniff_seen[id] or 0) + 1
        end
    end
    local job = buy_job
    if not job or not job.block_until or os.clock() > job.block_until then
        return
    end
    if id == 0x03C and job.listening then
        local slot, price = Scan_List(job, data)
        if slot then
            job.slot, job.price = slot, price
        end
        job.last_list = os.clock()
        return
    elseif id == 0x03E or id == 0x036 then
        return true      -- keep the shop window / NPC chat from opening
    elseif (id == 0x032 or id == 0x034) and job.listening and job.route then
        job.event_menu, job.event_zone = Read_Event(id, data)
        job.event_seen = os.clock()
        return true      -- Domo answers the menu itself
    end
end)
-- learn mode: record the menu choices you make by hand
windower.register_event('outgoing chunk', function(id, data, modified, injected)
    if id ~= 0x05B or injected or not buy_learn then return end
    local ok, p = pcall(packets.parse, 'outgoing', data)
    if not ok or not p then return end
    local steps = buy_learn.steps
    steps[#steps + 1] = {
        opt  = p['Option Index'] or 0,
        u1   = p['_unknown1'] or 0,
        auto = p['Automated Message'] and true or false,
        u2   = p['_unknown2'] or 0,
    }
end)
windower.register_event('zone change', function()
    if buy_job then
        buy_job = nil
        Say('Zoned. Buying cancelled.')
    end
end)
-- running a purchase
local function Cancelled(job) return buy_job ~= job end
-- How many can we pay for? Returns cap (or nil = unknown), and what limited us.
local function Afford(job, unit_price)
    local cur = job.saved and job.saved.currency or 'gil'
    if not unit_price or unit_price <= 0 then return nil end
    if cur == 'gil' then
        if job.nocap then return nil end
        return math.floor(Gil() / unit_price), 'gil'
    end
    local bal = balances[cur]
    if not bal then return nil end
    return math.floor(bal / unit_price), cur
end
local function Shop_Purchase(job, npc, slot, price)
    local cap = Capacity(job.id, job.stack)
    local count = job.want == 'fill' and cap or job.want
    if count > cap then
        Warn(string.format('Not enough room for %d %s (room for %d).', count, job.name, cap))
        if job.want ~= 'fill' then return end
        count = cap
    end
    local unit = (job.saved and job.saved.cost) or price
    local afford, what = Afford(job, unit)
    if afford and count > afford then
        if job.want ~= 'fill' then
            Warn(string.format('Not enough %s for %d %s (can pay for %d).', what, count, job.name, afford))
            return
        end
        Say(string.format('Limited by %s: can pay for %d.', what, afford))
        count = afford
    elseif not afford and job.saved and job.saved.currency ~= 'gil' then
        Say('Your ' .. job.saved.currency .. ' balance is unknown; buying until the server says stop.')
    end
    if count < 1 then
        Warn('Nothing to buy (bag full or not enough currency).')
        return
    end
    local before = Have_Count(job.id)
    Say(string.format('Buying %d %s from %s ...', count, job.name, npc.name))
    local remaining = count
    while remaining > 0 and not Cancelled(job) do
        local chunk = math.min(remaining, job.stack)
        local packet = packets.new('outgoing', 0x083)
        packet['Count'] = chunk
        packet['Shop Slot'] = slot
        packets.inject(packet)
        remaining = remaining - chunk
        if remaining > 0 then Nap(PURCHASE_GAP) end
    end
    Nap(FINAL_SETTLE)
    if Cancelled(job) then return end
    Say(string.format('Done. %s: %d -> %d.', job.name, before, Have_Count(job.id)))
end
local function Wait_Event(job, npc)
    job.event_menu = nil
    job.listening = true
    job.block_until = os.clock() + WAIT_FIRST + 1
    Poke(npc)
    local t0 = os.clock()
    while not Cancelled(job) and os.clock() - t0 < WAIT_FIRST do
        if job.event_menu then break end
        Nap(0.2)
    end
    job.listening = false
    return job.event_menu ~= nil
end
local function Send_Route(job, npc)
    local zone = job.event_zone or (windower.ffxi.get_info() or {}).zone or 0
    for _, s in ipairs(job.route.steps) do
        if Cancelled(job) then return false end
        packets.inject(packets.new('outgoing', 0x05B, {
            ['Target'] = npc.id,
            ['Option Index'] = s.opt,
            ['_unknown1'] = s.u1,
            ['Target Index'] = npc.index,
            ['Automated Message'] = s.auto,
            ['_unknown2'] = s.u2,
            ['Zone'] = zone,
            ['Menu ID'] = job.event_menu,
        }))
        Nap(STEP_DELAY)
    end
    return true
end
local function Event_Purchase(job, npc)
    local units = job.route.units
    local cap = Capacity(job.id, job.stack)
    local total = job.want == 'fill' and cap or job.want
    if job.want ~= 'fill' and total % units ~= 0 then
        total = math.ceil(total / units) * units
        Say(string.format('The learned menu buys %d at a time, so Domo will buy %d.', units, total))
    end
    if total > cap then total = math.floor(cap / units) * units end
    local unit = job.saved and job.saved.cost
    local afford, what = Afford(job, unit)
    if afford and total > afford then
        Say(string.format('Limited by %s: can pay for %d.', what, afford))
        total = math.floor(afford / units) * units
    elseif not afford then
        Say('Your ' .. tostring(job.saved and job.saved.currency or 'gil') .. ' balance is unknown; Domo stops when nothing arrives.')
    end
    local cycles = math.floor(total / units)
    if cycles < 1 then
        Warn('Nothing to buy (bag full or not enough currency for one batch).')
        return
    end
    local before = Have_Count(job.id)
    Say(string.format('Buying %d %s (%d x %d) from %s ...', cycles * units, job.name, cycles, units, npc.name))
    local stalls = 0
    for c = 1, cycles do
        if Cancelled(job) then return end
        if c > 1 then
            local me = windower.ffxi.get_mob_by_target('me')
            while me and me.status ~= 0 and not Cancelled(job) do
                Nap(0.5)
                me = windower.ffxi.get_mob_by_target('me')
            end
            if not Wait_Event(job, npc) then
                Warn('The NPC stopped answering. Stopping.')
                break
            end
        end
        local have = Have_Count(job.id)
        if not Send_Route(job, npc) then return end
        Nap(CYCLE_WAIT)
        if Have_Count(job.id) <= have then
            stalls = stalls + 1
            if stalls >= 2 then
                Warn('Nothing arrived twice in a row. Not enough currency, or the route is wrong: //domo buy learn ' .. job.name .. ' ' .. units)
                break
            end
        else
            stalls = 0
        end
    end
    if Cancelled(job) then return end
    Say(string.format('Done. %s: %d -> %d.', job.name, before, Have_Count(job.id)))
end
local function Run_Job(job)
    local me = windower.ffxi.get_mob_by_target('me')
    if me and me.status ~= 0 then
        Warn('Not while engaged or busy.')
        return
    end
    local npc, why = Pick_NPC(job)
    if not npc then
        Warn(why)
        return
    end
    if job.saved and job.saved.currency ~= 'gil' then
        Refresh_Balances()
        if Cancelled(job) then return end
    end
    job.slot, job.price, job.last_list, job.event_menu = nil, nil, nil, nil
    job.listening = true
    job.block_until = os.clock() + WAIT_FIRST + LIST_QUIET_SECONDS
    Poke(npc)
    local t0 = os.clock()
    while not Cancelled(job) and os.clock() - t0 < WAIT_FIRST do
        if job.slot or job.event_menu then break end
        if job.last_list and os.clock() - job.last_list > LIST_QUIET_SECONDS then break end
        Nap(0.2)
    end
    job.listening = false
    if Cancelled(job) then return end
    if job.slot then
        Shop_Purchase(job, npc, job.slot, job.price)
    elseif job.event_menu then
        Event_Purchase(job, npc)
    elseif job.last_list then
        Warn(string.format('This is not the %s you were looking for.', job.name))
    elseif job.route then
        Warn('The NPC did not answer. Move closer and try again.')
    elseif job.saved then
        Warn(npc.name .. ' did not open a normal shop. Teach Domo its menu once: //domo buy learn ' .. job.name .. ' <how many you buy by hand>')
    else
        Warn(npc.name .. ' did not open a normal shop. Special NPCs: //domo buy learn ' .. job.name .. ' <units>')
    end
end
function Buy_Start(name, want, nocap)
    if buy_job then
        Warn('Already buying ' .. buy_job.name .. '. //domo buy stop cancels.')
        return false
    end
    local id, item = Find_Item(name)
    if not id then
        Warn('No item called "' .. tostring(name) .. '" exists. Check the spelling.')
        return false
    end
    if want ~= 'fill' and (type(want) ~= 'number' or want < 1 or want > MAX_COUNT) then
        Warn('Count must be between 1 and ' .. MAX_COUNT .. ', or "fill".')
        return false
    end
    local key = Lower(item.en)
    local job = {
        id = id, name = item.en, key = key, want = want, nocap = nocap and true or false,
        stack = Stack_Of(item),
        saved = buy_data.items[key],
        route = buy_routes[key],
    }
    buy_job = job
    buy_last = { name = item.en, want = want, nocap = job.nocap }
    coroutine.schedule(function()
        local ok, err = Run_Protected(Run_Job, job)
        if not ok then Warn('Buy error: ' .. tostring(err)) end
        if buy_job == job then buy_job = nil end
    end, 0)
    return true
end
-- buttons / commands
function Buy_Is_Running() return buy_job ~= nil end

-- Amount slider (stacks). 80 = fill inventory.
function Buy_Get_Stack_Amount()
    local n = tonumber(buy_stack_amount) or 1
    if n < 1 then n = 1 end
    if n > 80 then n = 80 end
    return math.floor(n)
end

function Buy_Set_Stack_Amount(v)
    local n = tonumber(v) or 1
    n = math.floor(n + 0.5)
    if n < 1 then n = 1 end
    if n > 80 then n = 80 end
    buy_stack_amount = n
    return n
end

local function Amount_Want()
    local n = Buy_Get_Stack_Amount()
    if n >= 80 then return 'fill' end
    return n
end

-- True if name is on the remembered merchant list.
function Buy_Is_Saved_Merchant(name)
    if not name or name == '' then return false end
    local ln = Lower(name)
    for _, existing in ipairs(saved_npcs) do
        if Lower(existing) == ln then return true end
    end
    return false
end

-- If <t> is a remembered merchant (or any NPC when list empty), accept them.
-- Returns the mob or nil. Used so you don't have to press Load first.
function Buy_Resolve_Target_Merchant()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Is_Npc(npc) then return nil end
    local name = tostring(npc.name or '')
    if name == '' then return nil end
    if #saved_npcs == 0 or Buy_Is_Saved_Merchant(name) then
        return npc
    end
    return nil
end

function Buy_Save_Target_NPC()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Is_Npc(npc) then
        Warn('Target a merchant first, then press Remember Merchant.')
        return false
    end
    local name = tostring(npc.name or '')
    if name == '' then
        Warn('The targeted NPC has no readable name.')
        return false
    end
    for _, existing in ipairs(saved_npcs) do
        if Lower(existing) == Lower(name) then
            Say(name .. ' is already remembered.')
            return true
        end
    end
    saved_npcs[#saved_npcs + 1] = name
    if Save_Saved_Npcs() then
        Say('Remembered merchant: ' .. name .. '. Use Buy Start or //domo buy with them targeted (or nearby).')
        return true
    end
    table.remove(saved_npcs)
    return false
end

-- Alias for UI rename.
function Buy_Remember_Merchant()
    return Buy_Save_Target_NPC()
end

-- Print the full remembered list (and soft-activate: if <t> matches one, confirm).
function Buy_Load_Saved_Merchants()
    if #saved_npcs == 0 then
        Say('No remembered merchants yet. Target one and press Remember Merchant.')
        return false
    end
    Say('Remembered merchants (' .. #saved_npcs .. '):')
    for i, name in ipairs(saved_npcs) do
        Say(string.format('  %d. %s', i, name))
    end
    local t = windower.ffxi.get_mob_by_target('t')
    if Is_Npc(t) and Buy_Is_Saved_Merchant(t.name) then
        Say('Target matches remembered list: ' .. tostring(t.name) .. ' — ready for Buy.')
        return true
    end
    Say('Target a remembered merchant (or stand near one) and press Buy Start.')
    return true
end

function Buy_Stop()
    if buy_job then
        buy_job = nil
        Say('Buying cancelled.')
    else
        Say('Nothing is being bought.')
    end
end

-- One button: stop if running, else start/repeat.
function Buy_Toggle()
    if Buy_Is_Running() then
        return Buy_Stop()
    end
    return Buy_Repeat_Last()
end

function Buy_Fill_Saved(item_name)
    return Buy_Start(item_name, 'fill', false)
end

function Buy_Repeat_Last()
    -- Auto-accept targeted remembered merchant (no separate Load click required).
    local matched = Buy_Resolve_Target_Merchant()
    if matched then
        -- nothing else needed; Find_Merchant already prefers <t>
    elseif #saved_npcs > 0 then
        -- still ok: Find_Merchant will scan for any remembered name nearby
    end
    if not buy_last then
        Say('Nothing to repeat yet. Use //domo buy <item> <count|fill> once first.')
        return false
    end
    -- Prefer the UI Amount slider when repeating from the button.
    local want = Amount_Want()
    return Buy_Start(buy_last.name, want, buy_last.nocap)
end
function Buy_Learn_Done()
    local l = buy_learn
    if not l then
        Say('Not learning. //domo buy learn <item> <units>')
        return
    end
    buy_learn = nil
    if #l.steps == 0 then
        Warn('No menu choices were seen, nothing saved.')
        return
    end
    buy_routes[l.key] = { units = l.units, steps = l.steps }
    if Save_Routes() then
        Say(string.format('Learned %s: %d menu steps, %d per purchase. Try //domo buy %s fill', l.name, #l.steps, l.units, l.name))
    end
end
local function Usage()
    Say('//domo buy <item name> <count|fill>    e.g. //domo buy selbina butter 30')
    Say('Target a merchant or Remember Merchant; then Buy Start repeats the last item (Amount slider = stacks, 80 = fill).')
    Say('start | stop | list | learn <item> <units> | learn done | sniff')
end
local function List_Saved()
    Say('Saved NPCs:')
    for _, name in ipairs(saved_npcs) do Say('  ' .. name) end
    Say('Saved NPC items:')
    for key, e in pairs(buy_data.items) do
        Say(string.format('  %s  (%s %s each)%s', key, tostring(e.cost or '?'), tostring(e.currency or 'gil'),
            buy_routes[key] and '  [menu learned]' or ''))
    end
    for key, r in pairs(buy_routes) do
        if not buy_data.items[key] then
            Say(string.format('  %s  [menu learned, %d per purchase]', key, r.units))
        end
    end
end
function Buy_Command(raw_args)
    local sub = raw_args[2] and Lower(raw_args[2])
    if not sub or sub == 'help' then
        Usage()
        return
    end
    if sub == 'stop' or sub == 'cancel' then
        Buy_Stop()
        return
    end
    if sub == 'start' or sub == 'last' or sub == 'repeat' then
        Buy_Repeat_Last()
        return
    end
    if sub == 'list' then
        List_Saved()
        return
    end
    if sub == 'sniff' then
        buy_sniff_until = os.clock() + 15
        buy_sniff_seen = {}
        Say('Listening for 15 seconds. Talk to the NPC now.')
        coroutine.schedule(function()
            coroutine.sleep(15.5)
            local ids = {}
            for id, n in pairs(buy_sniff_seen or {}) do
                ids[#ids + 1] = string.format('0x%03X x%d', id, n)
            end
            table.sort(ids)
            Say('Packets seen: ' .. (#ids > 0 and table.concat(ids, ', ') or '(none)'))
        end, 0)
        return
    end
    if sub == 'learn' then
        local a3 = raw_args[3] and Lower(raw_args[3])
        if a3 == 'done' or a3 == 'stop' then
            Buy_Learn_Done()
            return
        end
        local toks = {}
        for i = 3, #raw_args do toks[#toks + 1] = raw_args[i] end
        local units = tonumber(toks[#toks])
        if not units then
            Say('//domo buy learn <item name> <units>   units = how many you will buy by hand')
            return
        end
        toks[#toks] = nil
        local id, item = Find_Item(table.concat(toks, ' '))
        if not id then
            Warn('No item called "' .. table.concat(toks, ' ') .. '" exists.')
            return
        end
        buy_learn = { key = Lower(item.en), name = item.en, units = math.floor(units), steps = {} }
        Say(string.format('Learning %s. Open the NPC and buy exactly %d by hand, then //domo buy learn done.', item.en, buy_learn.units))
        return
    end
    -- //domo buy <item> <count|fill>   or   //domo buy <count|fill> <item>
    local toks = {}
    for i = 2, #raw_args do toks[#toks + 1] = raw_args[i] end
    local nocap = false
    if #toks > 1 and Lower(toks[#toks]) == 'nocap' then
        nocap = true
        toks[#toks] = nil
    end
    local function As_Count(t)
        t = Lower(t)
        if t == 'fill' or t == 'max' or t == 'all' then return 'fill' end
        local n = tonumber(t)
        return n and math.floor(n) or nil
    end
    local want
    if #toks >= 2 then
        want = As_Count(toks[#toks])
        if want then
            toks[#toks] = nil
        else
            want = As_Count(toks[1])
            if want then table.remove(toks, 1) end
        end
    end
    want = want or 1
    local name = table.concat(toks, ' ')
    if name == '' then
        Usage()
        return
    end
    Buy_Start(name, want, nocap)
end
