-- ============================================================================
-- Logic/Combat/Weaponskill/Controller.lua
-- Active weaponskill/skillchain execution monitor.
-- Uses the packet-backed state from Logic/Combat/skillchain.lua; this module
-- does not estimate skillchain windows with local timers.
-- ============================================================================
function SC_Monitor()
    while Start_Engine do
        local player = windower.ffxi.get_player()
        local mode = Get_WS_Mode and Get_WS_Mode() or 'smart'
        if player
            and mode ~= 'none'
            and mode ~= 'spam'
            and not ((current_job == 'RDM' or current_job == 'GEO') and Debuff_Pending and Debuff_Pending())
            and player.status == 1
            and isBusy < 1
            and not (Follower_Idle and Follower_Idle())
        then
            local target = windower.ffxi.get_mob_by_target('t')
            if target and target.id and sc_ready and sc_ready(target.id)
                and active_profile
                and (active_profile.use_weaponskills ~= false
                    or (active_profile.auto_engage == false and Mage_Engage_Enabled and Mage_Engage_Enabled()))
            then
                local selected = nil
                if mode == 'preset' then
                    local chain = Get_WS_Chain()
                    local step = sc_get_step and sc_get_step(target.id)
                    local next_entry = step and chain and chain[step + 1]
                    local required_tp = next_entry and (next_entry.tp or next_entry[2]) or Get_WS_TP_Threshold()
                    if next_entry and player.vitals.tp >= (required_tp or Get_WS_TP_Threshold()) then
                        selected = Resolve_Preset_WS and Resolve_Preset_WS(next_entry, target.id)
                    end
                elseif mode == 'smart' and player.vitals.tp >= 1000 then
                    local ranked = sc_rank_ws and sc_rank_ws(target.id, Get_Party_Prefer()) or {}
                    for i = #ranked, 1, -1 do
                        if not Knows_WS or not Knows_WS(ranked[i].name) then table.remove(ranked, i) end
                    end
                    local priority = Get_Smart_Chain_Priority and Get_Smart_Chain_Priority() or {}
                    local prefer = Get_Party_Prefer and Get_Party_Prefer() or {}
                    table.sort(ranked, function(a, b)
                        local pa, pb = priority[a.result] or 999, priority[b.result] or 999
                        if pa ~= pb then return pa < pb end
                        if a.level ~= b.level then return a.level > b.level end
                        local fa, fb = prefer[a.name] or 999, prefer[b.name] or 999
                        if fa ~= fb then return fa < fb end
                        return a.name < b.name
                    end)
                    selected = ranked[1] and ranked[1].name or nil
                end
                if selected then
                    windower.send_command('input /ws "' .. selected .. '" <t>')
                    isBusy = Action_Delay
                    dnc_flourish_pending = true
                end
            end
        end
        coroutine.sleep(0.5)
    end
end
