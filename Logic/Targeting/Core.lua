-- TARGETCORE
-- Small shared helpers: Targeting_Paused, Origin_Distance, party/pet/enemy
-- predicates, claim checks, the unattackable list. No decisions are made
-- here.
-- Part of the TargetLogic split (see ../TargetLogic.lua). Code below is moved unchanged.

-- TARGETING PAUSE
-- True while TrustLogic.lua is recovering dead trusts, or while a player
-- is being brought into the party (party_join_active). Blocks new target
-- acquisition, new engagements and approaching; never touches an
-- established combat lock.
function Targeting_Paused()
-- Party_Paused() (PartyCommands.lua) covers hold, regroup, go home and rez waits.
local party_paused = Party_Paused and Party_Paused()
return (trust_recovery_paused or party_join_active or party_paused) and true or false
end
-- ORIGIN / PATHING
function Origin_Distance(x, y, z)
if type(origin_x) ~= 'number'
or type(origin_y) ~= 'number'
or type(x) ~= 'number'
or type(y) ~= 'number'
then
return math.huge
end
if type(origin_z) == 'number'
and type(z) == 'number'
and type(origin_z_tolerance) == 'number'
and math.abs(z - origin_z) > origin_z_tolerance
then
return math.huge
end
return math.sqrt(
(x - origin_x)^2 +
(y - origin_y)^2
)
end

-- UNATTACKABLE TRACKING
unattackable_until = {}
function Is_Unattackable(id)
local until_time = id and unattackable_until[id]
if not until_time then
return false
end
if os.clock() >= until_time then
unattackable_until[id] = nil
return false
end
return true
end
windower.register_event('incoming text', function(original)
if not Start_Engine or not original then
return
end
if string.find(original, '[Domo DEBUG]', 1, true) then
return
end
if not string.find(
original,
'You cannot attack that target',
1,
true
) then
return
end
local target = windower.ffxi.get_mob_by_target('t')
if Debug and Debug.enabled then
local player = windower.ffxi.get_player()
Debug.Log('!!! FFXI REJECTED ATTACK !!!')
Debug.Log('Message: ' .. tostring(original))
Debug.Target('TARGET WHEN ATTACK WAS REJECTED', target)
Debug.State('STATE WHEN ATTACK WAS REJECTED')
Debug.Log(string.format(
'REJECTION STATE | player_status=%s managed=%s locked=%s engage_sent=%s combat_started=%s',
tostring(player and player.status),
tostring(managed_target_id),
tostring(combat_locked_target_id),
tostring(engage_sent_target_id),
tostring(combat_started)
))
end
if not target or not target.id then
return
end
-- A rejected attack against the player or a party member is always
-- invalid, even if a transient status update made combat_started true.
-- Clear that bad lock so Target_Monitor cannot keep retrying /attack on it.
local player = windower.ffxi.get_player()
local is_player_or_party = (player and target.id == player.id)
    or Is_Party_Member(target.id)
    or Is_Player_Pet(target)
if target.id == combat_locked_target_id then
    if is_player_or_party or not combat_started then
        Debug.Target(
            is_player_or_party
                and 'ATTACK REJECTED - INVALID PLAYER/PARTY/PET LOCK - CLEARING'
                or 'ATTACK REJECTED BEFORE COMBAT - CLEARING LOCK',
            target
        )
        unattackable_until[target.id] = os.clock() + 20
        Clear_Combat_Target()
    end
else
    -- A rejection for a different target must not affect the
    -- existing combat lock.
    unattackable_until[target.id] = os.clock() + 20
end
end)

function Is_Targetable_Monster(name)
if not name then
return false
end
local config = targeting or {}
local monsters = config.monsters or {}
local wanted_name = string.lower(name)
for _, monster in ipairs(monsters) do
if type(monster) == 'string'
and wanted_name == string.lower(monster)
then
return true
end
end
return false
end

