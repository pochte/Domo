-- TODTRACKER
-- Time-of-death tracker for known NMs (the names in data/KnownPHs.lua, Known_NMs).
--
--   * When a known NM dies near you, its time of death is saved, whoever killed it
--     (you, your party, or someone else who got the claim).
--   * //domo tod                 list every tracked ToD (the UI "Show ToDs" button)
--   * //domo tod remove <name>   forget one (a partial name works if it is unique)
--   * //domo tod add [<name>]    mark an NM as killed right now (no name = your <t>);
--                                for a kill that happened out of your sight
--   * //domo tod clear           forget all of them
--   * An NM you have not killed for 72 hours drops off the list by itself.
--
-- Works whenever the addon is loaded; no //domo start and no NM Hunt needed.
-- Saved in data/known_tod.txt so it survives reloads and relogs.

TOD_EXPIRE_SECONDS = 72 * 3600

local TOD_FILE = windower.addon_path .. 'data/known_tod.txt'

-- [lowercase name] = { name = 'Serra', at = <os.time() of the kill> }
tod_list = tod_list or {}

local function Tod_Trim(s)
    return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function Tod_Chat(color, msg)
    windower.add_to_chat(color, '[Domo] ' .. msg)
end

local tod_save_warned = false
local function Tod_Save()
    local ok, f = pcall(io.open, TOD_FILE, 'w')
    if not ok or not f then
        if not tod_save_warned then
            tod_save_warned = true
            Tod_Chat(167, "Couldn't write data/known_tod.txt - ToDs will be lost on reload.")
        end
        return false
    end
    f:write('# NM time of death (epoch|name). Entries older than 72h are dropped.\n')
    for _, e in pairs(tod_list) do
        f:write(string.format('%d|%s\n', e.at, e.name))
    end
    f:close()
    return true
end

