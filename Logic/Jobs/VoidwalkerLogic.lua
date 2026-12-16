--[[
Voidwalker mode for Domo.

Adapted from the VoidWalker addon (Windower 4) by Garyfromwork of Asura:
the "N yalms <direction>" hint parsing, facing the hinted direction, the marker
distance, running toward the target, the anti-stuck check and the NM-spawn stop
all come from that addon's mechanics.

Original copyright and license (retained as the license requires):

Copyright © 2020, Garyfromwork of Asura
All rights reserved.

Updated: 04/27/2026

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
      notice, this list of conditions and the following disclaimer in the
      documentation and/or other materials provided with the distribution.
    * Neither the name of DistancePlus nor the
      names of its contributors may be used to endorse or promote products
      derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL Sammeh BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
]]

-- HOW IT WORKS
--  * Resting (/heal) makes the game print a hint such as "45 yalms west". Domo reads
--    it, turns your character to face that way, and (Navigate ON) runs toward it.
--  * While you move, Domo sends /heal to ping again, as often as the table says:
--        no ping yet ............ every 10 s
--        ping received ........... every 5 s
--        within 100 yalms ........ every 2 s
--        under 30 yalms .......... every 2 movement steps
--    "Remaining" is the last hinted distance minus how far you have moved since.
--  * Chat shows the tier (when the hint says it), the direction, the distance and
--    how far you have travelled. An on-screen box shows the same.
--  * Never more than one /heal at a time, and none while you are fighting, casting,
--    resting, or Domo has a target locked.
--  * The mode turns itself off when the thing you tracked dies. Turning it off
--    stops running and cancels every pending Voidwalker action.
--
--   //domo vw [on|off]        mode on/off
--   //domo vw nav [on|off]    Domo runs toward the target (default ON)
--   //domo vw status          show what it knows
--   //domo vw step <yalms>    yalms per "step" for the under-30 rule (default 1.0)
--   //domo vw tier <pattern>  Lua pattern for the tier in the hint line (1 capture)

voidwalker_on = false

local STEP_YALMS = 1.0
local STUCK_CHECK_SECONDS = 4.5
local STUCK_MIN_YALMS = 1.0
local ARRIVE_YALMS = 0.5
local MIN_HEAL_GAP = 1.0        -- never two /heal commands closer than this
local REST_NO_HINT_SECONDS = 4  -- sitting this long with no hint: stand up again
local REPORT_SECONDS = 10

-- Directions as the original addon maps them to turn/run angles (radians).
local DIR_ANGLES = {
    east = 0,
    west = math.pi,
    north = 3 * math.pi / 2,
    south = math.pi / 2,
    southeast = math.pi / 4,
    northeast = 7 * math.pi / 4,
    northwest = 5 * math.pi / 4,
    southwest = 3 * math.pi / 4,
}

local state = {}
local token = 0          -- bumped on every on/off; old loops see a new token and stop
local box = nil          -- on-screen text box (texts library)

local function Say(msg)
    windower.add_to_chat(8, '[Domo] Voidwalker: ' .. msg)
end

