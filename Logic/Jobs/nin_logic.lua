-- NIN LOGIC
-- Loaded for everyone. Active helpers run when main OR sub is NIN.
-- Owns: presence checks, utsusemi preference, tool awareness hooks,
-- and preferred ninjutsu element for magic burst (via JobSettings).

function Nin_Player()
    return windower.ffxi.get_player()
end

-- True if this character has Ninja as main or support job.
function Is_Nin_Job()
    local p = Nin_Player()
    if not p then return false end
    return p.main_job == 'NIN' or p.sub_job == 'NIN'
end

function Is_Nin_Main()
    local p = Nin_Player()
    return p and p.main_job == 'NIN'
end

function Is_Nin_Sub()
    local p = Nin_Player()
    return p and p.sub_job == 'NIN' and p.main_job ~= 'NIN'
end

-- Utsusemi toggle from Job Settings (default ON).
function Nin_Utsusemi_Enabled()
    if Job_NIN_Utsusemi then
        return Job_NIN_Utsusemi()
    end
    return true
end

-- Preferred ninjutsu family for bursts: Fire, Blizzard, … or nil (Auto).
function Nin_Preferred_Element_Family()
    if not Is_Nin_Job() then
        return nil
    end
    if Job_NIN_Element then
        local el = Job_NIN_Element()
        if not el or el == '' or string.lower(el) == 'auto' then
            return nil
        end
        local map = {
            Fire = 'Fire', Blizzard = 'Blizzard', Aero = 'Aero',
            Stone = 'Stone', Thunder = 'Thunder', Water = 'Water',
            Ice = 'Blizzard', Wind = 'Aero', Earth = 'Stone',
            Lightning = 'Thunder', Light = 'Thunder', Dark = 'Blizzard',
        }
        return map[el] or el
    end
    return nil
end

-- Shadows low? (buff 66 = Copy Image, 444–446 = higher tiers in some builds)
function Nin_Needs_Utsusemi()
    if not Is_Nin_Job() or not Nin_Utsusemi_Enabled() then
        return false
    end
    if not buffactive then return true end
    -- Any Copy Image stack counts as “has shadows”
    if buffactive[66] or buffactive['Copy Image']
        or buffactive['Copy Image (2)'] or buffactive['Copy Image (3)']
        or buffactive['Copy Image (4+)'] then
        return false
    end
    return true
end

-- Optional combat tick: keep shadows up when NIN main/sub and toggle on.
-- Safe no-op if casting/busy; uses Ni then Ichi.
function Nin_Tick_Utsusemi()
    if not Is_Nin_Job() or not Nin_Utsusemi_Enabled() then
        return false
    end
    if not Nin_Needs_Utsusemi() then
        return false
    end
    if isCasting or (isBusy or 0) > 0 then
        return false
    end
    local p = Nin_Player()
    if not p or p.status == 2 or p.status == 3 then
        return false
    end
    -- Prefer Ni, fall back Ichi
    windower.send_command('input /ma "Utsusemi: Ni" <me>')
    isBusy = math.max(isBusy or 0, 2)
    
-- [BatchA_UtsuHook]
local BatchAUtsu = require('Logic/Jobs/BatchAUtsu')
function NinLogic_BatchA_CastShadows(min_shadows)
    return BatchAUtsu.try_cast_utsusemi(min_shadows)
end

return true
end