-- Drops entries older than TOD_EXPIRE_SECONDS. Returns the removed names.
function Tod_Prune()
    local now = os.time()
    local removed = {}
    for key, e in pairs(tod_list) do
        if now - e.at > TOD_EXPIRE_SECONDS then
            removed[#removed + 1] = e.name
            tod_list[key] = nil
        end
    end
    if #removed > 0 then
        Tod_Save()
    end
    return removed
end

local function Tod_Load()
    tod_list = {}
    local ok, f = pcall(io.open, TOD_FILE, 'r')
    if ok and f then
        for line in f:lines() do
            line = Tod_Trim(line)
            if line ~= '' and line:sub(1, 1) ~= '#' then
                local at, name = line:match('^(%d+)|(.+)$')
                if at and name then
                    tod_list[string.lower(name)] = { name = name, at = tonumber(at) }
                end
            end
        end
        f:close()
    end
    Tod_Prune()
end

-- "serra" -> "Serra"; uses the Known_NMs spelling when there is one.
local function Tod_Canonical_Name(typed)
    typed = Tod_Trim(typed)
    local lower = string.lower(typed)
    if Known_NMs then
        for nm, _ in pairs(Known_NMs) do
            if string.lower(nm) == lower then
                return nm
            end
        end
    end
    return (lower:gsub("(%a)([%w']*)", function(a, rest)
        return string.upper(a) .. rest
    end))
end

local function Tod_Ago(secs)
    if secs < 60 then
        return 'just now'
    end
    local h = math.floor(secs / 3600)
    local m = math.floor((secs % 3600) / 60)
    if h > 0 then
        return string.format('%dh %dm ago', h, m)
    end
    return string.format('%dm ago', m)
end

-- Records (or refreshes) a time of death. Returns true when it was new/updated.
function Tod_Record(name, when)
    name = Tod_Trim(name)
    if name == '' then
        return false
    end
    when = when or os.time()
    local key = string.lower(name)
    local old = tod_list[key]
    tod_list[key] = { name = name, at = when }
    Tod_Save()
    -- A kill can raise two death messages; only announce the first one.
    return not (old and math.abs(when - old.at) < 5)
end

function Tod_List()
    local removed = Tod_Prune()
    for _, name in ipairs(removed) do
        Tod_Chat(207, 'ToD expired (72h), removed: ' .. name)
    end
    local rows = {}
    for _, e in pairs(tod_list) do
        rows[#rows + 1] = e
    end
    if #rows == 0 then
        Tod_Chat(2, 'No NM ToDs tracked. Kill a known NM, or //domo tod add <name>.')
        return
    end
    table.sort(rows, function(a, b)
        return a.at > b.at
    end)
    local now = os.time()
    Tod_Chat(2, 'Tracked NM ToDs (newest first; dropped after 72h):')
    for _, e in ipairs(rows) do
        Tod_Chat(2, string.format(
            '  %s  -  %s  (%s)',
            e.name,
            Tod_Ago(now - e.at),
            os.date('%a %d %b %H:%M', e.at)
        ))
    end
end

-- Returns the entry for a typed name: exact match, else a unique partial match.
local function Tod_Find(query)
    local q = string.lower(Tod_Trim(query))
    if q == '' then
        return nil, 'empty'
    end
    if tod_list[q] then
        return tod_list[q]
    end
    local hits = {}
    for key, e in pairs(tod_list) do
        if key:find(q, 1, true) then
            hits[#hits + 1] = e
        end
    end
    if #hits == 1 then
        return hits[1]
    end
    if #hits > 1 then
        return nil, 'ambiguous', hits
    end
    return nil, 'none'
end

local function Tod_Remove(query)
    local e, why, hits = Tod_Find(query)
    if e then
        tod_list[string.lower(e.name)] = nil
        Tod_Save()
        Tod_Chat(3, 'ToD removed: ' .. e.name)
    elseif why == 'ambiguous' then
        local names = {}
        for _, h in ipairs(hits) do
            names[#names + 1] = h.name
        end
        Tod_Chat(167, 'More than one match: ' .. table.concat(names, ', ') .. '. Type more of the name.')
    elseif why == 'empty' then
        Tod_Chat(2, 'Usage: //domo tod remove <NM name>')
    else
        Tod_Chat(167, 'No tracked ToD matches "' .. Tod_Trim(query) .. '". //domo tod shows the list.')
    end
end

-- Entry point for //domo tod ...  args = the lowercased words, args[1] == 'tod'.
function Tod_Command(args)
    local sub = args[2]
    local rest = Tod_Trim(table.concat(args, ' ', 3))
    if not sub or sub == 'list' or sub == 'show' then
        Tod_List()
    elseif sub == 'remove' or sub == 'rm' or sub == 'del' or sub == 'delete' then
        Tod_Remove(rest)
    elseif sub == 'clear' then
        local n = 0
        for _ in pairs(tod_list) do
            n = n + 1
        end
        tod_list = {}
        Tod_Save()
        Tod_Chat(3, 'All ToDs cleared (' .. n .. ').')
    elseif sub == 'add' or sub == 'mark' or sub == 'set' then
        local name
        if rest ~= '' then
            name = Tod_Canonical_Name(rest)
        else
            local t = windower.ffxi.get_mob_by_target('t')
            name = t and t.name or ''
        end
        if not name or name == '' then
            Tod_Chat(167, 'Target the NM, or type its name: //domo tod add <NM name>')
            return
        end
        Tod_Record(name)
        Tod_Chat(3, 'ToD set to now: ' .. name)
    else
        Tod_Chat(2, '//domo tod | tod remove <name> | tod add [<name>] | tod clear')
    end
end

-- One place that records a known NM's death. Both detection routes below call
-- it, so a kill seen by both is only recorded and announced once.
local tod_noted = {}   -- mob id -> os.clock() of the last time it was recorded
local function Tod_Note_Death(mob_id, name, someone_else)
    local now = os.clock()
    if mob_id and tod_noted[mob_id] and now - tod_noted[mob_id] < 120 then
        return
    end
    if mob_id then
        tod_noted[mob_id] = now
    end
    if Tod_Record(name) then
        Tod_Chat(3, 'ToD recorded: ' .. name
            .. (someone_else and ' (someone else killed it)' or '')
            .. '  (//domo tod to see all)')
    end
end

-- Kill detection. Message 6 = "<actor> defeats <target>", 20 = "<target> falls to
-- the ground". Every known NM (Known_NMs names) that dies where you can see it
-- is recorded, whoever killed it: the time of death is what matters for the
-- respawn timer, even when someone else took the kill.
local function Tod_On_Action_Message(actor_id, target_id, actor_index, target_index, message_id)
    if message_id ~= 6 and message_id ~= 20 then
        return
    end
    local mob = target_id and windower.ffxi.get_mob_by_id(target_id)
    if not mob or not mob.name or mob.name == '' then
        return
    end
    if mob.spawn_type and mob.spawn_type ~= 16 then
        return
    end
    if not (Is_Known_NM_Name and Is_Known_NM_Name(mob.name)) then
        return
    end
    local me = windower.ffxi.get_player()
    local mine = (me and actor_id == me.id)
        or (combat_locked_target_id and combat_locked_target_id == target_id)
        or (managed_target_id and managed_target_id == target_id)
    if not mine and actor_id then
        local okp, party = pcall(Is_Party_Member, actor_id)
        if okp and party then
            mine = true
        else
            local actor = windower.ffxi.get_mob_by_id(actor_id)
            local okpet, pet = pcall(Is_Player_Pet, actor)
            mine = okpet and pet and true or false
        end
    end
    Tod_Note_Death(target_id, mob.name, not mine)
end

-- Second detection route that does not depend on any chat/packet message:
-- watch the known NMs around you and record the moment one goes from alive to
-- dead. Only an NM that was seen alive counts, so walking up to an old corpse
-- records nothing, and an NM that merely leaves your view is ignored.
local tod_alive = {}   -- mob id -> name, for known NMs seen alive
function Tod_Poll()
    if not Known_NMs then
        return
    end
    local array = windower.ffxi.get_mob_array()
    if not array then
        return
    end
    for _, mob in pairs(array) do
        if mob and mob.id and mob.name and mob.spawn_type == 16 and Known_NMs[mob.name] then
            local dead = mob.hpp == 0 or mob.status == 2 or mob.status == 3
            if not dead then
                tod_alive[mob.id] = mob.name
            elseif tod_alive[mob.id] then
                tod_alive[mob.id] = nil
                Tod_Note_Death(mob.id, mob.name, false)
            end
        end
    end
end

if not tod_events_registered then
    tod_events_registered = true
    windower.register_event('action message', function(...)
        pcall(Tod_On_Action_Message, ...)
    end)
    windower.register_event('zone change', function()
        tod_alive = {}
    end)
    -- Keep the file tidy even if you never open the list.
    coroutine.schedule(function()
        while true do
            coroutine.sleep(600)
            pcall(Tod_Prune)
        end
    end, 1)
    coroutine.schedule(function()
        while true do
            pcall(Tod_Poll)
            coroutine.sleep(1)
        end
    end, 2)
end

Tod_Load()
