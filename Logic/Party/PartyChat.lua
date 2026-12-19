-- ============================================================================
-- PartyChat.lua
-- Party chat queue, rate-limiting, deduplication, and command allowlist.
-- ============================================================================
-- PARTYCOMMANDS
-- Everything that lets other players (or you, via //domo) manage the party:
--   * "chicken nuggets": tell Domo the phrase and it pauses pulls, invites
--     you, level-syncs the party and resummons trusts minus the slots you need.
--   * //domo join <name> | cancel, //domo sync <name> | off
-- Add new party commands in Party_Command() / Party_Command_Help() at the
-- bottom. Shared trust helpers (Get_Living_Trusts, Has_Level_Sync,
-- Request_Own_Status, Set_Level_Sync, Clear_Level_Sync, Get_Party_Member_Job)
-- come from TrustLogic.lua, which loads first.
-- Party chat queue: FFXI rejects multiple /p lines in the same tick
-- ("A command error occurred"). Space them out, dedupe, and only allow
-- lines that other Domo clients need as commands — no status spam.
local party_say_q = {}
local party_say_running = false
local PARTY_SAY_GAP = 1.6
local party_say_last_line = nil
local party_say_last_at = 0
-- Only command phrases other Domo clients need. Status prose stays local.
local function Party_Say_Allowed(msg)
    local m = msg:lower()
    if m == "i'm the leader" or m == "im the leader" then return true end
    if m:find('^the leader is ') then return true end
    if m:find('^set [%a]+ ') then return true end
    if m == 'trust check' then return true end
    if m == 'start' or m == 'stop' or m == 'hold' then return true end
    if m == 'go home' or m == 'tnl' or m == 'session stats' then return true end
    if m:find('^trust dismiss ') or m:find('^trust summon ') then return true end
    if m:find('^please summon ') or m:find('^please dismiss ') then return true end
    if m:find('^sync ') or m == 'sync off' then return true end
    if m:find(' is puller%.?$') then return true end
    if m:find('^next floor') then return true end
    -- Leader soft-reject for missing trust (short, actionable).
    if m:find("^sorry, don't have ") or m:find('^sorry, dont have ') then return true end
    -- Configured join phrase (e.g. chicken nuggets) — exact match only.
    local jp = (Get_Join_Phrase and Get_Join_Phrase()) or 'chicken nuggets'
    if jp and m == tostring(jp):lower() then return true end
    return false
end
function Party_Say(msg)
    if not msg or msg == '' then
        return
    end
    msg = tostring(msg)
    -- Never put addon/bot branding in party chat.
    msg = msg:gsub('%[Domo%]', ''):gsub('%[domo%]', '')
    msg = msg:gsub('[Dd]omo%s*', '')
    msg = msg:gsub('[Bb]otting', ''):gsub('[Bb]ot%s+', '')
    msg = msg:gsub('%s+', ' '):match('^%s*(.-)%s*$') or ''
    if msg == '' then
        return
    end
    if not Party_Say_Allowed(msg) then
        -- Local echo only — do not spam party.
        windower.add_to_chat(2, '[Domo] (local) ' .. msg)
        return
    end
    -- Drop exact duplicate if still in queue or sent within the gap window.
    if party_say_last_line == msg and (os.clock() - (party_say_last_at or 0)) < PARTY_SAY_GAP then
        return
    end
    for _, queued in ipairs(party_say_q) do
        if queued == msg then
            return
        end
    end
    party_say_q[#party_say_q + 1] = msg
    if party_say_running then
        return
    end
    party_say_running = true
    coroutine.schedule(function()
        while #party_say_q > 0 do
            local line = table.remove(party_say_q, 1)
            party_say_last_line = line
            party_say_last_at = os.clock()
            windower.send_command('input /p ' .. line)
            if #party_say_q > 0 then
                coroutine.sleep(PARTY_SAY_GAP)
            end
        end
        party_say_running = false
    end, 0.2)
end
-- Alias used by Camp/Limbus helpers.
function Party_Chat(msg)
    Party_Say(msg)
end
