--Domo Lua--
require('chat')
require('logger')
require('tables')
config = require('config')
res = require('resources')
packets = require('packets')
-- Yield-safe pcall. Lua 5.1 cannot coroutine.sleep inside a plain pcall (it fails
-- with "attempt to yield across metamethod/C-call boundary"). Use this instead of
-- pcall for anything that waits. Returns true, ... or false, error like pcall.
do
    local protected = setmetatable({}, { __mode = 'k' })
    local real_sleep = coroutine.sleep
    coroutine.sleep = function(seconds)
        local co = coroutine.running()
        if co and protected[co] then
            return coroutine.yield(seconds or 0)
        end
        return real_sleep(seconds)
    end
    function Yield_Safe_Pcall(fn, ...)
        local co = coroutine.create(fn)
        protected[co] = true
        local res = { coroutine.resume(co, ...) }
        while res[1] and coroutine.status(co) ~= 'dead' do
            coroutine.sleep(tonumber(res[2]) or 0)
            res = { coroutine.resume(co) }
        end
        return unpack(res)
    end
end
-- MODULES & FALLBACK DEFINITIONS
dofile(windower.addon_path .. 'settings.lua')
dofile(windower.addon_path .. 'Logic/Combat/Weaponskill/Selection.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/PlayMode.lua')
-- Resolve the selected role from persisted character settings. The role UI and
-- start announcement both use this helper; a missing helper must never default
-- a follower/semi character to claiming leadership.
function Get_Play_Mode()
    if not settings then return 'follower' end
    if settings.semi_auto then return 'semi' end
    if settings.force_leader then return 'leader' end
    if settings.assist and settings.assist ~= '' then return 'follower' end
    local saved = tostring(settings.default_role or ''):lower()
    if saved == 'follower' then
        return saved
    end
    if settings.autotarget then return 'leader' end
    -- No explicit mode is safer as follower than announcing false leadership.
    return 'follower'
end
dofile(windower.addon_path .. 'Logic/Combat/Party/FollowerGate.lua')
dofile(windower.addon_path .. 'Logic/Combat/Party/WarpLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/skillchain.lua')
dofile(windower.addon_path .. 'Logic/Combat/magicburst.lua')
dofile(windower.addon_path .. 'Logic/Combat/JobLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Weaponskill/Controller.lua')
local loaded_job_logic = {}
-- Jobs that load HealBuffLogic.lua (automatic curing, buffs, debuffs, dispel,
-- haste, refresh) and RestLogic.lua. Everything else keeps the inline
-- Buff_Tick / cure code in this file. Edit this list to change it.
local MAGE_LOGIC_JOBS = {
WHM = true, RDM = true, BLM = true, GEO = true, SCH = true, SMN = true,
}
-- Jobs that default to Follower mode (click Leader to hunt solo).
-- Melee / hybrid jobs default to Leader.
MAGE_MODE_JOBS = {
    WHM = true, RDM = true, BLM = true, GEO = true, SCH = true, SMN = true, BRD = true,
}
-- Loaded once per session, on demand, from Update_Job_Profile().
-- These files redefine functions this file also defines, so they MUST be
-- loaded at runtime (after this whole file has run) for them to win.
function Load_Profile_Logic(profile)
if not profile then
return
end
-- NIN / MNK / GEO helpers work for main OR sub job, so every job loads them.
-- (They had been pasted into the BRD block, so they only loaded when playing BRD.)
if not loaded_job_logic.COMMON then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/nin_logic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/mnk_logic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/geo_logic.lua')
loaded_job_logic.COMMON = true
end
-- DNC logic
if profile == 'DNC' and not loaded_job_logic.DNC then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/dnc_logic.lua')
loaded_job_logic.DNC = true
end
-- COR rolls
if profile == 'COR' and not loaded_job_logic.COR then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/cor_logic.lua')
loaded_job_logic.COR = true
end
-- THF TH mode / Mug / sub-DNC Waltz
if profile == 'THF' and not loaded_job_logic.THF then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/thf_logic.lua')
loaded_job_logic.THF = true
end
if profile == 'BRD' and not loaded_job_logic.BRD then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/brd_logic.lua')
loaded_job_logic.BRD = true
end
-- SMN avatar / pet rotation
if profile == 'SMN' and not loaded_job_logic.SMN then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/smn_logic.lua')
loaded_job_logic.SMN = true
end
-- Mage jobs: healing/buff logic + resting
if MAGE_LOGIC_JOBS[profile] and not loaded_job_logic.MAGE then
dofile(windower.addon_path .. 'Logic/Combat/Jobs/HealBuffLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/RestLogic.lua')
loaded_job_logic.MAGE = true
Start_Rest_Monitor()
end
end
-- RestLogic.lua's Rest_Monitor runs once per //domo start, and only once
-- the mage logic has been loaded.
rest_monitor_started = false
function Start_Rest_Monitor()
if Start_Engine and Rest_Monitor and not rest_monitor_started then
rest_monitor_started = true
coroutine.schedule(Rest_Monitor, 0)
end
end
-- Fallback structures to prevent nil comparison errors
ws_sc_starter = ws_sc_starter or {}
ws_sc_closers = ws_sc_closers or {}
needed_buffs = needed_buffs or {}
food = food or nil
spell_blacklist = spell_blacklist or {}
haste_blacklist = haste_blacklist or {}
subjob_abilities = subjob_abilities or {}
haste_samba_active = haste_samba_active or false
targeting = targeting or {
monsters = {},
only_alive = true,
within_origin = true,
only_unclaimed = true,
}
-- ADDON
_addon.name = 'Domo'
_addon.author = 'Ulli'
_addon.version = '1.0.1'
_addon.commands = {'Domo'}
-- GLOBAL STATE
Start_Engine = false
isCasting = false
isBusy = 0
buffactive = {}
Action_Delay = 2
-- MOVEMENT / POSITION
-- These are shared with TargetLogic.lua, so they must not be local.
origin_x = nil
origin_y = nil
origin_z = nil
origin_radius = 20
origin_z_tolerance = 15
pathing_to_origin = false
path_tick = 0
path_last_distance = nil
path_last_progress_time = nil
path_stuck_alerted = false
PATH_STUCK_TIMEOUT = 8
PATH_STUCK_EPSILON = 1
origin_unreachable_since = nil
ORIGIN_UNREACHABLE_TIMEOUT = 30
local last_known_pos = nil
local move_threshold = 0.05
-- COMBAT STATE
local trust_ws_countdown = 0
lockon_done = false
PlayerH = 0
-- DNC
dnc_flourish_pending = false  -- global: Combat, dnc_logic.lua and Try_DNC_Actions share it
local DNC_WALTZ_TIERS = {
'Curing Waltz V',
'Curing Waltz IV',
'Curing Waltz III',
'Curing Waltz II',
'Curing Waltz',
}
-- CAST TRACKING
-- Global: HealBuffLogic.lua reads and writes these.
self_buff_last_cast = {}
self_ability_last_cast = {}
haste_last_cast = {}
debuff_last_cast = {}
refresh_last_cast = {}
party_buff_last_cast = {}
entrust_last_cast = {}
entrust_ability_last_attempt = {}
entrust_ability_last_success = {}
dispel_last_cast = {}
mob_spell_last_cast = {}
-- Shared with TrustLogic.lua; must be global.
pending_cast = nil
-- JOB STATE
current_job = nil
active_profile = nil
-- JOB PROFILES
JOB_PROFILES = {}
local profile_list = {
    'WHM', 'RDM', 'BLM', 'SCH', 'GEO', 'SMN', 'BLU',
    'WAR', 'MNK', 'THF', 'DNC', 'NIN', 'SAM', 'DRG',
    'PLD', 'DRK', 'RUN',
    'BRD', 'COR', 'RNG',
    'BST', 'PUP',
    'DEFAULT',
}
for _, job in ipairs(profile_list) do
local path = windower.addon_path .. 'profiles/' .. job .. '.lua'
local file = io.open(path, 'r')
if file then
file:close()
-- Load the profile and capture any syntax/runtime errors.
local ok, result = pcall(dofile, path)
if not ok then
windower.add_to_chat(
167,
'[Domo] ERROR loading ' .. job .. '.lua: '
.. tostring(result)
)
windower.add_to_chat(
167,
'[Domo] ' .. job
.. ' profile NOT loaded. Fix the error above, '
.. 'then run //lua reload Domo.'
)
elseif type(JOB_PROFILES[job]) ~= 'table' then
windower.add_to_chat(
167,
'[Domo] ERROR: ' .. job
.. '.lua did not define JOB_PROFILES.'
.. job .. ' as a table.'
)
end
else
windower.add_to_chat(
123,
'[Domo] Profile not found: ' .. job
.. '.lua — using DEFAULT if available.'
)
end
end
-- Ensure a fallback profile always exists.
JOB_PROFILES.DEFAULT = JOB_PROFILES.DEFAULT or {}
active_profile = JOB_PROFILES.DEFAULT
-- NOTE: Ensure_Debuff_Target() now lives in TargetLogic.lua (global).
-- MOVEMENT DETECTION
function Is_Moving()
local player = windower.ffxi.get_player()
if not player then return false end
local mob = windower.ffxi.get_mob_by_id(player.id)
if not mob then return false end
local moving = false
if last_known_pos then
local dx = mob.x - last_known_pos.x
local dy = mob.y - last_known_pos.y
if (dx * dx + dy * dy) > (move_threshold * move_threshold) then
moving = true
end
end
last_known_pos = {
x = mob.x,
y = mob.y,
}
return moving
end
-- JOB PROFILE
-- JOB PROFILE
-- force=true: re-read main job even if current_job matches (Moogle job change).
function Update_Job_Profile(force)
local player = windower.ffxi.get_player()
if not player or not player.main_job then return end
local job = player.main_job
if not force and job == current_job then return end
local prev = current_job
current_job = job
active_profile = JOB_PROFILES[job] or JOB_PROFILES.DEFAULT
self_buff_last_cast = {}
self_ability_last_cast = {}
haste_last_cast = {}
debuff_last_cast = {}
refresh_last_cast = {}
party_buff_last_cast = {}
entrust_last_cast = {}
entrust_ability_last_attempt = {}
entrust_ability_last_success = {}
dispel_last_cast = {}
mob_spell_last_cast = {}
Load_Profile_Logic(job)
-- Keep Group Role valid for the active job. Unsupported roles fall back to DPS;
-- Leader / Follower / Semi are never stored in this selector.
do
    local ok, GroupRole = pcall(require, 'Logic/Combat/Jobs/PlayMode')
    local selected = tostring(settings and settings.group_role or 'dps'):lower()
    if ok and GroupRole and GroupRole.is_role_available and not GroupRole.is_role_available(selected, active_profile, job) then
        selected = 'dps'
        GroupRole.set_role('dps', true)
        if settings then
            settings.group_role = selected
            settings.party_role = selected
            if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
        end
    elseif ok and GroupRole and GroupRole.set_role then
        GroupRole.set_role(selected, true)
    end
    if selected == 'puller' and Camp_Assign_Puller and player.name ~= camp_puller_name then
        Camp_Assign_Puller(player.name)
    end
