-- CU_buy  (was Logic/Misc/Crafting/BuyLogic.lua; now part of the Cleanup family)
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
buy_data   = { items = {} }
buy_routes = {}
local balances = {}
local saved_npcs = {}
local SAVED_NPCS_PATH = windower.addon_path .. 'data/BuySavedNpcs.lua'
local LAST_PATH = windower.addon_path .. 'data/BuyLast.lua'   -- what Buy Last repeats, kept across reloads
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
    if windower.file_exists(LAST_PATH) then
        local ok4, l = pcall(dofile, LAST_PATH)
        if ok4 and type(l) == 'table' and type(l.name) == 'string'
            and (l.want == 'fill' or type(l.want) == 'number') then
            buy_last = { name = l.name, want = l.want, nocap = l.nocap and true or false }
        end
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
        f:write(string.format('    [%q] = { units = %d, currency = %q, cost = %d, npc = %q, steps = {\n',
            key, r.units, tostring(r.currency or 'gil'), math.floor(tonumber(r.cost) or 0), tostring(r.npc or '')))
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
local function Save_Last()
    if not buy_last then return end
    local f = io.open(LAST_PATH, 'w')
    if not f then return end   -- not worth bothering the player about
    f:write('-- The last //domo buy, repeated by the Buy Last button.\nreturn {\n')
    f:write(string.format('    name = %q,\n', buy_last.name))
    if buy_last.want == 'fill' then
        f:write('    want = "fill",\n')
    else
        f:write(string.format('    want = %d,\n', buy_last.want))
    end
    f:write(string.format('    nocap = %s,\n}\n', buy_last.nocap and 'true' or 'false'))
    f:close()
end
Load_Data()
local function Save_Saved_Npcs()
    local f = io.open(SAVED_NPCS_PATH, 'w')
    if not f then
        Warn('Could not write data/BuySavedNpcs.lua.')
        return false
    end
    f:write('-- NPCs saved with the Buy Mode Save NPC button.\nreturn {\n')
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
        return nil, 'No saved NPC nearby. Target one, or use Buy Mode > Save NPC.'
    end
    return nil, 'Target a merchant first, or save one with Buy Mode > Save NPC.'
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
            for k, v in pairs(p) do
                if type(k) == 'string' and type(v) == 'number' then balances[k] = v end
            end
            balances['Cruor'] = p['Cruor'] or balances['Cruor']
            balances['Sparks of Eminence'] = p['Sparks of Eminence'] or balances['Sparks of Eminence']
            balances['Unity Accolades'] = p['Unity Accolades'] or balances['Unity Accolades']
        end
        return
    elseif id == 0x118 then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p then
            for k, v in pairs(p) do
                if type(k) == 'string' and type(v) == 'number' then balances[k] = v end
            end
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
-- Wait until the bag count stops changing, so we judge what really arrived.
local function Settle_Count(job)
    local last = -1
    for _ = 1, 8 do
        local now = Have_Count(job.id)
        if now == last then break end
        last = now
        Nap(0.4)
    end
    return Have_Count(job.id)
end
local function Format_Number(value)
    local text = tostring(math.floor(math.max(0, tonumber(value) or 0)))
    local out = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end
-- Final line of a purchase: how much gil / how many points it cost.
-- Uses the real before/after wallet when Domo can read it, otherwise price x amount.
local function Report_Spend(job, bought)
    if bought < 1 or Cancelled(job) then return end
    local cur = (job.saved and job.saved.currency) or 'gil'
    local unit = (job.saved and job.saved.cost) or job.price
    local spent, exact, left
    if cur == 'gil' then
        if job.start_gil then
            spent = job.start_gil - Gil()
            exact = spent > 0
        end
        left = Gil()
    else
        Refresh_Balances()
        local now = balances[cur]
        if job.start_bal and now then
            spent = job.start_bal - now
            exact = spent > 0
        end
        left = now
    end
    if not exact then
        if unit and unit > 0 then
            spent = unit * bought
        else
            Say(string.format('Bought %d %s (the cost could not be worked out).', bought, job.name))
            return
        end
    end
    Say(string.format('Buy complete. Total %s spent: %s%s on %s %s%s.',
        cur, exact and '' or '~', Format_Number(spent), Format_Number(bought), job.name,
        left and string.format(' (%s left)', Format_Number(left)) or ''))
