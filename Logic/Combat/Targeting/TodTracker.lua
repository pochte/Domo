-- TODTRACKER
-- Time-of-death tracker for known NMs (the names in Logic/Misc/KnownPHs.lua, Known_NMs).
--
--   * When an NM dies near you, its time of death is saved, whoever killed it.
--     A registered NM (Known_NMs) always counts. An NM that is NOT registered is
--     recognised by its death line in chat: ordinary monsters die as "the Goblin
--     Digger", NMs as "Bugbear Strongman" (a proper name, no "the"). English client.
--   * //domo tod                 list every tracked ToD (the UI "Show ToDs" button)
--   * //domo tod remove <name>   forget one (a partial name works if it is unique)
--   * //domo tod add [<name>]    mark an NM as killed right now (no name = your <t>);
--                                for a kill that happened out of your sight
--   * //domo tod save [<name>]    the UI "Save ToD" button: saves the time right now.
--                                No registered NM needed: uses <name>, else your target,
--                                else "Manual ToD - <zone>".
--   * //domo tod clear           forget all of them
--   * An NM you have not killed for 72 hours drops off the list by itself.
--   * ToDs are kept PER ZONE: an NM that spawns in several zones has one ToD for each,
--     so killing it in one zone does not overwrite the others.
--   * //domo tod help           list these commands (UI: NM Hunt > Command Reminder)
--
-- Works whenever the addon is loaded; no //domo start and no NM Hunt needed.
-- Saved in settings/NM_tod/known_tod.txt so it survives reloads and relogs.
TOD_EXPIRE_SECONDS = 72 * 3600
local TOD_FILE = windower.addon_path .. 'settings/NM_tod/known_tod.txt'
-- [lowercase name .. '@' .. zone id] = { name = 'Serra', at = <os.time()>, zone = 4 }
-- (zone is nil for entries saved by an older version, which have no zone.)
tod_list = tod_list or {}
local function Tod_Trim(s)
    return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end
local function Tod_Chat(color, msg)
    windower.add_to_chat(color, '[Domo] ' .. msg)
end
local function Tod_Current_Zone()
    local info = windower.ffxi.get_info()
    return info and info.zone or nil
end
local function Tod_Zone_Name(zone)
    if not zone or zone == 0 then
        return nil
    end
    return (res and res.zones and res.zones[zone] and res.zones[zone].en) or ('zone ' .. tostring(zone))
end
local function Tod_Key(name, zone)
    return string.lower(name) .. '@' .. tostring(zone or 0)
end
-- "Serra (Bibiki Bay)"
local function Tod_Label(e)
    local z = Tod_Zone_Name(e.zone)
    if z then
        return e.name .. ' (' .. z .. ')'
    end
    return e.name
end
local tod_save_warned = false
local function Tod_Save()
    local ok, f = pcall(io.open, TOD_FILE, 'w')
    if not ok or not f then
        if not tod_save_warned then
            tod_save_warned = true
            Tod_Chat(167, "Couldn't write settings/NM_tod/known_tod.txt - ToDs will be lost on reload.")
        end
        return false
    end
    f:write('# NM time of death (epoch|name|zone id). Entries older than 72h are dropped.\n')
    for _, e in pairs(tod_list) do
        f:write(string.format('%d|%s|%d\n', e.at, e.name, e.zone or 0))
    end
    f:close()
    return true
