-- MNK LOGIC (main or sub MNK)
-- Chi Blast modes: off | pull | fight
--   pull  — use Chi Blast as a ranged open / pull only
--   fight — during combat, only at high Boost and not mid-skillchain
mnk_boost_charges = mnk_boost_charges or 0
local last_chi = 0
local CHI_GAP = 4.0
local BOOST_MAX = 3  -- treat this many Boosts as "max" before Chi Blast in fight mode
function Is_Mnk_Job()
    local p = windower.ffxi.get_player()
    return p and (p.main_job == 'MNK' or p.sub_job == 'MNK')
end
function Is_Mnk_Main()
    local p = windower.ffxi.get_player()
    return p and p.main_job == 'MNK'
end
-- off | pull | fight
function Mnk_Chi_Mode()
    local v = settings and settings.job_mnk_chi_mode
    if v == 'fight' or v == 'pull' or v == 'off' then return v end
    return 'pull'  -- default: pull-only is safer
end
function Mnk_Cycle_Chi_Mode()
    local order = { 'off', 'pull', 'fight' }
    local cur = Mnk_Chi_Mode()
    local idx = 1
    for i, m in ipairs(order) do
        if m == cur then idx = i break end
    end
    local n = order[(idx % #order) + 1]
    if settings then
        settings.job_mnk_chi_mode = n
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return n
end
function Mnk_Chi_Label()
    local m = Mnk_Chi_Mode()
    if m == 'fight' then return 'Chi Blast: FIGHT'
    elseif m == 'pull' then return 'Chi Blast: PULL'
    end
    return 'Chi Blast: OFF'
end
local function Mid_Skillchain()
    local t = windower.ffxi.get_mob_by_target('t')
    if not t then return false end
    if Chain_Wants_Window and Chain_Wants_Window(t) then return true end
    if sc_get_step then
        local step = sc_get_step(t.id)
        local chain = Get_WS_Chain and Get_WS_Chain()
        if step and chain and #chain > 0 and step < #chain then
            local next_entry = chain[step + 1]
            return not Resolve_Preset_WS or Resolve_Preset_WS(next_entry, t.id) ~= nil
        end
    end
    return false
end
local function Has_Boost()
    if not buffactive then return false end
    return buffactive['Boost'] or buffactive[45] or false
end
-- Track Boost uses (category 6 JA)
windower.register_event('action', function(act)
    if not Is_Mnk_Job() then return end
    local me = windower.ffxi.get_player()
    if not me or act.actor_id ~= me.id then return end
    if act.category ~= 6 then return end
    local ab = res and res.job_abilities and res.job_abilities[act.param]
    local name = ab and (ab.en or ab.english)
    if not name then return end
    if name == 'Boost' then
        mnk_boost_charges = (mnk_boost_charges or 0) + 1
    elseif name == 'Chi Blast' then
        mnk_boost_charges = 0
    end
end)
function Mnk_Can_Chi_Blast_Fight()
    if Mnk_Chi_Mode() ~= 'fight' then return false end
    if not Is_Mnk_Job() then return false end
    if Mid_Skillchain() then return false end
    if os.clock() - (last_chi or 0) < CHI_GAP then return false end
    -- Max Boost stacks: enough Boost charges OR Boost buff up after several Boosts
    if (mnk_boost_charges or 0) < BOOST_MAX and not ((mnk_boost_charges or 0) >= 2 and Has_Boost()) then
        return false
    end
    return true
end
function Mnk_Can_Chi_Blast_Pull()
    return Mnk_Chi_Mode() == 'pull' or Mnk_Chi_Mode() == 'fight'
end
function Mnk_Try_Chi_Blast()
    if not Is_Mnk_Job() then return false end
    if isCasting or (isBusy or 0) > 0 then return false end
    if not Mnk_Can_Chi_Blast_Fight() then return false end
    last_chi = os.clock()
    windower.send_command('input /ja "Chi Blast" <t>')
    isBusy = math.max(isBusy or 0, 2)
    mnk_boost_charges = 0
    return true
end
-- Prefer Boost when below fight Chi threshold and engaged
function Mnk_Try_Boost()
    if not Is_Mnk_Job() then return false end
    if Mnk_Chi_Mode() == 'off' then return false end
    if isCasting or (isBusy or 0) > 0 then return false end
    local p = windower.ffxi.get_player()
    if not p or p.status ~= 1 then return false end
    if Mnk_Chi_Mode() == 'fight' and (mnk_boost_charges or 0) >= BOOST_MAX then
        return false
    end
    if Mid_Skillchain() then return false end
    windower.send_command('input /ja "Boost" <me>')
    isBusy = math.max(isBusy or 0, 1.5)
    return true
end
function Mnk_Tick()
    if not Is_Mnk_Job() or not Is_Mnk_Main() then
        -- sub MNK: still allow Chi if mode set, but keep light
        if not Is_Mnk_Job() then return end
    end
    if Mnk_Try_Chi_Blast() then return end
    if Mnk_Chi_Mode() == 'fight' and Mnk_Try_Boost() then return end
end
