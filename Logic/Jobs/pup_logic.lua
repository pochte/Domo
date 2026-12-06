-- PUP LOGIC (automaton / pet control)
-- Loaded when profile is PUP (see Load_Profile_Logic in Domo.lua).
--
-- Job Settings (UI wheel):
--   settings.job_pup_head      — Harlequin / Valoredge / Sharpshot / Stormwaker / Soulsoother / Spiritreaver
--   settings.job_pup_frame     — Harlequin / Valoredge / Sharpshot / Stormwaker
--   settings.job_pup_maneuver  — Melee / Tank / Ranged / Magic / Heal / Nuke / Off
--
-- Head + Frame are player equip (Automaton menu, pet Deactivated).
-- Maneuver preset is what Pup_Tick will maintain once pet upkeep is coded.
--
-- Future work:
--   * Activate / Deus Ex Automata if no pet
--   * Deploy on engage, Retrieve on disengage
--   * Maintain Job_PUP_Maneuver_Elements()
--   * Repair under HP% (oils)
--   * Cooldown when overloaded

function Is_Pup_Job()
    local p = windower.ffxi.get_player()
    return p and (p.main_job == 'PUP' or p.sub_job == 'PUP')
end

function Pup_Head()
    if Job_PUP_Head then return Job_PUP_Head() end
    return (settings and settings.job_pup_head) or 'Valoredge'
end

function Pup_Frame()
    if Job_PUP_Frame then return Job_PUP_Frame() end
    return (settings and settings.job_pup_frame) or 'Valoredge'
end

function Pup_Maneuver_Preset()
    if Job_PUP_Maneuver then return Job_PUP_Maneuver() end
    return (settings and settings.job_pup_maneuver) or 'Melee'
end

function Pup_Maneuver_Elements()
    if Job_PUP_Maneuver_Elements then
        return Job_PUP_Maneuver_Elements()
    end
    return { 'Fire', 'Light', 'Wind' }
end

-- Placeholder: does nothing until pet maintenance is designed.
function Pup_Tick()
    if not Is_Pup_Job() then
        return false
    end
    -- TODO: Activate / Deploy / maintain Pup_Maneuver_Elements() / Repair / Cooldown
    return false
end