end
-- Drops entries older than TOD_EXPIRE_SECONDS. Returns the removed labels.
function Tod_Prune()
    local now = os.time()
    local removed = {}
    for key, e in pairs(tod_list) do
        if now - e.at > TOD_EXPIRE_SECONDS then
            removed[#removed + 1] = Tod_Label(e)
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
                local at, name, zone = line:match('^(%d+)|(.-)|(%d+)$')
                if not at then
                    at, name = line:match('^(%d+)|(.+)$')   -- older file: no zone
                    zone = nil
                end
                if at and name then
                    zone = tonumber(zone)
                    if zone == 0 then zone = nil end
                    tod_list[Tod_Key(name, zone)] = { name = name, at = tonumber(at), zone = zone }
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
-- Records (or refreshes) a time of death for this NM IN THIS ZONE (or the zone
-- given). Returns true when it was new/updated.
function Tod_Record(name, when, zone)
    name = Tod_Trim(name)
    if name == '' then
        return false
    end
    when = when or os.time()
    zone = zone or Tod_Current_Zone()
    local key = Tod_Key(name, zone)
    local old = tod_list[key]
    tod_list[key] = { name = name, at = when, zone = zone }
    Tod_Save()
    -- A kill can raise two death messages; only announce the first one.
    return not (old and math.abs(when - old.at) < 5)
end
function Tod_List()
    local removed = Tod_Prune()
    for _, label in ipairs(removed) do
        Tod_Chat(207, 'ToD expired (72h), removed: ' .. label)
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
            Tod_Label(e),
            Tod_Ago(now - e.at),
            os.date('%a %d %b %H:%M', e.at)
        ))
    end