local function Dist3(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function Me()
    return windower.ffxi.get_mob_by_target('me')
end

local function Reset_State()
    state = {
        last_pos = nil, last_move_at = 0, traveled = 0, since_heal = 0,
        marker = nil,
        ping_dist = nil, ping_dir = nil, ping_angle = nil, ping_pos = nil, ping_tier = nil,
        last_heal_at = -999, heal_pending_until = 0, rested_at = nil, got_hint = false,
        running = false, stuck_pos = nil, stuck_at = 0, last_report = 0,
        fight_id = nil, last_line = '',
    }
end
Reset_State()

-- WHEN TO PING ---------------------------------------------------------------

-- Returns 'time', seconds   or   'steps', number of steps.
function Voidwalker_Cadence(remaining)
    if remaining == nil then
        return 'time', 10
    elseif remaining >= 100 then
        return 'time', 5
    elseif remaining >= 30 then
        return 'time', 2
    end
    return 'steps', 2
end

local function Remaining(me)
    if not state.ping_dist or not state.ping_pos or not me then
        return nil
    end
    return math.max(0, state.ping_dist - Dist3(me, state.ping_pos))
end

-- TIER -----------------------------------------------------------------------

local TIER_PATTERNS = { 'tier%s*(%d+)', 'tier%s*([ivx]+)', 'rank%s*(%d+)' }

local function Tier_From_Text(text)
    local custom = settings and settings.vw_tier_pattern
    if custom and custom ~= '' then
        local ok, t = pcall(string.match, text, custom)
        if ok and t then
            return t
        end
    end
    for _, pat in ipairs(TIER_PATTERNS) do
        local t = text:match(pat)
        if t then
            return t
        end
    end
    return nil
end

-- ON-SCREEN BOX ----------------------------------------------------------------

local function Box_Show(on)
    if on and not box then
        local ok, texts = pcall(require, 'texts')
        if ok and texts then
            local ok2, b = pcall(texts.new, '${line}', {
                pos = { x = -300, y = 60 },
                text = { font = 'Arial', size = 12 },
                flags = { right = true },
            })
            if ok2 then box = b end
        end
    end
    if box then
        pcall(function() box:visible(on and true or false) end)
    end
end

local function Box_Update(me)
    if not box then
        return
    end
    local rem = Remaining(me)
    local marker = (state.marker and me) and Dist3(me, state.marker) or 0
    local line = string.format('VW  moved %.1f  marker %.1f', state.traveled, marker)
    if state.ping_dist then
        line = line .. string.format('  ping %d %s  left %.0f', state.ping_dist, state.ping_dir or '?', rem or 0)
    end
    box.line = line
end

-- STOP / START ---------------------------------------------------------------

local function Stop_Running()
    if state.running then
        state.running = false
        pcall(windower.ffxi.run, false)
    end
end

-- Cancels everything Voidwalker started. Safe to call at any time.
local function Stop_All()
    token = token + 1
    Stop_Running()
    Reset_State()
    Box_Show(false)
end

function Voidwalker_On()
    return voidwalker_on and true or false
end

function Voidwalker_Nav_On()
    if settings and settings.vw_navigate == nil then
        return true
    end
    return settings and settings.vw_navigate and true or false
end

function Voidwalker_Nav_Set(on)
    if not settings then
        return
    end
    settings.vw_navigate = on and true or false
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    if not on then
        Stop_Running()
    end
    Say('navigate ' .. (on and 'ON (Domo runs toward the target)' or 'OFF (tracking and facing only)'))
end

-- Domo is busy with something else: stay out of its way.
local function Domo_Busy()
    return (isCasting and true) or ((isBusy or 0) > 0) or (pending_cast and true)
        or (combat_locked_target_id and true) or false
end

local Loop

function Voidwalker_Set(on, reason)
    on = on and true or false
    if on == voidwalker_on then
        return
    end
    if on then
        Stop_All()
        voidwalker_on = true
        Box_Show(true)
        local my_token = token
        coroutine.schedule(function() Loop(my_token) end, 0)
        Say('ON. Rest (/heal) or run; hints turn you toward the target'
            .. (Voidwalker_Nav_On() and ' and Domo runs there.' or '.'))
    else
        voidwalker_on = false
        Stop_All()
        Say('OFF' .. (reason and (' - ' .. reason) or '') .. '. All Voidwalker actions cancelled.')
    end
end

-- HINTS ----------------------------------------------------------------------

local function Looks_Like_Player_Chat(text)
    return text:find('^%(') or text:find('^<') or text:find('^>>') or text:find('^[%w_%-]+ : ')
end

local function Send_Heal(now)
    -- One /heal at a time: remember it until the game answers (status change) or times out.
    state.last_heal_at = now
    state.heal_pending_until = now + 2.0
    state.since_heal = 0
    windower.send_command('input /heal')
end

local function Start_Running(angle)
    if not Voidwalker_Nav_On() or Domo_Busy() then
        return
    end
    local me = Me()
    if not me then
        return
    end
    state.running = true
    state.stuck_pos = { x = me.x, y = me.y, z = me.z }
    state.stuck_at = os.clock()
    pcall(windower.ffxi.run, angle)
end

local function On_Hint(dist, dir, text)
    local angle = DIR_ANGLES[dir]
    local me = Me()
    if not angle or not me then
        return
    end
    state.got_hint = true
    state.ping_dist = tonumber(dist)
    state.ping_dir = dir
    state.ping_angle = angle
    state.ping_pos = { x = me.x, y = me.y, z = me.z }
    state.ping_tier = Tier_From_Text(text)
    -- Face the target (the original addon's turn).
    pcall(windower.ffxi.turn, angle)
    Say(string.format('%s%d yalms %s. Travelled %.1f so far.',
        state.ping_tier and ('tier ' .. string.upper(state.ping_tier) .. ': ') or '',
        state.ping_dist, dir, state.traveled))
    -- Navigate. The client needs a moment to leave the resting state (the original
    -- addon waits 1.5 s, stands up, then runs).
    if Voidwalker_Nav_On() then
        local my_token = token
        coroutine.schedule(function()
            if my_token ~= token or not voidwalker_on then return end
            local p = windower.ffxi.get_player()
            if p and p.status == 33 then
                Send_Heal(os.clock())   -- stand up (counted, so no second /heal follows it)
                coroutine.sleep(2.0)
                if my_token ~= token or not voidwalker_on then return end
            end
            Start_Running(angle)
        end, 1.5)
    end
end

windower.register_event('incoming text', function(original, modified, mode)
    if not voidwalker_on then
        return
    end
    pcall(function()
        local text = string.lower(tostring(original or ''))
        text = text:gsub('[\30\31].', ''):gsub('%c', '')
        if Looks_Like_Player_Chat(text) then
            return
        end
        local dist, dir = text:match('(%d+)%s+yalms?%s+(%a+)')
        if dist and dir and DIR_ANGLES[dir] then
            On_Hint(dist, dir, text)
            return
        end
        -- The tracked thing appeared: stop running; leave the fight to Domo / you.
        if Voidwalker_Nav_On() and state.ping_dist
            and (text:find('tears open', 1, true) or text:find('appears', 1, true)) then
            local me = Me()
            local rem = Remaining(me)
            if rem and rem < 60 then
                Stop_Running()
                Say('it has appeared. Stopped. Target it to fight.')
                local my_token = token
                coroutine.schedule(function()
                    if my_token == token and voidwalker_on then
                        windower.send_command('input /targetnpc')
                    end
                end, 2.0)
            end
        end
    end)
end)

windower.register_event('status change', function(new, old)
    if not voidwalker_on then
        return
    end
    if new == 33 then
        local me = Me()
        if me then
            state.marker = { x = me.x, y = me.y, z = me.z }
        end
        state.heal_pending_until = 0
        state.rested_at = os.clock()
    elseif old == 33 then
        state.rested_at = nil
        state.heal_pending_until = 0
    end
    if new == 1 and state.ping_dist then
        -- Fighting now: stop running; remember what we are fighting.
        Stop_Running()
        local t = windower.ffxi.get_mob_by_target('t')
        state.fight_id = t and t.id or nil
    elseif old == 1 and new ~= 1 and state.fight_id then
        local t = windower.ffxi.get_mob_by_id(state.fight_id)
        if not t or (type(t.hpp) == 'number' and t.hpp <= 0) then
            coroutine.schedule(function()
                Voidwalker_Set(false, 'the target you tracked is dead')
            end, 0)
        end
    end
end)

-- Death of what we were fighting, as soon as the game says so.
windower.register_event('action message', function(actor_id, target_id, actor_index, target_index, message_id)
    if not voidwalker_on or not state.fight_id then
        return
    end
    if (message_id == 6 or message_id == 20) and target_id == state.fight_id then
        coroutine.schedule(function()
            Voidwalker_Set(false, 'the target you tracked is dead')
        end, 0)
    end
end)

windower.register_event('zone change', function()
    if voidwalker_on then
        Stop_Running()
        local keep_token = token
        Reset_State()
        token = keep_token
    end
end)

-- MAIN LOOP ------------------------------------------------------------------

local function Tick(now)
    local me = Me()
    if not me then
        return
    end
    local player = windower.ffxi.get_player()
    local status = player and player.status or 0

    -- Distance travelled (3D, like the original) and recent-movement flag.
    if state.last_pos then
        local moved = Dist3(me, state.last_pos)
        if moved > 0.02 and moved < 25 then   -- ignore warps/teleports
            state.traveled = state.traveled + moved
            state.since_heal = state.since_heal + moved
            if moved > 0.05 then
                state.last_move_at = now
            end
        end
    end
    state.last_pos = { x = me.x, y = me.y, z = me.z }
    local moving = (now - state.last_move_at) < 0.8
    local remaining = Remaining(me)

    -- Arrived at the hinted spot: stop and ping again (the next pocket).
    if state.running and remaining and remaining <= ARRIVE_YALMS then
        Stop_Running()
        Say('arrived at the hinted spot. Pinging again.')
        if status == 0 and not Domo_Busy() and now - state.last_heal_at >= MIN_HEAL_GAP then
            Send_Heal(now)
        end
    end

    -- Anti-stuck (from the original): under 1 yalm in 4.5 s while running = blocked.
    if state.running and state.stuck_pos and now - state.stuck_at >= STUCK_CHECK_SECONDS then
        if Dist3(me, state.stuck_pos) < STUCK_MIN_YALMS then
            Stop_Running()
            windower.add_to_chat(167, '[Domo] Voidwalker: stuck on an obstacle! Running stopped.')
            windower.send_command('input /echo <call14>')
        end
        state.stuck_pos = { x = me.x, y = me.y, z = me.z }
        state.stuck_at = now
    end

    -- Sat down by our own /heal and no hint came: stand up again.
    if status == 33 and state.rested_at and not state.got_hint
        and now - state.rested_at > REST_NO_HINT_SECONDS
        and now - state.last_heal_at >= MIN_HEAL_GAP then
        state.rested_at = nil
        Send_Heal(now)
    end
    if status ~= 33 then
        state.got_hint = false
    end

    -- Ping on the schedule. Standing or running only; never in a fight, while
    -- casting, or when Domo has something locked.
    local pending = now < state.heal_pending_until
    if status == 0 and not pending and not Domo_Busy()
        and now - state.last_heal_at >= MIN_HEAL_GAP then
        local kind, value = Voidwalker_Cadence(remaining)
        local due = false
        if moving or state.running then
            if kind == 'time' then
                due = (now - state.last_heal_at) >= value
            else
                due = state.since_heal >= value * STEP_YALMS
            end
        elseif Voidwalker_Nav_On() and state.ping_dist then
            due = (now - state.last_heal_at) >= 5   -- standing after a hint: keep the chain going
        end
        if due then
            Send_Heal(now)
        end
    end

    -- Report: how far you have travelled.
    if now - state.last_report >= REPORT_SECONDS and (moving or state.running) then
        state.last_report = now
        Say(string.format('travelled %.1f yalms%s.', state.traveled,
            remaining and string.format(', about %.0f to go (%s)', remaining, state.ping_dir or '?') or ' (no ping yet)'))
    end
    Box_Update(me)
end

Loop = function(my_token)
    while my_token == token and voidwalker_on do
        pcall(Tick, os.clock())
        coroutine.sleep(0.25)
    end
end

-- COMMAND --------------------------------------------------------------------

function Voidwalker_Command(raw_args)
    local sub = raw_args[2] and string.lower(raw_args[2])
    if not sub then
        Voidwalker_Set(not voidwalker_on)
    elseif sub == 'on' then
        Voidwalker_Set(true)
    elseif sub == 'off' then
        Voidwalker_Set(false)
    elseif sub == 'nav' or sub == 'navigate' then
        local a = raw_args[3] and string.lower(raw_args[3])
        if a == 'on' then Voidwalker_Nav_Set(true)
        elseif a == 'off' then Voidwalker_Nav_Set(false)
        else Voidwalker_Nav_Set(not Voidwalker_Nav_On()) end
    elseif sub == 'step' then
        local n = tonumber(raw_args[3])
        if n and n > 0.2 and n < 10 then
            STEP_YALMS = n
            Say('one step = ' .. n .. ' yalms.')
        else
            Say('one step = ' .. STEP_YALMS .. ' yalms. //domo vw step <yalms> changes it.')
        end
    elseif sub == 'tier' then
        local pat = table.concat(raw_args, ' ', 3)
        settings.vw_tier_pattern = pat
        if Domo_Save_Player_Settings then pcall(Domo_Save_Player_Settings, true) end
        Say(pat ~= '' and ('tier pattern set to: ' .. pat) or 'tier pattern cleared (built-in patterns).')
    elseif sub == 'status' then
        local me = Me()
        local rem = Remaining(me)
        Say(string.format('%s, navigate %s, travelled %.1f yalms. Ping: %s.',
            voidwalker_on and 'ON' or 'OFF', Voidwalker_Nav_On() and 'ON' or 'OFF', state.traveled,
            state.ping_dist and string.format('%s%d yalms %s (about %.0f left)',
                state.ping_tier and ('tier ' .. state.ping_tier .. ', ') or '', state.ping_dist, state.ping_dir or '?', rem or 0)
                or 'none yet'))
    else
        Say('//domo vw [on|off] | vw nav [on|off] | vw status | vw step <yalms> | vw tier <pattern>')
    end
end