end
-- Leave the NPC menu / shop window open by a finished (or cancelled) buy so the character is
-- free again. Escape is pressed until the game reports normal status, at most 3 times.
local function Exit_Menu()
    for _ = 1, 3 do
        local me = windower.ffxi.get_mob_by_target('me')
        if not me or me.status == 0 then return end
        windower.send_command('setkey escape down')
        Nap(0.15)
        windower.send_command('setkey escape up')
        Nap(0.6)
    end
end
local function Shop_Purchase(job, npc, slot, price)
    local cap = Capacity(job.id, job.stack)
    local count = job.want == 'fill' and cap or job.want
    if count > cap then
        if job.want ~= 'fill' then
            Warn(string.format('Only room for %d of the %d %s. Buying what fits; make room for the rest.', cap, count, job.name))
        end
        count = cap
    end
    local unit = (job.saved and job.saved.cost) or price
    local afford, what = Afford(job, unit)
    if afford and afford < 1 then
        Warn('Out of ' .. tostring(what) .. '. Nothing more to buy.')
        return
    end
    if afford and count > afford then
        if job.want ~= 'fill' then
            Warn(string.format('Not enough %s for %d %s. Buying the %d you can pay for.', what, count, job.name, afford))
        else
            Say(string.format('Limited by %s: can pay for %d.', what, afford))
        end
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
    for pass = 1, 3 do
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
        -- Did it all arrive? The server can drop requests sent in a burst.
        local got = Settle_Count(job) - before
        local short = count - got
        if short <= 0 or pass == 3 then break end
        local room = Capacity(job.id, job.stack)
        local pay = Afford(job, unit)
        remaining = math.min(short, room, pay or short)
        if remaining < 1 then break end
        Say(string.format('Only %d of %d arrived. Buying the missing %d ...', got, count, remaining))
    end
    if Cancelled(job) then return end
    local after = Have_Count(job.id)
    Say(string.format('Done. %s: %d -> %d.', job.name, before, after))
    Report_Spend(job, after - before)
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
            local waited = 0
            while me and me.status ~= 0 and not Cancelled(job) and waited < 6 do
                Nap(0.5)
                waited = waited + 0.5
                me = windower.ffxi.get_mob_by_target('me')
            end
            if me and me.status ~= 0 and not Cancelled(job) then
                Exit_Menu()      -- the menu never closed on its own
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
    local after = Settle_Count(job)
    Say(string.format('Done. %s: %d -> %d.', job.name, before, after))
    Report_Spend(job, after - before)
end
-- One poke at the NPC and one purchase pass. Returns 'stop' when nothing more can be done
-- (no NPC, wrong shop, no answer), nil otherwise.
local function Run_Once(job)
    local me = windower.ffxi.get_mob_by_target('me')
    if me and me.status ~= 0 then
        if me.status == 1 or me.status == 2 or me.status == 3 then   -- fighting or KO
            Warn('Not while fighting or KO.')
            return 'stop'
        end
        -- A menu or event left open (often after learning by hand) used to block every buy.
        Say('Closing the open menu first ...')
        Exit_Menu()
        me = windower.ffxi.get_mob_by_target('me')
        if me and me.status ~= 0 then
            Warn('Still stuck in a menu or busy (status ' .. tostring(me.status) .. '). Close it and try again.')
            return 'stop'
        end
    end
    local npc, why = Pick_NPC(job)
    if not npc then
        Warn(why)
        return 'stop'
    end
    job.start_gil = Gil()
    if job.saved and job.saved.currency ~= 'gil' then
        Refresh_Balances()
        if Cancelled(job) then return 'stop' end
        job.start_bal = balances[job.saved.currency]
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
    if Cancelled(job) then return 'stop' end
    if job.slot then
        Shop_Purchase(job, npc, job.slot, job.price)
    elseif job.event_menu then
        Event_Purchase(job, npc)
    elseif job.last_list then
        Warn(string.format('This is not the %s you were looking for.', job.name))
        return 'stop'
    elseif job.route then
        Warn('The NPC did not answer. Move closer and try again.')
        return 'stop'
    elseif job.saved then
        Warn(npc.name .. ' did not open a normal shop. Teach Domo its menu once: target it, //domo learn on, and buy by hand.')
        return 'stop'
    else
        Warn(npc.name .. ' did not open a normal shop. Teach Domo once: target it, //domo learn on, and buy by hand.')
        return 'stop'
    end