end
-- Finds the entry for what you typed. Every word you type must appear in
-- "<name> <zone>" (so "serra" or "serra bibiki" both work). Exactly one match
-- is returned; several matches are returned as a list.
local function Tod_Find(query)
    local q = string.lower(Tod_Trim(query))
    if q == '' then
        return nil, 'empty'
    end
    local words = {}
    for w in q:gmatch('%S+') do
        words[#words + 1] = w
    end
    local hits = {}
    for _, e in pairs(tod_list) do
        local hay = string.lower(Tod_Label(e))
        local all = true
        for _, w in ipairs(words) do
            if not hay:find(w, 1, true) then
                all = false
                break
            end
        end
        if all then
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
        tod_list[Tod_Key(e.name, e.zone)] = nil
        Tod_Save()
        Tod_Chat(3, 'ToD removed: ' .. Tod_Label(e))
    elseif why == 'ambiguous' then
        local names = {}
        for _, h in ipairs(hits) do
            names[#names + 1] = Tod_Label(h)
        end
        table.sort(names)
        Tod_Chat(167, 'More than one match: ' .. table.concat(names, ', ') .. '. Add the zone, e.g. //domo tod remove serra bibiki.')
    elseif why == 'empty' then
        Tod_Chat(2, 'Usage: //domo tod remove <NM name> [zone]')
    else
        Tod_Chat(167, 'No tracked ToD matches "' .. Tod_Trim(query) .. '". //domo tod shows the list.')
    end
end
-- The commands for the NM / ToD part of Domo (UI: NM Hunt > Command Reminder).
function Nm_Command_Reminder()
    Tod_Chat(2, 'NM / ToD commands:')
    local lines = {
        '//domo nm                          NM Hunt on/off (prints name + ID of every <t>)',
        '//domo nm ph list [all]            known PHs of this zone (all = every zone)',
        '//domo nm ph add [<id> [NM Name]]  add a PH: 1st time session, again = saved',
        '//domo nm ph remove <id>           forget a PH you added',
        '//domo nm name list                known NM names',
        '//domo nm name add                 add your <t> as an NM: 1st time session, again = saved',
        '//domo nm name remove <name>       forget an NM you added',
        '//domo tod                         show all ToDs (one per NM per zone)',
        '//domo tod save [<name>]           save the time now (target name, else "Manual ToD - zone")',
        '//domo tod add [<name>]            same, for a kill you did not see',
        '//domo tod remove <name> [zone]    forget one (add the zone if the NM has several)',
        '//domo tod clear                   forget all ToDs',
        'ToDs drop off by themselves after 72 hours.',
    }
    for _, l in ipairs(lines) do
        Tod_Chat(207, l)
    end
end
-- Entry point for //domo tod ...  args = the lowercased words, args[1] == 'tod'.
function Tod_Command(args)
    local sub = args[2]
    local rest = Tod_Trim(table.concat(args, ' ', 3))
    if not sub or sub == 'list' or sub == 'show' then
        Tod_List()
    elseif sub == 'help' or sub == 'commands' then
        Nm_Command_Reminder()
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
    elseif sub == 'save' then
        local name
        if rest ~= '' then
            name = Tod_Canonical_Name(rest)
        else
            local t = windower.ffxi.get_mob_by_target('t')
            if t and t.name and t.name ~= '' then
                name = t.name
            else
                name = 'Manual ToD'
            end
        end
        Tod_Record(name)
        local e = tod_list[Tod_Key(name, Tod_Current_Zone())]
        Tod_Chat(3, 'ToD saved: ' .. (e and Tod_Label(e) or name) .. ' (' .. os.date('%a %d %b %H:%M') .. ')')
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
        local e = tod_list[Tod_Key(name, Tod_Current_Zone())]
        Tod_Chat(3, 'ToD set to now: ' .. (e and Tod_Label(e) or name))
    else
        Tod_Chat(2, '//domo tod | tod save [<name>] | tod remove <name> [zone] | tod add [<name>] | tod clear | tod help')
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
        local rec = tod_list[Tod_Key(name, Tod_Current_Zone())]
        Tod_Chat(3, 'ToD recorded: ' .. (rec and Tod_Label(rec) or name)
            .. (someone_else and ' (someone else killed it)' or '')
            .. '  (//domo tod to see all)')
    end
end
-- Death lines seen in chat WITHOUT "the" in front of the monster: [name] = os.clock().
-- Ordinary monsters die as "the Goblin Digger", NMs as "Bugbear Strongman".
local tod_proper = {}
local function Tod_Clean(text)
    text = tostring(text or '')
    text = text:gsub('[\30\31].', '')   -- chat colour codes
    text = text:gsub('[%c]', '')
    return Tod_Trim(text)
end
local function Tod_On_Text(original)
    local text = Tod_Clean(original)
    local target = text:match('^.+ defeats (.+)%.$') or text:match('^(.+) falls to the ground%.$')
    if not target then
        return
    end
    target = Tod_Trim(target)
    if target ~= '' and not target:lower():match('^the ') then
        tod_proper[target] = os.clock()
    end
end
-- Kill detection. Message 6 = "<actor> defeats <target>", 20 = "<target> falls to
-- the ground". Every NM that dies where you can see it is recorded, whoever
-- killed it: the time of death is what matters for the respawn timer, even
-- when someone else took the kill. Registered NMs (Known_NMs) are recorded at
-- once; any other monster is recorded when its death line in chat shows it is
-- an NM (see Tod_On_Text).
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
    if Is_Known_NM_Name and Is_Known_NM_Name(mob.name) then
        Tod_Note_Death(target_id, mob.name, not mine)
        return
    end
    -- Not registered. Skip your own pets, party members/trusts and unclaimed
    -- things such as other players' pets, then wait for the chat line.
    local okpet2, ispet = pcall(Is_Player_Pet, mob)
    if okpet2 and ispet then
        return
    end
    local okpm, ispm = pcall(Is_Party_Member, target_id)
    if okpm and ispm then
        return
    end
    if mob.claim_id ~= nil and mob.claim_id == 0 then
        return
    end
    local name = mob.name
    coroutine.schedule(function()
        coroutine.sleep(1.5)   -- the chat line and this event can arrive in either order
        local seen = tod_proper[name]
        if seen and os.clock() - seen < 10 then
            Tod_Note_Death(target_id, name, not mine)
        end
    end, 0)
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
    windower.register_event('incoming text', function(original)
        pcall(Tod_On_Text, original)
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
            coroutine.sleep(3)   -- scans the whole mob array, so keep it slow
        end
    end, 2)
end
Tod_Load()