end
if Apply_Job_Mode_Default then
    Apply_Job_Mode_Default(job)
end
if force and prev and prev ~= job then
    windower.add_to_chat(2, '[Domo] Job changed: ' .. tostring(prev) .. ' → ' .. job .. ' (profile reloaded)')
elseif force then
    windower.add_to_chat(2, '[Domo] Job profile reloaded: ' .. job)
else
    windower.add_to_chat(2, '[Domo] Main job: ' .. job)
end
end
function Reload_Job_Profile()
    Update_Job_Profile(true)
end
-- Melee default = Leader (autotarget). Mage default = Follower (wait for a leader).
-- Only applied until the player explicitly picks a mode in the UI / commands.
function Apply_Job_Mode_Default(job)
    if not settings or not job then
        return
    end
    if settings.role_set_by_user then
        return
    end
    -- The job default is a ONE-TIME starting point for a character that has never had a mode.
    -- After that only the Modes buttons change it (job changes, Start and Stop never do).
    if settings.default_role and settings.default_role ~= '' then
        return
    end
    local mage = MAGE_MODE_JOBS and MAGE_MODE_JOBS[job]
    if mage then
        settings.semi_auto = false
        settings.autotarget = false
        settings.force_leader = false
        settings.default_role = 'follower'
        -- Keep an existing assist name; otherwise stay follower-without-leader
        -- until party "I'm the Leader" or the user picks a mode.
        if not settings.assist or settings.assist == '' then
            settings.assist = ''
        end
    else
        settings.assist = ''
        settings.semi_auto = false
        settings.autotarget = true
        settings.force_leader = true
        settings.default_role = 'leader'
    end
