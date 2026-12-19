-- ============================================================================
-- TrustedPlayers.lua
-- Private join phrase + trusted player list (settings/trusted_players.xml).
-- ============================================================================
local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end

-- TRUSTED SENDERS + JOIN PHRASE (private settings/trusted_players.xml)
--
-- File format:
--   # Domo private settings
--   phrase: your secret words
--
--   # Trusted players (one name per line)
--   PlayerOne
--   PlayerTwo
local TRUSTED_PLAYERS_PATH =
    windower.addon_path .. 'settings/trusted_players.xml'
local function Load_Trusted_And_Phrase()
    local file = io.open(TRUSTED_PLAYERS_PATH, 'r')
    if not file then
        local created_names = {}
        local seen = {}
        local default_phrase = 'chicken nuggets'
        local function add_unique_name(raw)
            local clean = tostring(raw or ''):match('^%s*(.-)%s*$') or ''
            if clean == '' then
                return
            end
            local key = string.lower(clean)
            if not seen[key] then
                seen[key] = true
                created_names[#created_names + 1] = clean
            end
        end
        -- Migrate any existing trusted names from settings.xml.
        local old_names = settings and settings.trusted_players or ''
        if type(old_names) == 'string' then
            for name in old_names:gmatch('[^,%s]+') do
                add_unique_name(name)
            end
        end
        local out_file = io.open(TRUSTED_PLAYERS_PATH, 'w')
        if not out_file then
            Say('Couldn’t create the trusted player list.')
            return created_names, default_phrase
        end
        local ok = pcall(function()
            out_file:write('# Domo private settings\n')
            out_file:write('# phrase: sets the secret join phrase (case-insensitive)\n')
            out_file:write('phrase: ' .. default_phrase .. '\n')
            out_file:write('\n')
            out_file:write('# Trusted players (one name per line)\n')
            for _, name in ipairs(created_names) do
                out_file:write(name .. '\n')
            end
        end)
        out_file:close()
        if ok then
            Say('Created a new trusted player list.')
        else
            Say('Wrote trusted player list with warnings.')
        end
        return created_names, default_phrase
    end
    local names = {}
    local seen = {}
    local phrase = nil
    for line in file:lines() do
        local trimmed = line:match('^%s*(.-)%s*$') or ''
        if trimmed ~= '' and not trimmed:match('^#') then
            local p = trimmed:match('^[Pp][Hh][Rr][Aa][Ss][Ee]%s*:%s*(.+)$')
            if p then
                local val = p:match('^%s*(.-)%s*$') or ''
                val = val:gsub('^["\'](.-)["\']$', '%1')
                val = val:match('^%s*(.-)%s*$')
                if val ~= '' then
                    phrase = val
                end
            else
                local key = string.lower(trimmed)
                if not seen[key] then
                    seen[key] = true
                    names[#names + 1] = trimmed
                end
            end
        end
    end
    file:close()
    return names, phrase
end
local trusted_players, loaded_phrase = Load_Trusted_And_Phrase()
private_join_phrase = loaded_phrase
local function Trusted_Names()
    return trusted_players
end
-- Save the trusted list + current phrase. The active data is only changed
-- after the file has been written and closed successfully.
local function Save_Trusted(list, phrase_override)
    local phrase = phrase_override or private_join_phrase or 'chicken nuggets'
    local file = io.open(TRUSTED_PLAYERS_PATH, 'w')
    if not file then
        Say('Couldn’t save the trusted player list.')
        return false
    end
   local ok, write_error = pcall(function()
        assert(file:write('# Domo private settings\n'))
        assert(file:write('# phrase: sets the secret join phrase (case-insensitive)\n'))
        assert(file:write('phrase: ' .. tostring(phrase) .. '\n'))
        assert(file:write('\n'))
        assert(file:write('# Trusted players (one name per line)\n'))
        for _, name in ipairs(list) do
            assert(file:write(name .. '\n'))
        end
    end)
    local close_ok, close_error = file:close()
    if not ok or not close_ok then
        Say('Couldn’t save the trusted player list: ' ..
            tostring(write_error or close_error or 'file write failed'))
        return false
    end
    local saved = {}
    for _, name in ipairs(list) do
        saved[#saved + 1] = name
    end
    trusted_players = saved
    private_join_phrase = phrase
    return true
end
function Party_Is_Trusted(sender)
    local list = Trusted_Names()
    if #list == 0 then
        return true
    end
    local want = string.lower(sender or '')
    for _, name in ipairs(list) do
        if string.lower(name) == want then
            return true
        end
    end
    return false
end
-- Automatically add a player to the persistent trusted list.
-- Returns true only when a new name was successfully saved.
-- auto = true for the automatic adds (party members, joiners). In "all players"
-- join mode those are skipped, so strangers who join cannot command the bot.
function Party_Add_Trusted_Player(name, auto)
    if type(name) ~= 'string' or name == '' then
        return false
    end
    if auto and Join_All_On and Join_All_On() then
        return false
    end
    local current = Trusted_Names()
    local want = string.lower(name)
    for _, existing in ipairs(current) do
        if string.lower(existing) == want then
            return false
        end
    end
    -- Build a new list instead of mutating the active list before saving.
    local list = {}
    for _, existing in ipairs(current) do
        list[#list + 1] = existing
    end
    list[#list + 1] = name
    if not Save_Trusted(list) then
        return false
    end
    Say('Added ' .. name .. ' to the trusted list.')
    return true
end
-- Automatically trust real players currently in the party.
-- Trust NPCs and our own character must be excluded by Roster().
local function Trust_Party_Players(roster)
    for _, member in ipairs(roster) do
        if not member.is_me then
            Party_Add_Trusted_Player(member.name, true)
        end
    end
end
