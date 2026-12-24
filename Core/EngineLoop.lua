-- ============================================================================
-- Core/EngineLoop.lua
-- Legacy engine/command copy. Active weaponskill selection and SC_Monitor live in Weaponskill/.
-- ============================================================================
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
print('//domo chainmode   (fire the full ordered ws_sc_chain)')
print('//domo partychain  (continue any open skillchain with the best weaponskill)')
print('//domo openmode    (opener + closers only)')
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
local restart = Start_Engine and '; wait 3; domo start' or ''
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
if command == 'npc' then
    if Npc_Command then
        Npc_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Summon NPC is not loaded (Logic/Combat/Party/NpcSummon.lua).')
    end
    return
end
if command == 'bd' or command == 'distance' then
    if Bd_Command then Bd_Command(args) end
    return
end
if command == 'danger' then
    if Danger_Command then Danger_Command(args) end
    return
end
if command == 'mirror' then
    if Mirror_Command then Mirror_Command(args) end
    return
end
if command == 'sniff' then
    if Sniffer_Command then
        Sniffer_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Sniffer is not loaded (Logic/Sniffer.lua).')
    end
    return
end
if command == 'vw' or command == 'voidwalker' then
    if Voidwalker_Command then
        Voidwalker_Command(raw_args)
    else
        windower.add_to_chat(167, '[Domo] Voidwalker is not loaded (Logic/Combat/Jobs/VoidwalkerLogic.lua).')
    end
    return
end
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
local raw_target = table.concat(raw_args, ' ', 2)
settings.target = (raw_target ~= '' and raw_target) or (args[2] or '')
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
    local name = table.concat(raw_args, ' ', 2)
    name = (name or ''):gsub("^[\"'](.*)[\"']$", '%1'):match('^%s*(.-)%s*$') or ''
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
windower.add_to_chat(2, 'Origin radius set to ' .. origin_radius .. ' yalms')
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
if Debug and Debug.Set_Enabled then Debug.Set_Enabled(true) end
windower.add_to_chat(207, '[Domo] Debug: ON')
elseif state == 'off' then
if Debug and Debug.Set_Enabled then Debug.Set_Enabled(false) end
windower.add_to_chat(207, '[Domo] Debug: OFF')
else
local dbg_state = (Debug and (Debug.enabled or (Debug.Status and Debug.Status() == 'ON'))) and 'ON' or 'OFF'
windower.add_to_chat(207, '[Domo] Debug is ' .. dbg_state)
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
if not combat_locked_target_id then
    managed_target_id = nil
    support_return_target_id = nil
    pending_target_id = nil
    pending_target_time = 0
    engage_sent_target_id = nil
    combat_lock_time = nil
    combat_started = false
end
return
end
-- SEMI-AUTO
if command == 'semiauto' then
settings.semi_auto = true
settings.assist = ''
settings.autotarget = false
settings.force_leader = false
settings.role_set_by_user = true
settings.default_role = 'semi'
Domo_Save_Player_Settings(true)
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
return
end
-- FOLLOWER
if command == 'follower' then
    local name = raw_args[2] and tostring(raw_args[2]) or nil
    if name == '' then
        name = nil
    end
    local target_only = false
    if name and (string.lower(name) == '<t>' or string.lower(name) == 't') then
        name = nil
        target_only = true
    end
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
    windower.send_command('input /assist ' .. name)
    if active_profile
        and active_profile.auto_engage == false
    then
        windower.send_command(
            'wait 0.4; input /attack off'
        )
    end
    return
end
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
if command == 'freenuke' then
Update_Job_Profile()
Set_Nuke_Mode('free')
return
end
if command == 'partychain' then
Update_Job_Profile()
Set_WS_Mode('party')
return
end
if command == 'chainmode' then
Update_Job_Profile()
Set_WS_Mode('chain')
return
end
if command == 'openmode' then
Update_Job_Profile()
Set_WS_Mode('open')
return
end
end)
-- WEAPONSKILLS
-- ENGINE
function Engine()
    while Start_Engine do
        local player = windower.ffxi.get_player()

        if player then
            Update_Job_Profile()
            buffactive = convert_buff_list(player.buffs or {})

            if RemFarm and RemFarm.active and RemFarm.tick then
                RemFarm.tick()
            end

            if GazeGuard and GazeGuard.tick then
                GazeGuard.tick()
            end

            -- GazeGuard blocks combat for this tick only. Never return from
            -- Engine() here, or the engine coroutine would terminate.
            local gaze_blocked =
                GazeGuard
                and GazeGuard.should_block_combat
                and GazeGuard.should_block_combat()

            if not gaze_blocked then
                if Follower_Idle and Follower_Idle() then
                    -- FOLLOWER SAFETY: do nothing until the leader has started.
                elseif isBusy < 1 then
                    if COR_Roll_Tick then
                        pcall(COR_Roll_Tick)
                    end
                    pcall(Combat)
                else
                    isBusy = isBusy - 1
                end
            end
        end

        coroutine.sleep(1)
    end
end