end
-- Food helpers live in Logic/Misc/FoodLogic.lua (loaded after settings).
-- Session-scoped list of tools/items that ran out (reported on stop).
session_depleted = session_depleted or {}
food_exhausted_notified = food_exhausted_notified or false
stop_notified = stop_notified or false
-- One-shot stop report: tools/items that ran out + final EXP.
-- Safe to call from //domo stop, party "stop", or Go Home zone-out.
function Domo_Notify_Stop()
    if stop_notified then
        return
    end
    stop_notified = true
    windower.add_to_chat(2, '....Stopping Domo Helper....')
    if session_depleted and #session_depleted > 0 then
        local seen = {}
        local unique = {}
        for _, name in ipairs(session_depleted) do
            if not seen[name] then
                seen[name] = true
                unique[#unique + 1] = name
            end
        end
        windower.add_to_chat(207, '[Domo] Ran out of: ' .. table.concat(unique, ', '))
    end
    if Party_Print_Stats then
        pcall(Party_Print_Stats)
    end
end
-- SETTINGS
defaults = {
spell = '',
spell_active = false,
weaponskill = '',
weaponskill_active = false,
autotarget = false,
target = '',
assist = '',
semi_auto = false,
force_leader = false, -- sticky Leader: ignore party "I'm the Leader"/start assist hijack
role_set_by_user = false, -- true after player clicks Leader/Follower/Semi
default_role = '', -- 'leader' or 'follower' from job until user overrides
group_role = '', -- combat priority: dps/nuke/buff/puller/healer
party_role = 'dps', -- legacy compatibility mirror for older settings files
buffs_active = true,
cure_active = true,
rest_active = true,
food_active = true,   -- auto-eat the selected / profile food
selected_food = '',   -- player pick from inventory (empty = use profile default)
job_blm_element = 'Auto',
job_rdm_enspell = 'Enthunder',
job_whm_barspell = 'Barfira',
job_whm_barspell_status = 'None',
job_smn_avatar = 'Garuda',
job_impact_enabled = false,
job_cor_roll1 = "Fighter's",
job_cor_roll2 = 'Chaos',
job_cor_light_shot = true,
job_nin_utsusemi = true,
job_nin_elements = '',
job_brd_songs = "Honor March,Knight's Minne V,Valor Minuet V,Mage's Ballad III",
job_brd_gjallarhorn = false,
job_brd_daurdabla = false,
job_brd_marsyas = false,
job_brd_miracle_cheer = false,
job_brd_carnwenhan = false,
job_brd_aria = false,
mage_engage = false,  -- nukers: engage + TP weaponskills
engage = true,       -- global permission for normal combat engagement
aoe_mode = false,     -- AOE nukes + AOE weaponskills
ws_tp_threshold = 1000, -- shared minimum TP for fresh WS starts / Spam WS
ws_behavior = 'smart', -- smart | preset | spam | none
show_mob_id = false,  -- NM Hunt: announce target name + ID on <t> change (no start needed)
pharmacy_mode = false,
gather_mining = false,
gather_logging = false,
gather_harvesting = false,
gather_clamming = false,
gather_fishing = false,
mirror_clicks = false,
danger_zones = false,
pharmacy_ignore_poison = false,
mount_name = '',
mount_hotkey = '!.',
}
settings = config.load(defaults)
-- Restore Group Role independently of the primary operating Mode.
-- Old Leader/Follower values belonged to the primary Mode, so migrate them to DPS.
do
    local ok, GroupRole = pcall(require, 'Logic/Combat/Jobs/PlayMode')
    local saved_role = tostring(settings.group_role or ''):lower()
    if saved_role == '' then saved_role = tostring(settings.party_role or 'dps'):lower() end
    if saved_role == 'leader' or saved_role == 'follower' or saved_role == 'semi' then
        saved_role = 'dps'
    end
    if ok and GroupRole and GroupRole.set_role then
        if not GroupRole.set_role(saved_role, true) then saved_role = 'dps'; GroupRole.set_role('dps', true) end
    end
    settings.group_role = saved_role
    settings.party_role = saved_role
end
-- Persist character settings after any in-game edit so they become this
-- player's defaults on the next load (settings.xml for the character).
function Domo_Save_Player_Settings(quiet)
    local player = windower.ffxi.get_player()
    if not player or not settings or not config then
        return false
    end
    local ok = pcall(config.save, settings, player.name)
    if ok and not quiet then
        windower.add_to_chat(2, '[Domo] Saved defaults for ' .. player.name)
    end
    return ok and true or false
end
-- Mount selection + Ctrl+E toggle (independent of the main bot engine).
dofile(windower.addon_path .. 'Logic/Misc/MountLogic.lua')
-- LOAD SHARED LOGIC MODULES
-- TargetLogic.lua owns ALL targeting: selection, combat lock, origin/pathing,
-- follow/target monitors, damage tracking, aggro queue, Engagement_Sync.
-- TrustLogic.lua owns trust snapshots, tracking and resummoning.
-- Load them after shared state and settings have been initialized.
-- Debug.lua owns ALL debug logging/tracing and the /attack safety gate.
-- It must load before TargetLogic.lua, which calls Debug.* everywhere.
dofile(windower.addon_path .. 'debug/Debug.lua')
dofile(windower.addon_path .. 'Logic/Misc/FoodLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/FoodLogic.lua')
dofile(windower.addon_path .. 'Logic/Misc/Crafting/CraftLogic.lua')
dofile(windower.addon_path .. 'Logic/ZoneLogic/Abyssea/AbysseaLogic.lua')
dofile(windower.addon_path .. 'Logic/Misc/Cleanup/CleanupLogic.lua')
if windower.file_exists(windower.addon_path .. 'Logic/ZoneLogic/Abyssea/abysseaChest.lua') then
    dofile(windower.addon_path .. 'Logic/ZoneLogic/Abyssea/abysseaChest.lua')
end
-- //domo buy is part of Logic/Misc/Cleanup/CU_buy.lua (loaded by CleanupLogic.lua).
dofile(windower.addon_path .. 'Logic/Combat/Jobs/PharmacyLogic.lua')
pcall(dofile, windower.addon_path .. 'Logic/ZoneLogic/Sortie/SortieWarp.lua')
pcall(dofile, windower.addon_path .. 'Logic/Combat/Jobs/HealerLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/SneakInvisLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/GatherLogic.lua')
-- Voidwalker mode (adapted from the VoidWalker addon). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/Jobs/VoidwalkerLogic.lua')
-- Reraise upkeep + death/Weakness rules (hardcoded). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/Jobs/AfterlifeLogic.lua')
-- Packet research tool (//domo sniff). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Sniffer.lua')
-- Battle Distance (travel/combat/pull/cast radii). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/BattleDistance.lua')
-- Monsters to keep away from (King Ranperre's Tomb list in data/DangerMobs.lua). Own files, loaded safely.
pcall(dofile, windower.addon_path .. 'data/DangerMobs.lua')
pcall(dofile, windower.addon_path .. 'Logic/Combat/Targeting/DangerZones.lua')
-- Multibox click mirroring + reload-on-monitor-change. Own files, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/Party/Multibox.lua')
pcall(dofile, windower.addon_path .. 'Logic/MonitorWatch.lua')
dofile(windower.addon_path .. 'Logic/ZoneLogic/Escha/EschaLogic.lua')
dofile(windower.addon_path .. 'Logic/ZoneLogic/Bcnm/BcnmLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/JobSettings.lua')
dofile(windower.addon_path .. 'Logic/Combat/Jobs/SpeedBuffs.lua')
dofile(windower.addon_path .. 'Logic/Combat/Targeting/TargetLogic.lua')
pcall(dofile, windower.addon_path .. 'data/KnownPHs.lua')
-- NMs/PHs you add in-game: 1st add = session, 2nd add = saved (data/user_known.txt).
pcall(dofile, windower.addon_path .. 'Logic/Combat/Targeting/UserKnown.lua')
-- NM time-of-death tracker (//domo tod). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/Targeting/TodTracker.lua')
if Start_NM_Hunt_Monitor then Start_NM_Hunt_Monitor() end
dofile(windower.addon_path .. 'Logic/Combat/Party/CampLogic.lua')
dofile(windower.addon_path .. 'Logic/Combat/Party/TrustLogic.lua')
-- Party death / raise / Ferreous Coffin (must load before PartyCommands).
pcall(dofile, windower.addon_path .. 'Logic/Combat/Party/DeathLogic.lua')
-- Summon NPC (preferred trusts + job rules). Own file, loaded safely.
pcall(dofile, windower.addon_path .. 'Logic/Combat/Party/NpcSummon.lua')
-- PartyCommands depends on TrustLogic's shared party/status helpers.
-- Load it after both shared logic modules so its command handlers and
-- incoming-packet/chat listeners are registered before the addon is used.
dofile(windower.addon_path .. 'Logic/Combat/Party/PartyCommands.lua')
dofile(windower.addon_path .. 'Logic/Combat/Party/LeaderLogic.lua')
-- Clickable button panel. A failure here must never stop the addon loading.
local ui_ok, ui_err = pcall(dofile, windower.addon_path .. 'ui/UI.lua')
if not ui_ok then
windower.add_to_chat(167, '[Domo] Button panel failed to load: ' .. tostring(ui_err))
end
-- INCOMING PACKETS
windower.register_event('incoming chunk', function(id, data)
if id ~= 0x028 then return end
local action = packets.parse('incoming', data)
local player = windower.ffxi.get_player()
if not player or action.Actor ~= player.id then return end
if action.Category == 4 then
isCasting = false
if pending_cast then
local matches = action.Param == pending_cast.spell_id
local reaction = action['Target 1 Action 1 Reaction']
if matches and reaction == 0 then
pending_cast.store[pending_cast.key] = pending_cast.sent_at
if pending_cast.geo_summon and Geo_Confirm_Luopan_Summon then
Geo_Confirm_Luopan_Summon(pending_cast.geo_blaze)
end
end
pending_cast = nil
end
elseif action.Category == 8 then
isCasting = true
if action['Target 1 Action 1 Message'] == 0 then
isCasting = false
isBusy = Action_Delay
pending_cast = nil
end
elseif action.Category == 11 then
trust_ws_countdown = 5
end
end)
-- DEATH WATCH
-- Damage tracking (last_damage_source, last_damage_source_id,
-- last_damage_kind) and the aggro queue are OWNED by TargetLogic.lua.
-- They are globals; Death_Monitor only reads them to report a cause.
local death_reported = false
local death_since = nil
function Death_Monitor()
while Start_Engine do
local player = windower.ffxi.get_player()
if player and player.vitals and player.vitals.hp and player.vitals.hp <= 0 then
if not death_reported then
death_reported = true
death_since = os.clock()
local cause = last_damage_source or 'unknown causes'
if last_damage_kind then
cause = cause .. ' (' .. last_damage_kind .. ')'
elseif last_damage_source then
cause = cause .. ' (melee)'
end
-- PartyCommands.lua: if anyone else is alive, ask for a rez and keep
-- running (waiting up to Party_Rez_Timeout()). Otherwise stop as before.
-- Reraise up (Logic/Combat/Jobs/AfterlifeLogic.lua): do not stop, just wait for it.
if Reraise_Pending and Reraise_Pending() then
windower.add_to_chat(2, '[Domo] You died with Reraise up -- waiting for it.')
elseif Party_Death_Begin and Party_Death_Begin() then
windower.add_to_chat(
167,
'[Domo] You died -- killed by ' .. cause .. '. Asking the party for a rez.'
)
else
windower.add_to_chat(
167,
'[Domo] You died -- killed by ' .. cause .. '. Stopping Domo.'
)
Start_Engine = false
end
elseif Party_Rez_Timeout and death_since
and os.clock() - death_since > Party_Rez_Timeout()
then
windower.add_to_chat(167, '[Domo] No raise arrived in time. Stopping Domo.')
Start_Engine = false
end
else
death_reported = false
death_since = nil
end
coroutine.sleep(0.5)
end
end
-- NOTE: Engagement_Sync() is defined once, in TargetLogic.lua.
-- It is only scheduled from here (see //domo start).
-- Full start / group-wide restart. Always clears state so a second Start
-- is a clean slate for the whole party (no "why is nothing happening?").
-- opts.from_party: true when triggered by party chat (do not re-broadcast).
-- opts.announce:   true to /p start so every Domo in the party restarts.
function Domo_Do_Start(opts)
    opts = opts or {}
    local player = windower.ffxi.get_player()
    if player and player.vitals and player.vitals.hp and player.vitals.hp <= 0 then
        windower.add_to_chat(
            167,
            '[Domo] You are dead. Stop being a floor decoration, then //domo start again.'
        )
        return
    end
    -- Always run inside a coroutine so a mid-run restart can yield while
    -- existing monitors notice Start_Engine = false and exit.
    coroutine.schedule(function()
        local was_running = Start_Engine and true or false
        if was_running then
            Start_Engine = false
            windower.ffxi.follow(0)
            windower.ffxi.run(false)
            coroutine.sleep(0.5)
        end
        windower.add_to_chat(2, was_running
            and '....Restarting Domo Helper (group reset)....'
            or '....Starting Domo Helper....')
        Set_Origin()
        if Clear_Combat_Target then
            Clear_Combat_Target()
        end
        -- No fight target configured: use current <t> if it's a valid mob,
        -- otherwise lock the closest attackable monster as the fight target.
        if not settings.target or settings.target == '' then
            local chosen = nil
            local cur = windower.ffxi.get_mob_by_target('t')
            if cur and cur.name and cur.valid_target and type(cur.hpp) == 'number' and cur.hpp > 0 then
                local ok = true
                if Is_Legitimate_Target then
                    ok = Is_Legitimate_Target(cur, nil, {}, false) and true or false
                elseif Is_Player_Pet and Is_Player_Pet(cur) then
                    ok = false
                end
                if ok then
                    chosen = cur
                end
            end
            if not chosen and Find_Nearest_Target then
                local idx = Find_Nearest_Target()
                if type(idx) == 'number' and idx > 0 then
                    chosen = windower.ffxi.get_mob_by_index(idx)
                end
            end
            if chosen and chosen.name then
                settings.target = chosen.name
                if Select_Target then
                    pcall(Select_Target, chosen)
                end
                windower.add_to_chat(2, '[Domo] Fight target set to closest: ' .. chosen.name)
                if Domo_Save_Player_Settings then
                    pcall(Domo_Save_Player_Settings, true)
                end
            else
                windower.add_to_chat(207, '[Domo] No target selected and no nearby mob found — set one with //domo target <name> or target a mob.')
            end
        end
        lockon_done = false
        Start_Engine = true
        if Party_Start then
            Party_Start()
        end
        self_buff_last_cast = {}
        self_ability_last_cast = {}
        haste_last_cast = {}
        debuff_last_cast = {}
        refresh_last_cast = {}
        party_buff_last_cast = {}
        entrust_last_cast = {}
        entrust_ability_last_attempt = {}
        entrust_ability_last_success = {}
        dispel_last_cast = {}
        mob_spell_last_cast = {}
        pending_cast = nil
        session_depleted = {}
        food_exhausted_notified = false
        stop_notified = false
        needed_buff_try = {}
        path_last_distance = nil
        path_last_progress_time = nil
        path_stuck_alerted = false
        origin_unreachable_since = nil
        if Reset_Damage_Tracking then
            Reset_Damage_Tracking()
        end
        death_reported = false
        is_resting = false
        rest_monitor_started = false
        if settings.force_leader then
            settings.assist = ''
            settings.semi_auto = false
            settings.autotarget = true
        elseif settings.assist == '' and not settings.semi_auto and not settings.autotarget then
            -- Start never changes your mode (only the Modes buttons do). A mage that is waiting
            -- for a leader used to get flipped to Leader here.
            windower.add_to_chat(207, '[Domo] Waiting for a leader. Pick Leader or Follower in the Modes section if you want to change that.')
        end
        Update_Job_Profile()
        if Start_Rest_Monitor then
            Start_Rest_Monitor()
        end
        -- Quiet start: no WS/nuke banners (use the UI / //domo show).
        Snapshot_Trusts()
        if Trust_Preferred_Auto then pcall(Trust_Preferred_Auto) end   -- saved preferred trusts
        coroutine.schedule(Engine, 0)
        coroutine.schedule(SC_Monitor, 0)
        coroutine.schedule(Target_Monitor, 0)
        coroutine.schedule(Targeting, 0)
        coroutine.schedule(Follow_Monitor, 0)
        if Start_Camp_Monitor then
            Start_Camp_Monitor()
        end
        coroutine.schedule(Buff_Monitor, 0)
        coroutine.schedule(Cure_Monitor, 0)
        coroutine.schedule(Trust_Monitor, 0)
        coroutine.schedule(Death_Monitor, 0)
        coroutine.schedule(Engagement_Sync, 0)
        coroutine.schedule(Burst_Monitor, 0)
        if Party_Monitor then
            coroutine.schedule(Party_Monitor, 0)
        end
        -- Leader mode: claim leadership in party chat so other Domo clients
        -- switch to follower and assist this character. Semi-Auto stays put.
        -- from_party starts still announce if THIS client is the leader mode
        -- character who is starting (opts.claim_leader).
        local mode = Get_Play_Mode and Get_Play_Mode() or 'follower'
        do
            local function say(msg)
                if Party_Say then
                    Party_Say(msg)
                else
                    windower.send_command('input /p ' .. msg)
                end
            end
            -- Neutral party only; queued so FFXI does not reject multi /p.
            if mode == 'leader' and (not opts.from_party or opts.claim_leader) then
                say("I'm the Leader")
            end
            if opts.announce and not opts.from_party then
                say('start')
            end
        end
    end, 0)
end
-- OUTGOING PACKETS
windower.register_event('outgoing chunk', function(id, data)
if id ~= 0x015 then return end
local action = packets.parse('outgoing', data)
PlayerH = action.Rotation
end)
-- COMMANDS
windower.register_event('addon command', function(...)
local raw_args = {...}
local args = {}
for i, v in ipairs(raw_args) do
args[i] = string.lower(tostring(v))
end
local command = args[1]
if not command or command == 'help' then
print('Domo commands:')
print('//domo start')
print('//domo stop')
print('//domo reload')
print('//domo save')
print('//domo show')
print('//domo debug on/off')
print('//domo leader')
print('//domo semiauto   (you pick targets, walk and engage; Domo fights once you are engaged)')
print('//domo follower [player|<t>]   (no name: party leader, then whoever invited you, then your target)')
print('//domo autotarget on/off')
print('//domo nm on/off          (NM Hunt: name+ID on target; known PHs auto-engage)')
print('//domo nm ph list|add|remove     (add current <t> or <id>: once = session, again = saved)')
print('//domo nm name list|add|remove   (add current <t> name: once = session, again = saved)')
print('//domo tod                 (NM times of death; //domo tod remove <name> | add [<name>] | clear)')
print('//domo buy <item> <count|fill>  (target a merchant, or a saved NPC item; buy stop | last | list | learn)')
print('//domo vw                (Voidwalker mode: vw nav | vw status | vw step <yalms> | vw tier <pattern>)')
print('//domo npc               (summon preferred trusts; npc save | clear | list | slots <n>)')
print('//domo target <name>')
print('//domo fight')
print('//domo buffs on/off')
print('//domo cure on/off')
print('//domo rest on/off')
print('//domo range <yalms>')
print('//domo burstmode   (BLM/SCH: nuke only during magic burst)')
print('//domo freenuke    (BLM/SCH: tier IV and lower on the target, V/VI for burst)')
print('//domo wsmode <smart|preset|spam|none>')
print('//domo wschain list | new | clear | remove <step> | add <WS name> [TP] | addprop <property> [TP] | addelement <element> [TP]')
print('//domo chainmode   (legacy alias for Preset Chain)')
print('//domo partychain  (legacy alias for Smart Chain)')
print('//domo openmode    (legacy alias for Smart Chain)')
print('//domo retrust')
print('//domo join <name>   (same as them telling you the phrase)')
print('//domo join cancel')
print('//domo trusted add <name> | remove <name> | list')
print('//domo trust all   (anyone who knows the phrase may request an invite)')
print('//domo joinmode list   (trusted-list phrase invites)')
print('//domo sync <name>   (level sync to that party member)')
print('//domo sync off')
print('//domo ui   (show/hide the button panel; //domo ui reset)')
print('//domo location free|camp   (Free Roam or Camp Mode)')
print('//domo camp                 (save current position as camp and enable Camp Mode)')
print('//domo stuck                (emergency regroup on leader; new camp after fight)')
print('//domo mount set "Mount Name" | hotkey ^e | toggle | status')
if Party_Command_Help then
Party_Command_Help()
end
return
end
-- Give the party module first refusal for its commands (tnl, trust, party,
-- join and sync). Commands it does not own return false and continue below.
if Party_Command and Party_Command(command, args, raw_args) then
return
end
if UI_Command and UI_Command(command, args) then
return
end
if command == 'chest' or command == 'chests' then
    local sub = args[2] or 'status'
    if sub == 'toggle' then
        if Cleanup_Toggle_Enabled then Cleanup_Toggle_Enabled() end
    elseif sub == 'open' then
        if Cleanup_Open_Target_Chest then Cleanup_Open_Target_Chest(true) end
    else
        local p = windower and windower.ffxi and windower.ffxi.get_player()
        windower.add_to_chat(2, string.format('[Domo] Chests: enabled=%s tick=%s status=%s busy=%s cast=%s',
            tostring(cleanup_enabled),
            tostring(CU and CU.chest_tick ~= nil),
            tostring(p and p.status or 'nil'),
            tostring(isBusy or 0),
            tostring(isCasting or false)))
    end
    return
end
if command == 'mount' then
    if Mount_Command then Mount_Command(args) end
    return
end
if command == 'start' then
-- Group-wide start: any //domo start (or party "start") fully resets and
-- restarts the bot cycle. If this character initiated it, broadcast so the
-- rest of the party does the same. from_party avoids an echo loop.
local from_party = (args[2] == 'fromparty')
Domo_Do_Start({ from_party = from_party, announce = not from_party })
return
end
if command == 'stop' then
Domo_Notify_Stop()
Start_Engine = false
return
end
if command == 'reload' then
-- Full addon reload (all files), not just config. Saves settings first,
-- and restarts afterward only if the engine was running.
windower.add_to_chat(2, '....Reloading Domo....')
local player = windower.ffxi.get_player()
if player then
config.save(settings, player.name)
end
local restart = Start_Engine and '; wait 3; Domo start' or ''
windower.send_command('wait 0.5; lua reload Domo' .. restart)
return
end
if command == 'save' then
Domo_Save_Player_Settings(false)
return
end
if command == 'reloadjob' or command == 'jobreload' then
Reload_Job_Profile()
return
end
if command == 'show' then
Update_Job_Profile()
windower.add_to_chat(11, 'Main job: ' .. tostring(current_job))
windower.add_to_chat(11, 'Mode: ' .. tostring(Get_Play_Mode and Get_Play_Mode() or 'leader'))
windower.add_to_chat(11, 'Autotarget: ' .. tostring(settings.autotarget))
windower.add_to_chat(11, 'NM Hunt: ' .. tostring(settings.show_mob_id))
windower.add_to_chat(11, 'Spell: ' .. settings.spell)
windower.add_to_chat(11, 'Use Spell: ' .. tostring(settings.spell_active))
windower.add_to_chat(11, 'Weaponskill: ' .. settings.weaponskill)
windower.add_to_chat(11, 'Use Weaponskill: ' .. tostring(settings.weaponskill_active))
windower.add_to_chat(11, 'WS mode: ' .. Get_WS_Mode_Text())
local nuke_text = Get_Nuke_Mode_Text and Get_Nuke_Mode_Text()
if nuke_text then
windower.add_to_chat(11, 'Nuke mode: ' .. nuke_text)
end
windower.add_to_chat(11, 'Target: ' .. settings.target)
windower.add_to_chat(11, 'Buffs: ' .. tostring(settings.buffs_active))
windower.add_to_chat(11, 'Auto Cure: ' .. tostring(settings.cure_active))
windower.add_to_chat(11, 'Rest: ' .. tostring(settings.rest_active))
windower.add_to_chat(11, 'Food: ' .. tostring(settings.food_active ~= false)
    .. '  selected: ' .. tostring(settings.selected_food ~= '' and settings.selected_food or '(profile default)'))
windower.add_to_chat(11, 'Location: ' .. tostring(location_mode or 'free') ..
    (emergency_regroup and ' (emergency regroup)' or ''))
if origin_x then
windower.add_to_chat(11, 'Origin/Camp: (' ..
    math.floor(origin_x) .. ', ' .. math.floor(origin_y) ..
    ') radius ' .. tostring(origin_radius))
end
return
end
if command == 'autotarget' then
settings.autotarget = (args[2] == 'on')
windower.add_to_chat(3, 'Autotarget: ' .. tostring(settings.autotarget))
if settings.semi_auto and settings.autotarget then
windower.add_to_chat(207, '[Domo] Semi-Auto ignores autotarget. Use //domo leader to hunt automatically.')
end
Domo_Save_Player_Settings(true)
return
end
-- NM Hunt: announce Targeting name + ID whenever <t> changes.
-- Known PH IDs (data/KnownPHs.lua) also get "PH selected! Engaging".
-- Works while the addon is loaded — does not require //domo start.
-- NM time-of-death tracker: //domo tod [remove <name> | add [<name>] | clear]
-- //domo npc [save | clear | list | slots <n>]: summon preferred trusts
if command == 'npc' then
    if Npc_Command then
        Npc_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Summon NPC is not loaded (Logic/Combat/Party/NpcSummon.lua).')
    end
    return
end
-- //domo bd: Battle Distance values (also the Settings tab section)
if command == 'bd' or command == 'distance' then
    if Bd_Command then Bd_Command(args) end
    return
end
-- //domo danger [on|off|status]: keep away from the monsters listed in data/DangerMobs.lua
if command == 'danger' then
    if Danger_Command then Danger_Command(args) end
    return
end
-- //domo mirror [on|off]: send UI clicks to your other game windows; //domo reload: reload Domo
if command == 'mirror' then
    if Mirror_Command then Mirror_Command(args) end
    return
end
-- //domo sniff [seconds] [0xID ...]: packet research tool (changes nothing)
if command == 'sniff' then
    if Sniffer_Command then
        Sniffer_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Sniffer is not loaded (Logic/Sniffer.lua).')
    end
    return
end
-- //domo vw [on|off|nav|status]: Voidwalker mode
if command == 'vw' or command == 'voidwalker' then
    if Voidwalker_Command then
        Voidwalker_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Voidwalker is not loaded (Logic/Combat/Jobs/VoidwalkerLogic.lua).')
    end
    return
end
-- //domo learn on | off | done   (teach Buy a vendor by buying once by hand)
if command == 'learn' then
    if Buy_Command then
        local forwarded = { 'buy', 'learn' }
        for i = 2, #raw_args do forwarded[#forwarded + 1] = raw_args[i] end
        Buy_Command(forwarded)
    else
        windower.add_to_chat(167, '[Domo] Buy is not loaded (Logic/Misc/Cleanup/CU_buy.lua).')
    end
    return
end
-- //domo buy <count> <item name>
if command == 'buy' then
    if Buy_Command then
        Buy_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Buy is not loaded (Logic/Misc/Cleanup/CU_buy.lua).')
    end
    return
end
if command == 'tod' then
    if Tod_Command then
        Tod_Command(args)
    else
        windower.add_to_chat(167, '[Domo] ToD tracker is not loaded (Logic/Combat/Targeting/TodTracker.lua).')
    end
    return
end
if command == 'nm' or command == 'showid' or command == 'nmhunt' then
    local sub = args[2]
    if sub == 'help' or sub == 'commands' then
        if Nm_Command_Reminder then Nm_Command_Reminder() end
        return
    end
    if sub == 'ph' then
        local act = args[3]
        if act == 'list' then
            -- Shows the PHs of the zone you are in. //domo nm ph list all shows every zone.
            -- A mob id is 0x1000000 + zone * 4096 + index, so the zone is read from the id.
            local show_all = (args[4] == 'all')
            local info_now = windower.ffxi.get_info()
            local zone_now = info_now and info_now.zone
            local zone_name = (zone_now and res.zones[zone_now] and res.zones[zone_now].en) or tostring(zone_now)
            local ids = {}
            if Known_PHs then
                for id in pairs(Known_PHs) do
                    if show_all or math.floor((id - 16777216) / 4096) == zone_now then
                        ids[#ids + 1] = id
                    end
                end
            end
            table.sort(ids)
            windower.add_to_chat(2, show_all and '[Domo] Known PHs (all zones):' or ('[Domo] Known PHs in ' .. zone_name .. ':'))
            for _, id in ipairs(ids) do
                local info = Known_PHs[id]
                windower.add_to_chat(2, string.format(
                    '  %d  %s  %s',
                    id,
                    tostring(info.nm or '?'),
                    tostring(info.note or '')
                ))
            end
            if #ids == 0 then
                windower.add_to_chat(207, show_all
                    and '[Domo] (none - edit data/KnownPHs.lua or //domo nm ph add)'
                    or ('[Domo] No known PHs in ' .. zone_name .. '. //domo nm ph list all shows every zone.'))
            end
            return
        end
        if act == 'add' then
            -- //domo nm ph add <id> [NM Name...]
            -- //domo nm ph add                 (uses current <t>)
            Known_PHs = Known_PHs or {}
            local id_arg = tonumber(args[4])
            if id_arg then
                local nm_name = table.concat(raw_args, ' ', 5):gsub('^%s*(.-)%s*$', '%1')
                local nm_use = (nm_name ~= '' and nm_name) or (Known_PHs[id_arg] and Known_PHs[id_arg].nm) or 'PH'
                local result = User_Known_Add_PH and User_Known_Add_PH(id_arg, nm_use)
                if result then
                    User_Known_Report('PH', string.format('%s (ID %d)', nm_use, id_arg), result)
                    return
                end
                -- UserKnown.lua missing: old session-only behaviour.
                Known_PHs[id_arg] = { nm = nm_use, note = 'added in-game' }
                windower.add_to_chat(3, string.format(
                    '[Domo] PH added for this session: %s ID %d (UserKnown.lua is missing, so it cannot be saved)',
                    nm_use,
                    id_arg
                ))
                return
            end
            local t = windower.ffxi.get_mob_by_target('t')
            if not t or not t.id then
                windower.add_to_chat(167, '[Domo] Usage: //domo nm ph add <id> [NM Name]  or target a mob and //domo nm ph add')
                return
            end
            local result = User_Known_Add_PH and User_Known_Add_PH(t.id, t.name or 'PH')
            if result then
                User_Known_Report('PH', string.format('%s (ID %d)', tostring(t.name), t.id), result)
                return
            end
            -- UserKnown.lua missing: old session-only behaviour.
            Known_PHs[t.id] = Known_PHs[t.id] or {
                nm = t.name or 'PH',
                note = 'added in-game',
            }
            windower.add_to_chat(3, string.format(
                '[Domo] PH added for this session: %s ID %d (UserKnown.lua is missing, so it cannot be saved)',
                tostring(t.name),
                t.id
            ))
            return
        end
        if act == 'remove' or act == 'del' or act == 'delete' then
            local id, why = User_Known_Remove_PH and User_Known_Remove_PH(args[4])
            if id then
                windower.add_to_chat(3, string.format('[Domo] PH removed: %s (ID %d)', tostring(why), id))
            elseif why == 'builtin' then
                windower.add_to_chat(207, '[Domo] That PH is built into data/KnownPHs.lua - edit that file to remove it.')
            else
                windower.add_to_chat(167, '[Domo] Usage: //domo nm ph remove <id>  (only PHs you added can be removed)')
            end
            return
        end
        windower.add_to_chat(2, '[Domo] //domo nm ph list | add [<id> [NM Name]] | remove <id>')
        return
    end
    -- Known NM names → "NM TARGETED!" when selected (no reliable ID gauge).
    if sub == 'name' or sub == 'names' then
        local act = args[3]
        if act == 'list' then
            windower.add_to_chat(2, '[Domo] Known NM names:')
            local n = 0
            if Known_NMs then
                for name, info in pairs(Known_NMs) do
                    n = n + 1
                    windower.add_to_chat(2, string.format(
                        '  %s  %s',
                        tostring(name),
                        tostring(info and info.note or '')
                    ))
                end
            end
            if n == 0 then
                windower.add_to_chat(207, '[Domo] (none — edit data/KnownPHs.lua or //domo nm name add)')
            end
            return
        end
        if act == 'add' then
            local t = windower.ffxi.get_mob_by_target('t')
            if not t or not t.name or t.name == '' then
                windower.add_to_chat(167, '[Domo] Target the NM first, then //domo nm name add')
                return
            end
            Known_NMs = Known_NMs or {}
            local result = User_Known_Add_NM and User_Known_Add_NM(t.name)
            if result then
                User_Known_Report('NM', '"' .. t.name .. '"', result)
                return
            end
            -- UserKnown.lua missing: old session-only behaviour.
            Known_NMs[t.name] = Known_NMs[t.name] or { note = 'added in-game' }
            windower.add_to_chat(3, string.format(
                '[Domo] NM name added for this session: "%s" (UserKnown.lua is missing, so it cannot be saved)',
                t.name
            ))
            return
        end
        if act == 'remove' or act == 'del' or act == 'delete' then
            local wanted = table.concat(raw_args or args, ' ', 4)
            local removed, why = User_Known_Remove_NM and User_Known_Remove_NM(wanted)
            if removed then
                windower.add_to_chat(3, '[Domo] NM removed: "' .. removed .. '"')
            elseif why == 'builtin' then
                windower.add_to_chat(207, '[Domo] That NM is built into data/KnownPHs.lua - edit that file to remove it.')
            else
                windower.add_to_chat(167, '[Domo] No NM you added matches "' .. wanted .. '". //domo nm name list shows them.')
            end
            return
        end
        windower.add_to_chat(2, '[Domo] //domo nm name list | add | remove <name>')
        return
    end
    if sub == 'on' or sub == '1' or sub == 'true' then
        settings.show_mob_id = true
    elseif sub == 'off' or sub == '0' or sub == 'false' then
        settings.show_mob_id = false
    else
        settings.show_mob_id = not settings.show_mob_id
    end
    windower.add_to_chat(3, '[Domo] NM Hunt: ' .. (settings.show_mob_id and 'ON' or 'OFF')
        .. ' (target ID in chat; known PHs auto-engage; no //domo start needed)')
    if settings.show_mob_id and NM_Hunt_Announce_Current then
        NM_Hunt_Announce_Current()
    end
    Domo_Save_Player_Settings(true)
    return
end
if command == 'gather' then
    local kind = args[2] and string.lower(tostring(args[2])) or ''
    local a = args[3] and string.lower(tostring(args[3])) or ''
    if kind == 'mining' or kind == 'mine' then
        if a == 'on' then Gather_Set('mining', true)
        elseif a == 'off' then Gather_Set('mining', false)
        else Gather_Toggle('mining') end
        return
    end
    if kind == 'logging' or kind == 'log' then
        if a == 'on' then Gather_Set('logging', true)
        elseif a == 'off' then Gather_Set('logging', false)
        else Gather_Toggle('logging') end
        return
    end
    if kind == 'harvesting' or kind == 'harvest' then
        if a == 'on' then Gather_Set('harvesting', true)
        elseif a == 'off' then Gather_Set('harvesting', false)
        else Gather_Toggle('harvesting') end
        return
    end
    if kind == 'clamming' or kind == 'clam' then
        if a == 'on' then Gather_Set('clamming', true)
        elseif a == 'off' then Gather_Set('clamming', false)
        else Gather_Toggle('clamming') end
        return
    end
    if kind == 'fishing' or kind == 'fish' then
        if a == 'on' then Gather_Set('fishing', true)
        elseif a == 'off' then Gather_Set('fishing', false)
        else Gather_Toggle('fishing') end
        return
    end
    windower.add_to_chat(2, '[Domo] //domo gather mining|logging|harvesting|clamming|fishing [on|off]')
    return
end
if command == 'bolters' or command == 'bolter' then
    if Domo_Do_Bolters then Domo_Do_Bolters() else windower.add_to_chat(167, '[Domo] COR logic is not loaded for this job yet.') end
    return
end
if command == 'pharmacy' or command == 'pharm' then
    if not Pharmacy_Toggle and not Pharmacy_Set then
        windower.add_to_chat(167, '[Domo] Pharmacy not loaded (Logic/Combat/Jobs/PharmacyLogic.lua missing?)')
        return
    end
    local a = args[2] and string.lower(tostring(args[2])) or ''
    if a == 'party' then
        local b = args[3] and string.lower(tostring(args[3])) or ''
        if Pharmacy_Party_Set then
            Pharmacy_Party_Set(b == 'on' or (b ~= 'off' and not (Pharmacy_Party_On and Pharmacy_Party_On())))
        end
        return
    end
    if a == 'poison' then
        local b = args[3] and string.lower(tostring(args[3])) or ''
        if Pharmacy_Ignore_Poison_Set then
            Pharmacy_Ignore_Poison_Set(b == 'on' or (b ~= 'off' and not (Pharmacy_Ignore_Poison and Pharmacy_Ignore_Poison())))
        end
        return
    end
    if a == 'on' or a == '1' or a == 'true' then
        Pharmacy_Set(true)
    elseif a == 'off' or a == '0' or a == 'false' then
        Pharmacy_Set(false)
    else
        Pharmacy_Toggle()
    end
    return
end
if command == 'deodorize' or command == 'deodorise' then
    if Domo_Do_Deodorize then Domo_Do_Deodorize() end
    return
end
if command == 'sneak' then
    if Domo_Do_Sneak then
        Domo_Do_Sneak()
    else
        windower.add_to_chat(167, '[Domo] Sneak helper not loaded (Logic/Combat/Jobs/SneakInvisLogic.lua missing?)')
    end
    return
end
if command == 'invis' or command == 'invisible' then
    if Domo_Do_Invisible then
        Domo_Do_Invisible()
    else
        windower.add_to_chat(167, '[Domo] Invisible helper not loaded (Logic/Combat/Jobs/SneakInvisLogic.lua missing?)')
    end
    return
end
if command == 'target' then
settings.target = args[2] or ''
Domo_Save_Player_Settings(true)
return
end
if command == 'buffs' then
settings.buffs_active = (args[2] ~= 'off')
windower.add_to_chat(3, 'Buffs: ' .. tostring(settings.buffs_active))
Domo_Save_Player_Settings(true)
return
end
if command == 'cure' then
settings.cure_active = (args[2] ~= 'off')
windower.add_to_chat(3, 'Auto Cure: ' .. tostring(settings.cure_active))
Domo_Save_Player_Settings(true)
return
end
-- Food: on|off | clear | list | <item name>
if command == 'food' then
    local sub = args[2] and string.lower(tostring(args[2])) or ''
    if sub == 'on' or sub == 'off' then
        settings.food_active = (sub == 'on')
        windower.add_to_chat(3, '[Domo] Food: ' .. tostring(settings.food_active))
        Domo_Save_Player_Settings(true)
        return
    end
    if sub == 'clear' or sub == 'default' then
        settings.selected_food = ''
        windower.add_to_chat(3, '[Domo] Food selection cleared — using profile default.')
        Domo_Save_Player_Settings(true)
        return
    end
    if sub == 'list' or sub == '' then
        local list = Scan_Inventory_Foods and Scan_Inventory_Foods() or {}
        if #list == 0 then
            windower.add_to_chat(207, '[Domo] No food items found in inventory.')
        else
            windower.add_to_chat(2, '[Domo] Food in inventory:')
            for _, e in ipairs(list) do
                local mark = (settings.selected_food or '') ~= ''
                    and string.lower(settings.selected_food) == string.lower(e.name)
                    and '  <selected>' or ''
                windower.add_to_chat(2, '  ' .. e.name .. ' x' .. tostring(e.count) .. mark)
            end
        end
        local cur = Get_Food and Get_Food() or nil
        windower.add_to_chat(2, '[Domo] Active food: ' .. tostring(cur or 'none')
            .. '  auto-eat: ' .. tostring(settings.food_active ~= false))
        return
    end
    -- Treat the rest of the line as an item name.
    local name = table.concat(raw_args, ' ', 2)
    name = (name or ''):gsub('^["\'](.*)["\']$', '%1'):match('^%s*(.-)%s*$') or ''
    if name ~= '' then
        settings.selected_food = name
        settings.food_active = true
        windower.add_to_chat(3, '[Domo] Will eat: ' .. name)
        Domo_Save_Player_Settings(true)
    else
        windower.add_to_chat(167, '[Domo] //domo food on|off|list|clear|"Item Name"')
    end
    return
end
if command == 'range' then
local value = tonumber(args[2])
if value then
origin_radius = value
windower.add_to_chat(
2,
'Origin radius set to ' .. origin_radius .. ' yalms'
)
else
windower.add_to_chat(2, 'Current radius: ' .. origin_radius)
end
return
end
if command == 'location' then
local mode = args[2]
if not mode then
windower.add_to_chat(2, 'Location mode: ' .. tostring(location_mode or 'free'))
return
end
if Set_Location_Mode then
Set_Location_Mode(mode)
end
return
end
if command == 'camp' then
if Set_Camp then
Set_Camp()
end
return
end
if command == 'stuck' then
if Camp_Regroup then
Camp_Regroup()
end
return
end
if command == 'debug' then
local state = args[2]
if state == 'on' then
Debug.Set_Enabled(true)
elseif state == 'off' then
Debug.Set_Enabled(false)
else
windower.add_to_chat(207, '[Domo] Debug is ' .. Debug.Status() .. '. Use //domo debug on | off.')
end
return
end
if command == 'leader' then
settings.assist = ''
settings.semi_auto = false
settings.autotarget = true
settings.force_leader = true
settings.role_set_by_user = true
settings.default_role = 'leader'
Domo_Save_Player_Settings(true)
-- Force leader hunting: clear stale assist-only targeting so Targeting()
-- falls through to the autotarget branch.
if not combat_locked_target_id then
    managed_target_id = nil
    support_return_target_id = nil
    pending_target_id = nil
    pending_target_time = 0
    engage_sent_target_id = nil
    combat_lock_time = nil
    combat_started = false
end
-- Quiet: mode is shown on the UI Role button.
return
end
-- SEMI-AUTO
-- You pick targets, walk and engage by hand. Once you are engaged Domo runs
-- the same combat logic as Leader and Follower (see Logic/Combat/Jobs/PlayMode.lua).
if command == 'semiauto' then
settings.semi_auto = true
settings.assist = ''
settings.autotarget = false
settings.force_leader = false
settings.role_set_by_user = true
settings.default_role = 'semi'
Domo_Save_Player_Settings(true)
-- Let go of leader/follower targeting, but never disturb an established fight.
local player = windower.ffxi.get_player()
if not combat_locked_target_id
and (not player or player.status ~= 1)
then
managed_target_id = nil
support_return_target_id = nil
pending_target_id = nil
pending_target_time = 0
engage_sent_target_id = nil
combat_lock_time = nil
combat_started = false
end
windower.ffxi.follow(0)
-- Quiet: Semi-Auto is shown on the UI Role button.
return
end
-- FOLLOWER
if command == 'follower' then
    -- Preserve the actual player-name capitalization.
    local name = raw_args[2] and tostring(raw_args[2]) or nil
    if name == '' then
        name = nil
    end
    -- "<t>" (or "t") means the current target.
    local target_only = false
    if name and (string.lower(name) == '<t>' or string.lower(name) == 't') then
        name = nil
        target_only = true
    end
    -- No name supplied: party leader -> whoever invited you -> your target.
    if not name then
        local how
        name, how = Resolve_Follow_Name(target_only)
        if not name then
            if how == 'self' then
                windower.add_to_chat(167, '[Domo] You are the party leader, so there is nobody to follow. Use //domo leader.')
            elseif target_only then
                windower.add_to_chat(167, '[Domo] Target a player first, then //domo follower <t>.')
            else
                windower.add_to_chat(
                    167,
                    '[Domo] Could not find anyone to follow: no party leader detected, ' ..
                    'nobody has invited you, and no player is targeted. ' ..
                    'Target the leader and try again, or //domo follower <name>.'
                )
            end
            return
        end
        windower.add_to_chat(2, '[Domo] Following ' .. name .. ' (' .. how .. ').')
    end
    settings.assist = name
    settings.semi_auto = false
    settings.autotarget = false
    settings.force_leader = false
    settings.role_set_by_user = true
    settings.default_role = 'follower'
    Domo_Save_Player_Settings(true)
    -- Clear stale leader-mode targeting, but never disturb
    -- an established fight.
    local player = windower.ffxi.get_player()
    if not combat_locked_target_id
        and (not player or player.status ~= 1)
    then
        managed_target_id = nil
        support_return_target_id = nil
        pending_target_id = nil
        pending_target_time = 0
        engage_sent_target_id = nil
        combat_lock_time = nil
        combat_started = false
    end
    -- Quiet: Follower mode is shown on the UI Role button.
    windower.send_command('input /assist ' .. name)
    if settings and settings.engage == false then
        windower.send_command(
            'wait 0.4; input /attack off'
        )
    end
    return
end
-- Grabs whatever mob is on <t> and locks Domo onto that exact name,
-- same as //domo target but filled in from your current target.
if command == 'fight' then
local player = windower.ffxi.get_player()
local current = windower.ffxi.get_mob_by_target('t')
if not current or not current.valid_target or not current.hpp or current.hpp <= 0 then
windower.add_to_chat(167, '[Domo] No valid target selected -- target the mob you want first, then //domo fight.')
return
end
if player and current.id == player.id then
windower.add_to_chat(167, "[Domo] That's you. Target a monster first.")
return
end
if Is_Party_Member(current.id) then
windower.add_to_chat(167, "[Domo] That's a party member/trust, not a monster.")
return
end
settings.target = current.name
local shown = (Format_Mob_Name and Format_Mob_Name(current)) or current.name
windower.add_to_chat(3, "[Domo] Now locked onto '" .. shown .. "' -- //domo target (no name) clears it.")
return
end
if command == 'rest' then
settings.rest_active = (args[2] ~= 'off')
windower.add_to_chat(3, 'Rest: ' .. tostring(settings.rest_active))
Domo_Save_Player_Settings(true)
return
end
if command == 'retrust' then
Snapshot_Trusts()
return
end
if command == 'burstmode' then
Update_Job_Profile()
Set_Nuke_Mode('burst')
return
end
if command == 'engage' then
local on = args[2] ~= 'off'
settings.engage = on
if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
windower.add_to_chat(3, '[Domo] Engage: ' .. (on and 'ON' or 'OFF'))
return
end
if command == 'mageengage' then
local on = args[2] ~= 'off'
settings.mage_engage = on
if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
windower.add_to_chat(3, '[Domo] Legacy mage engage (TP): ' .. tostring(on))
return
end
if command == 'aoe' then
local on = args[2] ~= 'off'
settings.aoe_mode = on
if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
windower.add_to_chat(3, '[Domo] AOE mode: ' .. tostring(on))
return
end
if command == 'impact' then
    settings.job_impact_enabled = args[2] ~= 'off'
    local ok_amb, BatchAMB = pcall(require, 'Logic/Combat/BatchAMB')
    if ok_amb and BatchAMB and BatchAMB.set_impact then
        BatchAMB.set_impact(settings.job_impact_enabled)
    end
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    windower.add_to_chat(3, '[Domo] Impact attempt: ' .. (settings.job_impact_enabled and 'ON' or 'OFF'))
    return
end
if command == 'freenuke' then
Update_Job_Profile()
Set_Nuke_Mode('free')
return
end
if command == 'wsmode' or command == 'wsbehavior' then
Update_Job_Profile()
Set_WS_Mode(args[2] or 'smart')
return
end
if command == 'wschain' then
    Update_Job_Profile()
    local action = args[2] or 'list'
    if action == 'list' then
        local chain = Get_Configured_WS_Chain and Get_Configured_WS_Chain() or {}
        if #chain == 0 then
            windower.add_to_chat(167, '[Domo] No preset WS sequence configured.')
        else
            for i, entry in ipairs(chain) do
                local label = entry.kind and (entry.value .. ' (' .. entry.kind .. ')') or (entry.name or entry[1])
                windower.add_to_chat(207, string.format('[Domo] %d. %s @ %d TP', i, tostring(label), tonumber(entry.tp or entry[2]) or Get_WS_TP_Threshold()))
            end
        end
        return
    elseif action == 'new' then
        New_WS_Preset_Chain()
        windower.add_to_chat(2, '[Domo] Started a new empty preset WS sequence.')
        return
    elseif action == 'clear' then
        Clear_WS_Preset_Chain()
        windower.add_to_chat(2, '[Domo] Preset WS sequence cleared; profile sequence will be used.')
        return
    elseif action == 'remove' then
        if Remove_WS_Preset_Entry(args[3]) then windower.add_to_chat(2, '[Domo] Removed preset step ' .. tostring(args[3]))
        else windower.add_to_chat(167, '[Domo] Invalid preset step number.') end
        return
    elseif action == 'add' or action == 'addprop' or action == 'addelement' then
        local tp = tonumber(raw_args[#raw_args])
        local last_is_tp = tp ~= nil
        local value_end = #raw_args - (last_is_tp and 1 or 0)
        local value = table.concat(raw_args, ' ', 3, value_end)
        local kind = action == 'add' and 'ws' or (action == 'addprop' and 'property' or 'element')
        local ok, why = Add_WS_Preset_Entry(kind, value, tp)
        if ok then windower.add_to_chat(2, '[Domo] Added preset step: ' .. value)
        else windower.add_to_chat(167, '[Domo] ' .. tostring(why)) end
        return
    end
    windower.add_to_chat(167, '[Domo] Use //domo wschain list|new|clear|remove <step>|add <WS name> [TP]|addprop <property> [TP]|addelement <element> [TP].')
    return
end
if command == 'partychain' then
Update_Job_Profile()
Set_WS_Mode('smart')
return
end
if command == 'chainmode' then
Update_Job_Profile()
Set_WS_Mode('preset')
return
end
if command == 'openmode' then
Update_Job_Profile()
Set_WS_Mode('smart')
return
end
end)
-- NOTE: HeadingTo, TurnToTarget and Combat now live in TargetLogic.lua.
-- NOTE:
-- Origin_Distance, Set_Origin and Path_To_Origin are now supplied by
-- TargetLogic.lua. They are intentionally not redefined here.
-- NOTE:
-- Is_Player_Pet, Find_Named_Target, Is_Targetable_Monster,
-- Find_Nearest_Target, Get_Party_Claim_Ids, Find_Party_Target,
-- Is_Legitimate_Target, Choose_Target, Follow_Monitor,
-- Target_Monitor and Targeting are supplied by TargetLogic.lua.
-- Their duplicate implementations have been removed from this file.
-- ENGINE
function Engine()
while Start_Engine do
local player = windower.ffxi.get_player()
if player then
Update_Job_Profile()
buffactive = convert_buff_list(player.buffs or {})
if Follower_Idle and Follower_Idle() then
-- FOLLOWER SAFETY: do nothing until the leader has started.
elseif isBusy < 1 then
if COR_Roll_Tick then pcall(COR_Roll_Tick) end
pcall(Combat)
else
isBusy = isBusy - 1
end
end
coroutine.sleep(1)
end
end
-- COMBAT
-- DNC ROTATION
function Try_DNC_Actions()
local player = windower.ffxi.get_player()
if not player or not player.vitals then return false end
if player.vitals.hpp and player.vitals.hpp <= 50 then
for _, waltz in ipairs(DNC_WALTZ_TIERS) do
local ability = res.job_abilities:with('name', waltz)
if ability
and Can_Cast_Ability(waltz)
and player.vitals.mp >= (ability.mp_cost or 0)
then
windower.add_to_chat(
167,
'[Domo] Emergency Waltz -- ' ..
waltz .. ' (' .. player.vitals.hpp .. '% HP)'
)
Cast_Ability(waltz)
return true
end
end
end
local target = windower.ffxi.get_mob_by_target('t')
if not target
or not target.distance
or math.sqrt(target.distance) > 5
then
return false
end
local stacks = buffactive['Finishing Move'] or 0
if (stacks >= 5 or dnc_flourish_pending)
and Can_Cast_Ability('Reverse Flourish')
then
windower.send_command('input /ja "Reverse Flourish" <me>')
isBusy = Action_Delay
dnc_flourish_pending = false
return true
end
if stacks < 5 and Can_Cast_Ability('Box Step') then
windower.send_command('input /ja "Box Step" <t>')
isBusy = Action_Delay
return true
end
return false
end
-- NOTE: Can_Cast_Spell, Cast_Spell, Cast_Spell_On, Cast_Ability (and the
-- other cast helpers) live in Logic/Combat/JobLogic.lua.
-- BUFF SYSTEM
-- True when at least one self buff is due and castable right now (used to let a buff
-- go before an ordinary nuke, see Combat.lua).
function Buffs_Due_Now()
if not settings.buffs_active or not active_profile then return false end
local now = os.clock()
for _, buff in ipairs(Job_Self_Buffs and Job_Self_Buffs() or active_profile.self_buffs or {}) do
local name = buff.name
if Job_Override_Name then name = Job_Override_Name(buff.name, current_job) end
if name then
local last = self_buff_last_cast[name]
if (not last or now - last >= (buff.interval or 20) * 60) and Can_Cast_Spell(name) then
return true
end
end
end
return false
end
function Buff_Tick()
if not settings.buffs_active or not active_profile then return end
if pending_cast and os.clock() - pending_cast.sent_at > 10 then
pending_cast = nil
end
if isBusy > 0 or isCasting or pending_cast then return end
-- A skillchain or magic burst in progress goes first; buffs resume right after it.
if Combat_Sequence_Active and Combat_Sequence_Active() then return end
local player = windower.ffxi.get_player()
if not player then return end
local now = os.clock()
Update_Job_Profile()
-- 1. DEBUFF LOGIC (With require_no_pet & post-ability logic)
if active_profile.debuffs then
Ensure_Debuff_Target()
local target = windower.ffxi.get_mob_by_target('t')
local pet = windower.ffxi.get_mob_by_target('pet')
if target
and target.hpp
and target.hpp > 0
and not Is_Blacklisted(target.name)
then
for _, debuff in ipairs(active_profile.debuffs) do
local last = debuff_last_cast[debuff.name]
local interval = (debuff.interval or 1) * 60
local pet_ok = true
if debuff.require_no_pet and pet then
pet_ok = false
end
-- GEO failsafe: if the profile marks a Luopan-creating geomancy spell
-- for pet recovery, a missing pet overrides the normal per-spell timer.
-- A living pet still blocks this path via require_no_pet above.
local pet_recovery_due = debuff.recast_if_no_pet and not pet
local debuff_due = pet_recovery_due or not last or now - last >= interval
if pet_ok and debuff_due then
-- Pre-ability check (e.g., Blaze of Glory)
if debuff.use_ability_before
and Can_Cast_Ability(debuff.use_ability_before)
then
Cast_Ability(debuff.use_ability_before)
return
end
local spell_target = debuff.target or '<t>'
local spell = res.spells:with('name', debuff.name)
if spell and Cast_Spell_On(debuff.name, spell_target) then
pending_cast = {
store = debuff_last_cast,
key = debuff.name,
spell_id = spell.id,
sent_at = now,
}
-- Post-ability sequence (e.g., Ecliptic Attrition)
if debuff.use_ability_after then
local follow_up = debuff.use_ability_after
coroutine.schedule(function()
coroutine.sleep(2.5)
if Can_Cast_Ability(follow_up) then
Cast_Ability(follow_up)
end
end, 0)
end
return
end
end
end
end
end
-- 2. JOB ABILITIES
for _, ability_name in ipairs(active_profile.job_abilities or {}) do
if Can_Cast_Ability(ability_name) then
Cast_Ability(ability_name)
return
end
end
-- 3. SELF BUFFS
for _, buff in ipairs(Job_Self_Buffs and Job_Self_Buffs() or active_profile.self_buffs or {}) do
-- Settings beat the profile: e.g. the RDM Enspell wheel replaces the profile's Enfire II.
local buff_name = buff.name
if Job_Override_Name then buff_name = Job_Override_Name(buff.name, current_job) end
local interval = (buff.interval or 20) * 60
local last = self_buff_last_cast[buff_name]
if buff_name and (not last or now - last >= interval) then
-- Optional ability first (GEO Bolster before the Indi spell). Skipped while its own
-- buff is still up; the spell itself follows on the next pass.
if buff.use_ability_before
and not (Has_Buff_Named and Has_Buff_Named(buff.use_ability_before))
and Can_Cast_Ability(buff.use_ability_before)
then
Cast_Ability(buff.use_ability_before)
return
end
local spell = res.spells:with('name', buff_name)
if spell and Cast_Spell_On(buff_name, '<me>') then
pending_cast = {
store = self_buff_last_cast,
key = buff_name,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
-- 4. SELF ABILITIES (Extended Pet & MP logic)
local self_ability_list = {}
for _, ab in ipairs(active_profile.self_abilities or {}) do
self_ability_list[#self_ability_list + 1] = ab
end
do
local sub = player.sub_job
if haste_samba_active and sub and subjob_abilities and subjob_abilities[sub] then
for _, ab in ipairs(subjob_abilities[sub]) do
self_ability_list[#self_ability_list + 1] = ab
end
end
end
for _, ab in ipairs(self_ability_list) do
local interval = (ab.interval or 20) * 60
local last = self_ability_last_cast[ab.name]
local due = not last or now - last >= interval
if due then
local pet_ok = true
local mp_ok = true
local pet = windower.ffxi.get_mob_by_target('pet')
if ab.require_pet and not pet then
pet_ok = false
elseif ab.max_pet_hpp and pet and pet.hpp and pet.hpp > ab.max_pet_hpp then
pet_ok = false
elseif ab.min_pet_hpp and pet and pet.hpp and pet.hpp < ab.min_pet_hpp then
pet_ok = false
end
if ab.max_mp_percent and player.vitals and player.vitals.mpp then
if player.vitals.mpp > ab.max_mp_percent then
mp_ok = false
end
end
-- Haste Samba and other gated abilities: never spam out of combat.
-- Self_Ability_Gates_Ok returns false for Haste Samba (handled by Combat).
local gates_ok = true
if Self_Ability_Gates_Ok then
gates_ok = Self_Ability_Gates_Ok(ab, player)
end
if pet_ok and mp_ok and gates_ok and Can_Cast_Ability(ab.name) then
Cast_Ability(ab.name)
self_ability_last_cast[ab.name] = now
return
elseif due and not gates_ok then
-- Mark the interval so we do not re-check every tick while gated.
self_ability_last_cast[ab.name] = now
end
end
end
-- 5. ENTRUST BUFFS
-- 5. ENTRUST BUFFS
if active_profile.entrust_buffs then
local info = windower.ffxi.get_info()
local me_zone = info and info.zone
local party = windower.ffxi.get_party()
entrust_ability_last_success =
entrust_ability_last_success or {}
for _, eb in ipairs(active_profile.entrust_buffs) do
local interval = (eb.interval or 1) * 60
local last = entrust_last_cast[eb.spell]
if not last or now - last >= interval then
local chosen_target = nil
-- Find an eligible party member for Entrust.
if type(eb.targets) == 'table'
and type(eb.targets.jobs) == 'table'
and party
then
for _, job in ipairs(eb.targets.jobs) do
if chosen_target then
break
end
for _, key in ipairs({
'p0', 'p1', 'p2', 'p3', 'p4', 'p5'
}) do
local member = party[key]
local mob = member and member.mob
if member
and member.name
and mob
and mob.id
and member.zone == me_zone
and not mob.is_npc
and key ~= 'p0'
and member.main_job == job
and mob.distance
and math.sqrt(mob.distance) <= 20
then
chosen_target = member.name
break
end
end
end
end
if chosen_target then
local ability_name = eb.ability or 'Entrust'
local last_attempt =
entrust_ability_last_attempt[ability_name]
local last_success =
entrust_ability_last_success[ability_name]
-- Attempt Entrust at most once every five seconds.
if not last_attempt or now - last_attempt >= 5 then
entrust_ability_last_attempt[ability_name] = now
if Can_Cast_Ability(ability_name) then
Cast_Ability(ability_name)
entrust_ability_last_success[ability_name] = now
else
-- A failed readiness check invalidates any
-- previous authorization to cast the Indi spell.
entrust_ability_last_success[ability_name] = nil
return
end
-- Allow the ability command time to process.
return
end
-- Don't cast Indi if the latest ability attempt failed.
if not last_success or last_success < last_attempt then
return
end
local spell = res.spells:with('name', eb.spell)
if spell
and Cast_Spell_On(eb.spell, chosen_target)
then
pending_cast = {
store = entrust_last_cast,
key = eb.spell,
spell_id = spell.id,
sent_at = now,
}
-- Consume the authorization after sending the spell.
entrust_ability_last_success[ability_name] = nil
return
end
end
end
end
end
-- 6. PARTY BUFFS
if active_profile.party_buffs then
local me_zone = windower.ffxi.get_info().zone
local party = windower.ffxi.get_party()
for _, pb in ipairs(active_profile.party_buffs) do
local spell_name = pb.spell
local interval = (pb.interval or 6) * 60
local range = pb.range or 20
local targets = {}
if pb.targets == 'ALL_PLAYERS' then
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and m.zone == me_zone
and not m.mob.is_npc
and (pb.self or key ~= 'p0')
and not Is_Haste_Blacklisted(m.name)
and m.mob.distance
and math.sqrt(m.mob.distance) <= range
then
targets[#targets + 1] = m.name
end
end
end
elseif type(pb.targets) == 'table' and pb.targets.jobs then
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and m.zone == me_zone
and not m.mob.is_npc
and (pb.self or key ~= 'p0')
and m.mob.distance
and math.sqrt(m.mob.distance) <= range
then
for _, job in ipairs(pb.targets.jobs) do
if m.main_job == job then
targets[#targets + 1] = m.name
break
end
end
end
end
end
end
for _, tname in ipairs(targets) do
local cache_key = spell_name .. ':' .. tname
local last = party_buff_last_cast[cache_key]
if not last or now - last >= interval then
local spell = res.spells:with('name', spell_name)
if spell and Cast_Spell_On(spell_name, tname) then
pending_cast = {
store = party_buff_last_cast,
key = cache_key,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
end
end
-- 7. HASTE HANDLING
if active_profile.haste_active and not active_profile.party_buffs then
local self_interval = (active_profile.haste_self_interval or 20) * 60
local self_last = haste_last_cast.me
local haste_spell = active_profile.haste_spell or 'Haste II'
if not self_last or now - self_last >= self_interval then
local spell = res.spells:with('name', haste_spell)
if spell and Cast_Spell_On(haste_spell, '<me>') then
pending_cast = {
store = haste_last_cast,
key = 'me',
spell_id = spell.id,
sent_at = now,
}
return
end
end
local party_interval = (active_profile.haste_party_interval or 6) * 60
local haste_targets = active_profile.haste_targets
local me_zone = windower.ffxi.get_info().zone
if haste_targets == 'ALL_PLAYERS' then
haste_targets = {}
local party = windower.ffxi.get_party()
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and key ~= 'p0'
and m.zone == me_zone
and not m.mob.is_npc
and not Is_Haste_Blacklisted(m.name)
and m.mob.distance
and math.sqrt(m.mob.distance) <= 20
then
haste_targets[#haste_targets + 1] = m.name
end
end
end
end
for _, tname in ipairs(haste_targets or {}) do
local last = haste_last_cast[tname]
if not last or now - last >= party_interval then
local spell = res.spells:with('name', haste_spell)
if spell and Cast_Spell_On(haste_spell, tname) then
pending_cast = {
store = haste_last_cast,
key = tname,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
end
-- 8. REFRESH HANDLING
if active_profile.refresh_targets and not active_profile.party_buffs then
local refresh = active_profile.refresh_targets
local interval = (refresh.interval or 6) * 60
local spell_name = refresh.spell or 'Refresh III'
local me_zone = windower.ffxi.get_info().zone
local party = windower.ffxi.get_party()
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and m.zone == me_zone
and not m.mob.is_npc
and m.mob.distance
and math.sqrt(m.mob.distance) <= 20
then
local allowed = false
for _, job in ipairs(refresh.jobs or {}) do
if m.main_job == job then
allowed = true
break
end
end
if allowed then
local cache_key = 'refresh:' .. m.name
local last = refresh_last_cast[cache_key]
if not last or now - last >= interval then
local spell = res.spells:with('name', spell_name)
if spell and Cast_Spell_On(spell_name, m.name) then
pending_cast = {
store = refresh_last_cast,
key = cache_key,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
end
end
end
end
end
function Buff_Monitor()
while Start_Engine do
-- FOLLOWER SAFETY: no buffing until the leader has started.
if not (Follower_Idle and Follower_Idle()) then
Yield_Safe_Pcall(Buff_Tick)
end
coroutine.sleep(1)
end
end
-- AUTOMATIC CURING
function Party_Has_WHM()
local party = windower.ffxi.get_party()
if not party then return false end
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m then
if m.main_job == 'WHM' or m.job == 'WHM' then
return true
end
if m.mob and m.mob.main_job == 'WHM' then
return true
end
end
end
return false
end
function Cure_Bot_Tick()
if not settings.cure_active or not active_profile then return end
Update_Job_Profile()
local cure_active = active_profile.cure_bot_active
if current_job == 'SCH' and active_profile.cure_bot_if_no_whm then
cure_active = not Party_Has_WHM()
end
-- FAILSAFE CURING
local failsafe = false
if not cure_active and active_profile.emergency_cure then
cure_active = true
failsafe = true
end
if not cure_active then return end
if pending_cast and os.clock() - pending_cast.sent_at > 10 then
pending_cast = nil
end
if isBusy > 0 or isCasting or pending_cast then return end
local player = windower.ffxi.get_player()
if not player then return end
local party = windower.ffxi.get_party()
if not party then return end
local worst_member, worst_hpp = nil, 999
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m and m.hp and m.hp > 0 and m.hpp and m.hpp < worst_hpp then
worst_hpp = m.hpp
worst_member = m
end
end
local threshold =
failsafe
and (active_profile.emergency_cure_threshold or 25)
or 75
if not worst_member or worst_hpp > threshold then return end
local target_name =
worst_member.name
or (worst_member.mob and worst_member.mob.name)
if not target_name then return end
local max_hp = worst_member.hp / (worst_hpp / 100)
local missing_hp = math.floor(max_hp - worst_member.hp)
if missing_hp <= 0 then return end
local target = (target_name == player.name) and '<me>' or target_name
if failsafe then
windower.add_to_chat(
167,
'[Domo] Failsafe cure -- ' ..
target_name .. ' at ' .. worst_hpp .. '% HP, no healer response'
)
end
for _, tier in ipairs(active_profile.cure_tiers or {}) do
local min_m = tier.min_missing or 0
local max_m = tier.max_missing or 999999
if missing_hp >= min_m and missing_hp <= max_m then
for _, spell_name in ipairs(tier.spells) do
if Cast_Spell_On(spell_name, target) then
return
end
end
return
end
end
end
function Cure_Monitor()
while Start_Engine do
-- FOLLOWER SAFETY: no curing until the leader has started.
if not (Follower_Idle and Follower_Idle()) then
pcall(Cure_Bot_Tick)
end
coroutine.sleep(0.5)
end
end
-- TRUST
function convert_buff_list(bufflist)
local buffs = {}
for _, buff_id in pairs(bufflist or {}) do
local buff = res.buffs[buff_id]
if buff then
if buff.english then
buffs[buff.english] = (buffs[buff.english] or 0) + 1
end
buffs[buff_id] = (buffs[buff_id] or 0) + 1
end
end
return buffs
end
-- INIT
Update_Job_Profile()
-- Craft automation tick (no-op unless Start Craft is on).
if not Craft_Tick_Started and Craft_Tick then
    Craft_Tick_Started = true
    coroutine.schedule(function()
        while true do
            if Craft_Tick then pcall(Craft_Tick) end
            coroutine.sleep(1)
        end
    end, 2)
end
-- Abyssea + Cleanup / Escha / job utility ticks.
-- These run whenever Domo is loaded — they do NOT require //domo start.
-- That way Chests, Auto-Trash, Escha reliquaries, etc. work while idle.
if not Domo_Utility_Ticks_Started then
    Domo_Utility_Ticks_Started = true
    coroutine.schedule(function()
        while true do
            -- isBusy is normally decremented only inside Engine() (Start_Engine).
            -- Without that, a chest/reliquary open would leave isBusy stuck > 0
            -- and Idle_And_Free() would permanently block further cleanup.
            if not Start_Engine and (isBusy or 0) > 0 then
                isBusy = isBusy - 1
            end
            -- WATCHDOG: a cast flag that never clears makes every helper (Sneak,
            -- Invisible, Pharmacy, Gather, trust summons) silently do nothing.
            -- Clear a pending cast older than 10s and an isCasting stuck for 20s.
            if pending_cast and pending_cast.sent_at and os.clock() - pending_cast.sent_at > 10 then
                pending_cast = nil
            end
            if isCasting then
                cast_stuck_since = cast_stuck_since or os.clock()
                if os.clock() - cast_stuck_since > 20 then
                    isCasting = false
                    cast_stuck_since = nil
                    windower.add_to_chat(207, '[Domo] A cast flag was stuck; cleared it.')
                end
            else
                cast_stuck_since = nil
            end
            if Abyssea_Try_Proc and (abyssea_mode or 'off') ~= 'off' then
                local t = windower.ffxi.get_mob_by_target('t')
                pcall(Abyssea_Try_Proc, t)
            end
            if Cleanup_Tick then pcall(Cleanup_Tick) end
            if Escha_Tick then pcall(Escha_Tick) end
            if Bcnm_Tick then pcall(Bcnm_Tick) end
            -- Trust summons work while Domo is stopped too (no-op when it runs).
            if Trust_Manual_Tick then pcall(Trust_Manual_Tick) end
            if Nin_Tick_Utsusemi then pcall(Nin_Tick_Utsusemi) end
            if Mnk_Tick then pcall(Mnk_Tick) end
            if Pharmacy_Tick then pcall(Pharmacy_Tick) end
            if Healer_Tick then pcall(Healer_Tick) end
            if Gather_Tick then pcall(Gather_Tick) end
            coroutine.sleep(1.2)
        end
    end, 3)
end
