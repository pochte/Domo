-- USERKNOWN
-- NMs and PHs you add in-game are saved permanently in data/user_known.txt and
-- merged into Known_NMs / Known_PHs every time Domo loads (after Logic/Misc/KnownPHs.lua).
--
--   //domo nm name add              1st time: known NM for this session only
--                                   2nd time (same NM): saved permanently
--   //domo nm name remove <name>    forget one (session or saved)
--   //domo nm ph add [...]          PH ids, same one-click / two-click rule
--   //domo nm ph remove <id>
--
-- Logic/Misc/KnownPHs.lua is never edited. Entries that live there are "built in" and
-- can only be removed by editing that file. This file is per-player, so it is
-- listed in .gitignore.
--
-- File format, one entry per line:
--   NM|Bugbear Strongman
--   PH|16822427|Bugbear Strongman
local USER_KNOWN_FILE = windower.addon_path .. 'data/user_known.txt'
-- What YOU added (not the built-in lists): names -> true, ids -> NM name.
user_known_nms = user_known_nms or {}
user_known_phs = user_known_phs or {}
-- Added this session but not saved yet. Adding the same one again saves it.
user_session_nms = user_session_nms or {}   -- lowercase name -> name
user_session_phs = user_session_phs or {}   -- id -> NM name
local user_known_warned = false
local function Trim(s)
    return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end
local function User_Known_Save()
    local ok, f = pcall(io.open, USER_KNOWN_FILE, 'w')
    if not ok or not f then
        if not user_known_warned then
            user_known_warned = true
            windower.add_to_chat(167, "[Domo] Couldn't write data/user_known.txt - your additions will be lost on reload.")
        end
        return false
    end
    f:write('# NMs and PHs added in-game (//domo nm name add / nm ph add). Safe to edit.\n')
    f:write('# NM|<exact NM name>\n# PH|<mob id>|<NM name>\n')
    local names = {}
    for name in pairs(user_known_nms) do
        names[#names + 1] = name
    end
    table.sort(names)
    for _, name in ipairs(names) do
        f:write('NM|' .. name .. '\n')
    end
    local ids = {}
    for id in pairs(user_known_phs) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        f:write(string.format('PH|%d|%s\n', id, user_known_phs[id]))
    end
    f:close()
    return true
end
local function Merge_NM(name)
    Known_NMs = Known_NMs or {}
    if not Known_NMs[name] then
        Known_NMs[name] = { note = 'added in-game' }
    end
end
local function Merge_PH(id, nm)
    Known_PHs = Known_PHs or {}
    if not Known_PHs[id] then
        Known_PHs[id] = { nm = nm, note = 'added in-game' }
    end
end
function User_Known_Load()
    user_known_nms = {}
    user_known_phs = {}
    local ok, f = pcall(io.open, USER_KNOWN_FILE, 'r')
    if not ok or not f then
        return
    end
    for line in f:lines() do
        line = Trim(line)
        if line ~= '' and line:sub(1, 1) ~= '#' then
            local name = line:match('^NM|(.+)$')
            if name then
                name = Trim(name)
                user_known_nms[name] = true
                Merge_NM(name)
            else
                local id, nm = line:match('^PH|(%d+)|(.*)$')
                if id then
                    id = tonumber(id)
                    nm = Trim(nm)
                    if nm == '' then
                        nm = 'PH'
                    end
                    user_known_phs[id] = nm
                    Merge_PH(id, nm)
                end
            end
        end
    end
    f:close()
end
-- Returns:
--   'session'  first add: known for this session only, add again to save it
--   'saved'    second add (or already pending): saved permanently
--   'have'     already saved earlier
--   'builtin'  already in Logic/Misc/KnownPHs.lua, nothing to do
function User_Known_Add_NM(name)
    name = Trim(name)
    if name == '' then
        return nil
    end
    local lower = string.lower(name)
    for have in pairs(user_known_nms) do
        if string.lower(have) == lower then
            return 'have'
        end
    end
    if user_session_nms[lower] then
        local saved_name = user_session_nms[lower]
        user_session_nms[lower] = nil
        user_known_nms[saved_name] = true
        Merge_NM(saved_name)
        User_Known_Save()
        return 'saved'
    end
    if Is_Known_NM_Name and Is_Known_NM_Name(name) then
        return 'builtin'
    end
    user_session_nms[lower] = name
    Merge_NM(name)
    return 'session'
end
-- Same return values, for a PH id.
function User_Known_Add_PH(id, nm)
    id = tonumber(id)
    if not id then
        return nil
    end
    nm = Trim(nm)
    if nm == '' then
        nm = 'PH'
    end
    if user_known_phs[id] then
        return 'have'
    end
    if user_session_phs[id] then
        if nm ~= 'PH' then
            user_session_phs[id] = nm
        end
        user_known_phs[id] = user_session_phs[id]
        user_session_phs[id] = nil
        Known_PHs[id] = { nm = user_known_phs[id], note = 'added in-game' }
        User_Known_Save()
        return 'saved'
    end
    if Known_PHs and Known_PHs[id] then
        return 'builtin'
    end
    user_session_phs[id] = nm
    Merge_PH(id, nm)
    return 'session'
end
-- Removes an NM you added, saved or session-only (case-insensitive). Returns the
-- removed name, or nil plus 'builtin' / 'none'.
function User_Known_Remove_NM(name)
    name = string.lower(Trim(name))
    if name == '' then
        return nil, 'none'
    end
    if user_session_nms[name] then
        local had = user_session_nms[name]
        user_session_nms[name] = nil
        if Known_NMs then
            Known_NMs[had] = nil
        end
        return had
    end
    for have in pairs(user_known_nms) do
        if string.lower(have) == name then
            user_known_nms[have] = nil
            if Known_NMs then
                Known_NMs[have] = nil
            end
            User_Known_Save()
            return have
        end
    end
    if Is_Known_NM_Name and Is_Known_NM_Name(name) then
        return nil, 'builtin'
    end
    return nil, 'none'
end
-- Returns the id and its NM name, or nil plus 'builtin' / 'none'.
function User_Known_Remove_PH(id)
    id = tonumber(id)
    if not id then
        return nil, 'none'
    end
    if user_session_phs[id] then
        local nm = user_session_phs[id]
        user_session_phs[id] = nil
        if Known_PHs then
            Known_PHs[id] = nil
        end
        return id, nm
    end
    if user_known_phs[id] then
        local nm = user_known_phs[id]
        user_known_phs[id] = nil
        if Known_PHs then
            Known_PHs[id] = nil
        end
        User_Known_Save()
        return id, nm
    end
    if Known_PHs and Known_PHs[id] then
        return nil, 'builtin'
    end
    return nil, 'none'
end
-- Chat feedback for the add commands / buttons. kind = 'NM' or 'PH'.
function User_Known_Report(kind, label, result)
    if result == 'session' then
        windower.add_to_chat(3, string.format(
            '[Domo] %s added for this session: %s. Add it again to save it permanently.', kind, label))
    elseif result == 'saved' then
        windower.add_to_chat(3, string.format(
            '[Domo] %s saved permanently: %s (data/user_known.txt)', kind, label))
    elseif result == 'have' then
        windower.add_to_chat(207, string.format('[Domo] %s already saved: %s', kind, label))
    elseif result == 'builtin' then
        windower.add_to_chat(207, string.format('[Domo] %s already known (built in): %s', kind, label))
    end
end
User_Known_Load()