-- PARTY / TRUST HELPERS
function Is_Party_Member(actor_id)
if not actor_id then
return false
end
local party = windower.ffxi.get_party()
if not party then
return false
end
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
local id = m and ((m.mob and m.mob.id) or m.id)
if id == actor_id then
return true
end
end
return false
end
function Is_Solo_Leader()
if not settings or settings.assist ~= '' then
return false
end
local party = windower.ffxi.get_party()
if not party then
return true
end
for _, key in ipairs({'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m and (not m.mob or not m.mob.is_npc) then
return false
end
end
return true
end
function Get_Party_Claim_Ids()
local ids = {}
local party = windower.ffxi.get_party()
if not party then
return ids
end
local player = windower.ffxi.get_player()
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
local id = m and ((m.mob and m.mob.id) or m.id)
if id and (not player or id ~= player.id) then
ids[id] = true
end
end
return ids
end

-- PLAYER PET / LUOPAN FILTER
--
-- Windower exposes a player's active pet through pet_index on that
-- player's mob entry. Compare pet_index to the candidate mob's INDEX,
-- not its server ID. This is ownership-based, not name/job-based, so
-- it covers Luopans, wyverns, avatars/spirits, BST pets, automatons,
-- and other active pets when Windower exposes their owner relationship.
--
-- Scan the main party and both alliance parties. Alliance members matter
-- because their pets can appear in the same mob array and must not become
-- autotarget candidates either.
function Is_Player_Pet(mob)
if not mob or not mob.index then
return false
end
local party = windower.ffxi.get_party()
if not party then
return false
end
local owner_slots = {
'p0', 'p1', 'p2', 'p3', 'p4', 'p5',
'a10', 'a11', 'a12', 'a13', 'a14', 'a15',
'a20', 'a21', 'a22', 'a23', 'a24', 'a25',
}
for _, key in ipairs(owner_slots) do
local member = party[key]
if member then
-- member.mob is normally populated for visible members.
-- Fall back to the live mob table when only the member ID
-- is available (for example, after party data refreshes).
local owner_mob = member.mob
if not owner_mob or not owner_mob.pet_index then
local owner_id = (owner_mob and owner_mob.id) or member.id
if owner_id then
local live_owner_mob = windower.ffxi.get_mob_by_id(owner_id)
if live_owner_mob and live_owner_mob.pet_index then
owner_mob = live_owner_mob
end
end
end
local pet_index = owner_mob and owner_mob.pet_index
if pet_index and pet_index > 0 and pet_index == mob.index then
return true
end
end
end
return false
end
-- TARGET LEGITIMACY
function Is_Legitimate_Target(mob, expected_name, party_ids, already_engaged)
if not mob
or Is_Player_Pet(mob)
or not mob.valid_target
or type(mob.hpp) ~= 'number'
or mob.hpp <= 0
then
return false
end
-- Enforce the origin boundary when an origin is configured.
-- Camp Mode leaders may discover targets outside camp (pull range).
if origin_x and not (Camp_Skip_Origin_For_Discovery and Camp_Skip_Origin_For_Discovery()) then
if type(mob.x) ~= 'number'
or type(mob.y) ~= 'number'
or type(mob.z) ~= 'number'
or type(origin_radius) ~= 'number'
then
return false
end
if Origin_Distance(mob.x, mob.y, mob.z) > origin_radius then
return false
end
end
local player = windower.ffxi.get_player()
if (player and mob.id == player.id)
or Is_Party_Member(mob.id)
or Is_Unattackable(mob.id)
then
return false
end
-- Legitimate ownership:
--   * Unclaimed target
--   * Claimed by the player
--   * Claimed by a party member
local ours =
mob.claim_id == 0
or (player and mob.claim_id == player.id)
or (party_ids and mob.claim_id and party_ids[mob.claim_id])
if expected_name then
return string.lower(mob.name or '') ==
string.lower(expected_name) and not not ours
end
if ours then
return true
end
-- Preserve an existing target while the player is engaged.
-- This does not make unrelated targets valid for fresh selection.
if already_engaged
and player
and player.status == 1
then
return true
end
-- Being on the autotarget whitelist does not override claim rules.
return false
end

-- NM / show-ID helper: "Goblin" or "Goblin [1847392]" when show_mob_id is on.
function Format_Mob_Name(mob)
    if not mob or not mob.name then
        return 'Unknown'
    end
    if settings and settings.show_mob_id and mob.id then
        return string.format('%s [%d]', mob.name, mob.id)
    end
    return mob.name
end

-- NM Hunt (addon-loaded; does NOT need //domo start).
-- Known PH (ID)  → "PH selected! Engaging the PH of …" + run-in /attack
-- Known NM (name) → "NM TARGETED!" + run-in /attack
-- Players → easter-egg line (no engage)
-- Cities → silent (no spam)
-- Chase stuck > 10s without closing range / damage → stop follow
local nm_hunt_last_id = nil
local nm_hunt_engage_id = nil
local nm_hunt_special_announced = nil  -- once per id (fixes double NM line)
local nm_hunt_started = false
local nm_chase = {
    id = nil,
    start = nil,
    start_dist = nil,
    start_hpp = nil,
}

local function NM_Hunt_In_City()
    if Cleanup_In_City then
        return Cleanup_In_City() and true or false
    end
    return false
end

local function NM_Hunt_Is_Player(mob)
    if not mob or not mob.id then
        return false
    end
    if mob.is_npc then
        return false
    end
    -- spawn_type 1 = PC in many builds; also reject if clearly a player name slot
    if mob.spawn_type and mob.spawn_type == 1 and not mob.is_npc then
        return true
    end
    if not mob.is_npc and mob.spawn_type ~= 16 then
        -- not a monster; treat non-NPC without monster spawn as player/NPC
        local player = windower.ffxi.get_player()
        if player and mob.id ~= player.id and not (Is_Party_Member and Is_Party_Member(mob.id)) then
            -- party members / trusts handled separately; plain other PC:
            if mob.spawn_type == 1 or mob.spawn_type == 13 then
                return true
            end
        end
        if player and mob.id ~= player.id and not mob.is_npc and (mob.race or 0) > 0 then
            return true
        end
    end
    return false
end

local function NM_Hunt_Dist(mob)
    if mob and type(mob.distance) == 'number' and mob.distance >= 0 then
        return math.sqrt(mob.distance)
    end
    return 99
end

local function NM_Hunt_Should_Chase(mob)
    if not mob or not mob.id then
        return false
    end
    if Is_Known_PH and Is_Known_PH(mob.id) then
        return true
    end
    if Is_Known_NM_Name and Is_Known_NM_Name(mob.name) then
        return true
    end
    return false
end

local function NM_Hunt_Clear_Chase()
    nm_chase.id = nil
    nm_chase.start = nil
    nm_chase.start_dist = nil
    nm_chase.start_hpp = nil
end

local function NM_Hunt_Stop_Follow()
    pcall(function()
        windower.ffxi.follow() -- clear native auto-follow
    end)
    pcall(function()
        windower.ffxi.follow(0)
    end)
    -- Kill residual run from follow toward a now-dead mob
    pcall(function()
        windower.send_command('setkey numpad8 down; wait 0.05; setkey numpad8 up')
    end)
end

local function NM_Hunt_Begin_Chase(mob)
    if not mob or not mob.id then
        return
    end
    nm_chase.id = mob.id
    nm_chase.start = os.clock()
    nm_chase.start_dist = NM_Hunt_Dist(mob)
    nm_chase.start_hpp = (type(mob.hpp) == 'number' and mob.hpp) or 100
end

local function NM_Hunt_Check_Stuck(mob)
    if not nm_chase.id or not nm_chase.start or not mob or mob.id ~= nm_chase.id then
        return
    end
    local dist = NM_Hunt_Dist(mob)
    local hpp = (type(mob.hpp) == 'number' and mob.hpp) or nm_chase.start_hpp or 100
    -- Progress: closed range or damaged the mob
    if dist < 3.5 or (nm_chase.start_hpp and hpp < nm_chase.start_hpp) then
        NM_Hunt_Clear_Chase()
        return
    end
    if os.clock() - nm_chase.start >= 10 then
        NM_Hunt_Stop_Follow()
        windower.add_to_chat(207, '[Domo] Stuck timeout (10s) — stopped following, move manually!')
        NM_Hunt_Clear_Chase()
    end
end

function NM_Hunt_Announce_Current()
    -- Force a re-eval of current <t> (used when toggling NM Hunt ON).
    nm_hunt_last_id = nil
    nm_hunt_special_announced = nil
end

-- Direct engage. Does not use Engage_Target() so Semi-Auto still works.
-- kind: 'ph' | 'nm'
function NM_Hunt_Engage(mob, kind)
    if not mob or not mob.id then
        return false
    end
    if type(mob.hpp) == 'number' and mob.hpp <= 0 then
        return false
    end
    local player = windower.ffxi.get_player()
    if player and player.status == 1 then
        if combat_locked_target_id == nil and managed_target_id == nil then
            combat_locked_target_id = mob.id
            managed_target_id = mob.id
        end
        return false
    end
    if nm_hunt_engage_id == mob.id then
        return false
    end
    nm_hunt_engage_id = mob.id

    -- One special line per id (avoids double "NM TARGETED!")
    if nm_hunt_special_announced ~= mob.id then
        nm_hunt_special_announced = mob.id
        if kind == 'nm' then
            windower.add_to_chat(2, string.format(
                '[Domo] NM TARGETED!  %s  (ID: %d)',
                tostring(mob.name),
                mob.id
            ))
        else
            local info = Known_PH_Info and Known_PH_Info(mob.id)
            local nm_label = (info and info.nm) or mob.name or 'PH'
            windower.add_to_chat(2, string.format(
                '[Domo] PH selected! Engaging the PH of %s!  (%s, ID: %d)',
                nm_label,
                tostring(mob.name),
                mob.id
            ))
        end
    end

    if Select_Target_By_Id then
        Select_Target_By_Id(mob)
    end
    if mob.index and windower.ffxi.follow then
        windower.ffxi.follow(mob.index)
    end
    windower.send_command('input /attack on')
    windower.send_command('input /lockon')

    combat_locked_target_id = mob.id
    managed_target_id = mob.id
    engage_sent_target_id = mob.id
    NM_Hunt_Begin_Chase(mob)
    return true
end

function NM_Hunt_Handle_Special(mob)
    if not mob or not mob.id then
        return
    end
    if Is_Known_PH and Is_Known_PH(mob.id) then
        NM_Hunt_Engage(mob, 'ph')
        return
    end
    if Is_Known_NM_Name and Is_Known_NM_Name(mob.name) then
        NM_Hunt_Engage(mob, 'nm')
    end
end

function NM_Hunt_Engage_PH(mob)
    return NM_Hunt_Engage(mob, 'ph')
end

local function NM_Hunt_Tick()
    if not settings or not settings.show_mob_id then
        nm_hunt_last_id = nil
        nm_hunt_engage_id = nil
        nm_hunt_special_announced = nil
        NM_Hunt_Clear_Chase()
        return
    end

    -- Cities: no NM hunt spam (and no auto-engage).
    if NM_Hunt_In_City() then
        nm_hunt_last_id = nil
        return
    end

    local t = windower.ffxi.get_mob_by_target('t')
    local id = t and t.id or nil

    if id == nm_hunt_last_id then
        -- Dead / despawned chase target → stop running immediately
        local dead = (not t or not id or (type(t.hpp) == 'number' and t.hpp <= 0))
        if dead and nm_hunt_engage_id then
            NM_Hunt_Stop_Follow()
            NM_Hunt_Clear_Chase()
            nm_hunt_engage_id = nil
            return
        end
        if id and t and NM_Hunt_Should_Chase(t) then
            local player = windower.ffxi.get_player()
            -- Also stop if we were chasing this id and it just died while still targeted
            if type(t.hpp) == 'number' and t.hpp <= 0 then
                NM_Hunt_Stop_Follow()
                NM_Hunt_Clear_Chase()
                nm_hunt_engage_id = nil
                return
            end
            if player and player.status ~= 1 and nm_hunt_engage_id == id then
                local dist = NM_Hunt_Dist(t)
                if dist > 2.5 and t.index and windower.ffxi.follow then
                    windower.ffxi.follow(t.index)
                end
                if dist <= 5 then
                    windower.send_command('input /attack on')
                end
            end
            NM_Hunt_Check_Stuck(t)
        elseif nm_hunt_engage_id then
            -- Lost valid chase target
            NM_Hunt_Stop_Follow()
            NM_Hunt_Clear_Chase()
            nm_hunt_engage_id = nil
        end
        return
    end

    nm_hunt_last_id = id
    if id ~= nm_hunt_engage_id then
        if nm_hunt_engage_id then
            NM_Hunt_Stop_Follow()
        end
        nm_hunt_engage_id = nil
        nm_hunt_special_announced = nil
        NM_Hunt_Clear_Chase()
    end
    if not t or not t.name or not t.id then
        return
    end

    -- Player easter egg (outside cities — cities already returned).
    if NM_Hunt_Is_Player(t) then
        local player = windower.ffxi.get_player()
        if player and t.id == player.id then
            return
        end
        windower.add_to_chat(2, string.format(
            "[Domo] %s: %d selected. That's a Player. You can't fight them even if you wanted to.",
            tostring(t.name),
            t.id
        ))
        return
    end

    -- Known PH/NM: only the special line (PH selected / NM TARGETED!), not the plain Targeting line.
    local special = false
    if Is_Known_PH and Is_Known_PH(t.id) then
        special = true
    elseif Is_Known_NM_Name and Is_Known_NM_Name(t.name) then
        special = true
    end
    if not special then
        windower.add_to_chat(2, string.format('[Domo] Targeting: %s, ID: %d', t.name, t.id))
    end
    NM_Hunt_Handle_Special(t)
end

function Start_NM_Hunt_Monitor()
    if nm_hunt_started then
        return
    end
    nm_hunt_started = true
    coroutine.schedule(function()
        while true do
            pcall(NM_Hunt_Tick)
            coroutine.sleep(0.25)
        end
    end, 1)
    windower.register_event('zone change', function()
        nm_hunt_last_id = nil
        nm_hunt_engage_id = nil
        nm_hunt_special_announced = nil
        NM_Hunt_Clear_Chase()
        NM_Hunt_Stop_Follow()
    end)
end