end
-- Keeps buying until the goal is reached, or a pass brings nothing (out of currency or space,
-- or the NPC stopped answering). A server that drops part of a burst just means another round.
local MAX_ROUNDS = 6
local function Run_Job(job)
    local goal = (job.want ~= 'fill') and job.want or nil
    local start = Have_Count(job.id)
    local rounds = 0
    for round = 1, MAX_ROUNDS do
        rounds = round
        local before = Have_Count(job.id)
        if goal then
            local remaining = goal - (before - start)
            if remaining <= 0 then break end
            job.want = remaining
        elseif round > 1 and Capacity(job.id, job.stack) <= 0 then
            break
        end
        local stopped = Run_Once(job)
        if Cancelled(job) then return end
        local gained = Settle_Count(job) - before
        if stopped == 'stop' or gained <= 0 then break end
        if goal and (Have_Count(job.id) - start) >= goal then break end
        if not goal and Capacity(job.id, job.stack) <= 0 then break end
        if round < MAX_ROUNDS then
            if goal then
                Say(string.format('Have %d of %d so far. Buying the rest ...', Have_Count(job.id) - start, goal))
            else
                Say('Room left. Buying more ...')
            end
        end
    end
    if Cancelled(job) then return end
    local total = Have_Count(job.id) - start
    if rounds > 1 or (goal and total < goal) then
        if goal and total < goal then
            Warn(string.format('Stopped at %d of %d %s (out of currency or space, or the NPC stopped answering).', total, goal, job.name))
        else
            Say(string.format('Finished: %d %s bought in %d rounds.', total, job.name, rounds))
        end
    end
end
local function Route_Saved(r)
    if r and (r.currency or r.cost) then
        local cost = tonumber(r.cost)
        return {
            currency = r.currency or 'gil',
            cost = (cost and cost > 0) and cost or nil,
            npcs = (r.npc and r.npc ~= '') and { r.npc } or nil,
        }
    end
    return nil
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
        saved = buy_data.items[key] or Route_Saved(buy_routes[key]),
        route = buy_routes[key],
    }
    buy_job = job
    buy_last = { name = item.en, want = want, nocap = job.nocap }
    Save_Last()
    coroutine.schedule(function()
        local ok, err = Run_Protected(Run_Job, job)
        if not ok then Warn('Buy error: ' .. tostring(err)) end
        if buy_job == job then buy_job = nil end
        Run_Protected(Exit_Menu)
    end, 0)
    return true
end
-- buttons / commands
-- UI Buy amount slider state: 1..80 (each 1 = a stack; 80 = fill inventory)
local buy_stack_amount = 1
local buy_announced_fill = false

function Buy_Get_Stack_Amount()
    return buy_stack_amount
end

function Buy_Set_Stack_Amount(v)
    local n = math.floor(tonumber(v) or 1)
    if n < 1 then n = 1 end
    if n > 80 then n = 80 end
    local was_fill = (buy_stack_amount >= 80)
    buy_stack_amount = n
    if n >= 80 then
        if not was_fill or not buy_announced_fill then
            buy_announced_fill = true
            Say('Buy mode set to fill inventory.')
        end
    else
        buy_announced_fill = false
    end
    return buy_stack_amount
end

function Buy_Is_Target_Saved_NPC()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Is_Npc(npc) then
        return true, nil -- no NPC targeted; allow normal Buy Repeat fallback
    end
    local name = tostring(npc.name or '')
    for _, existing in ipairs(saved_npcs) do
        if Lower(existing) == Lower(name) then
            return true, name
        end
    end
    return false, name
end

function Buy_Is_Running() return buy_job ~= nil end
function Buy_Save_Target_NPC()
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Is_Npc(npc) then
        Warn('Target an NPC first, then press Save NPC.')
        return false
    end
    local name = tostring(npc.name or '')
    if name == '' then
        Warn('The targeted NPC has no readable name.')
        return false
    end
    for _, existing in ipairs(saved_npcs) do
        if Lower(existing) == Lower(name) then
            Say(name .. ' is already in Saved NPCs.')
            return true
        end
    end
    saved_npcs[#saved_npcs + 1] = name
    if Save_Saved_Npcs() then
        Say('Saved NPC: ' .. name .. '. Target this vendor and use Buy Last, or buy an item with //domo buy.')
        return true
    end
    table.remove(saved_npcs)
    return false
end
-- UI hooks (the buttons in the Buy group call these)
function Buy_Remember_Merchant()
    return Buy_Save_Target_NPC()
end
function Buy_Load_Saved_Merchants()
    if #saved_npcs == 0 then
        Say('No remembered merchants yet. Target one and press Remember Merchant.')
        return false
    end
    Say('Remembered merchants (' .. #saved_npcs .. '):')
    for i, name in ipairs(saved_npcs) do
        Say(string.format('  %d. %s', i, name))
    end
    local ok, name = Buy_Is_Target_Saved_NPC()
    if name and ok then
        Say('Target matches the list: ' .. name .. ' - ready for Buy.')
    else
        Say('Target a remembered merchant (or stand near one) and press Buy: Start.')
    end
    return true
end
-- One button: stop if running, else start/repeat.
function Buy_Toggle()
    if Buy_Is_Running() then
        return Buy_Stop()
    end
    return Buy_Repeat_Last()
end
function Buy_Stop()
    if buy_job then
        buy_job = nil
        Say('Buying cancelled.')
    else
        Say('Nothing is being bought.')
    end
end
function Buy_Fill_Saved(item_name)
    return Buy_Start(item_name, 'fill', false)
end
function Buy_Repeat_Last()
    local ok, npc_name = Buy_Is_Target_Saved_NPC()
    if not ok then
        Warn('Unrecognised npc. Please use learn mode.')
        return false
    end
    if not buy_last then
        Say('Nothing to repeat yet. //domo buy <item> <count|fill>')
        return false
    end
    local want = buy_last.want
    if buy_stack_amount >= 80 then
        want = 'fill'
    elseif buy_stack_amount >= 1 then
        local _, item = Find_Item(buy_last.name)     -- Find_Item returns id, item
        local stack = item and Stack_Of(item) or 1
        want = buy_stack_amount * stack
    end
    return Buy_Start(buy_last.name, want, buy_last.nocap)
end
-- For the UI: what Buy Last would repeat. Returns name, "fill" / "x30", or nil.
function Buy_Last_Text()
    if not buy_last then return nil end
    return buy_last.name, (buy_last.want == 'fill') and 'fill' or ('x' .. tostring(buy_last.want))
end
function Buy_Is_Learning() return buy_learn ~= nil end
-- SIMPLE LEARN MODE:  //domo learn on
-- Target the vendor, turn Learn on, and buy what you want by hand. Domo remembers the vendor,
-- records the menu choices you make, and works out WHAT you bought and HOW MANY from what
-- arrived in your inventory. It finishes by itself a few seconds after the last item lands.
-- Then Buy: Start (or //domo buy start) repeats that purchase; the Amount slider sets how
-- many stacks (80 = fill the inventory).
local function Inventory_Counts()
    local out = {}
    local inv = windower.ffxi.get_items(0)
    if inv then
        for i = 1, (inv.max or 80) do
            local it = inv[i]
            if it and it.id and it.id > 0 and it.count and it.id ~= 65535 then
                out[it.id] = (out[it.id] or 0) + it.count
            end
        end
    end
    return out
end
local KNOWN_CURRENCIES = { 'Cruor', 'Sparks of Eminence', 'Unity Accolades' }
local function Copy_Balances()
    local t = {}
    for _, k in ipairs(KNOWN_CURRENCIES) do t[k] = balances[k] end
    return t
end
-- What did the purchase cost, and in what? Compares the wallet before and after.
local function Detect_Currency(l, units)
    local gil_drop = (l.gil or 0) - Gil()
    if gil_drop > 0 then
        return 'gil', math.max(1, math.floor(gil_drop / units + 0.5))
    end
    local best, best_drop
    for _, k in ipairs(KNOWN_CURRENCIES) do
        local was, now = l.bal and l.bal[k], balances[k]
        if was and now and was - now > 0 and (not best_drop or was - now > best_drop) then
            best, best_drop = k, was - now
        end
    end
    if best then
        return best, math.max(1, math.floor(best_drop / units + 0.5))
    end
    return nil
end
local function Finalize_Learn(l)
    buy_learn = nil
    local item = l.cand_id and res.items[l.cand_id]
    if not item then
        Warn('Nothing arrived in your inventory, so nothing was learned. Target the NPC and try again: //domo learn on')
        coroutine.schedule(function() Run_Protected(Exit_Menu) end, 0)
        return
    end
    local key = Lower(item.en)
    local units = l.cand_gain
    local route = #l.steps > 0
    local currency, cost
    Run_Protected(Refresh_Balances)
    currency, cost = Detect_Currency(l, units)
    if route then
        buy_routes[key] = { units = units, steps = l.steps, currency = currency or 'gil', cost = cost or 0, npc = l.npc }
        Save_Routes()
    end
    buy_last = { name = item.en, want = units, nocap = false }
    Save_Last()
    Say(string.format('Learned: %s x%d from %s (%s%s). Buy: Start repeats it. The Amount slider sets stacks, 80 = fill.',
        item.en, units, l.npc, route and (#l.steps .. ' menu steps') or 'normal shop',
        currency and string.format(', %s %s each', Format_Number(cost), currency) or ''))
    coroutine.schedule(function() Run_Protected(Exit_Menu) end, 0)
end
local function Learn_Poll(l)
    Run_Protected(Refresh_Balances)          -- wallet snapshot for the cost / currency check
    l.bal = Copy_Balances()
    l.gil = Gil()
    while buy_learn == l do
        coroutine.sleep(1)
        if buy_learn ~= l then return end
        if os.clock() - l.started > 300 then
            buy_learn = nil
            Warn('Learn mode timed out after 5 minutes.')
            return
        end
        local now = Inventory_Counts()
        local best_id, best_gain
        for id, n in pairs(now) do
            local gain = n - (l.before[id] or 0)
            if gain > 0 and (not best_gain or gain > best_gain) then
                best_id, best_gain = id, gain
            end
        end
        if best_id then
            if best_id ~= l.cand_id or best_gain ~= l.cand_gain then
                l.cand_id, l.cand_gain, l.cand_at = best_id, best_gain, os.clock()
            elseif os.clock() - l.cand_at >= 3 then
                Finalize_Learn(l)
                return
            end
        end
    end
end
function Buy_Learn_On()
    if buy_learn then
        Say('Already learning. Buy what you want by hand, or //domo learn off to cancel.')
        return false
    end
    if buy_job then
        Warn('Stop the running purchase first (//domo buy stop).')
        return false
    end
    local npc = windower.ffxi.get_mob_by_target('t')
    if not Is_Npc(npc) then
        Warn('Target the vendor first, then turn Learn on.')
        return false
    end
    Buy_Save_Target_NPC()
    local l = { auto = true, npc = tostring(npc.name), steps = {}, before = Inventory_Counts(), started = os.clock(), gil = Gil() }
    buy_learn = l
    Say('Learning ' .. l.npc .. '. Buy what you want by hand; Domo notices what arrives and finishes by itself. (//domo learn off cancels)')
    coroutine.schedule(function() Learn_Poll(l) end, 0)
    return true
end
function Buy_Learn_Off()
    local l = buy_learn
    if not l then
        Say('Not learning.')
        return
    end
    if l.cand_id then
        -- something already arrived: keep it. (Runs in its own coroutine: it waits on the wallet.)
        coroutine.schedule(function() Finalize_Learn(l) end, 0)
    else
        buy_learn = nil
        Say('Learn mode cancelled.')
    end
end
function Buy_Learn_Done()
    local l = buy_learn
    if not l then
        Say('Not learning. Target a vendor and use //domo learn on.')
        return
    end
    if l.auto then
        Buy_Learn_Off()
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
    Say('Buy Help:')
    Say('  1. Target a merchant and click Save NPC (or type //domo buy <item> <count|fill>).')
    Say('  2. Set the Amount slider (1 = 1 stack; 80 = fill inventory).')
    Say('  3. Click Buy Repeat to buy from a saved NPC; click Stop to cancel.')
    Say('  Unrecognised NPCs need Learn Mode: //domo buy learn <item> <units>, buy once by hand, then click Learn Done.')
    Say('  Easy teaching: target the vendor, //domo learn on, buy by hand. Then //domo buy start repeats it.')
    Say('  Commands: start | repeat | stop | list | learn on|off | sniff')
end
function Buy_Help() Usage() end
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
function Buy_List() List_Saved() end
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
        if a3 == 'on' or a3 == 'start' then
            Buy_Learn_On()
            return
        elseif a3 == 'off' or a3 == 'cancel' then
            Buy_Learn_Off()
            return
        elseif a3 == 'status' then
            Say(buy_learn and 'Learn mode is ON.' or 'Learn mode is OFF.')
            return
        end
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
