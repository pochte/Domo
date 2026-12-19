-- sections/job.lua — Job tab
-- Food auto-eat + inventory food slots + job settings slots.
-- Helpers from UI_H (set by UI.lua before dofile)
local H = UI_H or {}
local Run = H.Run
local On_Off = H.On_Off
local Cycle_Button = H.Cycle_Button
local Zone_Group = H.Zone_Group
local Trust_Slots = H.Trust_Slots
local Bump_Radius = H.Bump_Radius
local Radius_Tip = H.Radius_Tip
local With_Target = H.With_Target
local ROLE_CYCLE = H.ROLE_CYCLE
local NUKE_CYCLE = H.NUKE_CYCLE
local WS_CYCLE = H.WS_CYCLE
local SKIN_CYCLE = H.SKIN_CYCLE
local cleanup_collapsed = H.cleanup_collapsed
local Accordion_Open_Group = H.Accordion_Open_Group
-- Preferred-food buttons (P1/P2/P3 for the current main job, saved in
-- settings/foodsettings.xml). Click cycles through the job's foods, their NQ/HQ
-- versions, and whatever food is in inventory. '*' marks the one in use now.
function JobFood_Priority_Button(slot)
    local n = slot:sub(2)
    return {
        label = 'P' .. n,
        tip = 'Preferred food #' .. n .. ' for this job. Click to cycle (includes the NQ/HQ version). Auto-eat uses the first one you have in inventory; a food you click in the list below overrides these.',
        run = function()
            if not Food_Cycle_Priority then return end
            local name = Food_Cycle_Priority(nil, slot)
            windower.add_to_chat(3, '[Domo] Food P' .. n .. ': ' .. tostring(name))
        end,
        dynamic_label = function()
            if not Food_Get_Priorities then return 'P' .. n .. ': (n/a)' end
            local pr = Food_Get_Priorities()
            local active = Food_Active_Slot and Food_Active_Slot() or nil
            local sel = Get_Selected_Food and Get_Selected_Food() or nil
            local mark = (active == slot and not sel) and '* ' or ''
            return mark .. 'P' .. n .. ': ' .. tostring(pr[slot] or '')
        end,
    }
end
UI_SEC_JOB = {
    {
        tab = 3,
        title = 'FOOD: auto-eat',
        buttons = {
            { label = 'Food', On_Off('food', function()
-- [Hotfix_TwilightImpactJobs]
TWILIGHT_IMPACT_JOBS = {
    WHM = true, BLM = true, RDM = true, DRK = true,
    SMN = true, SCH = true, GEO = true,
}
function JobUI_CanEquipTwilightCloak(main_job)
    return TWILIGHT_IMPACT_JOBS[(main_job or ''):upper()] == true
end
return settings and settings.food_active ~= false
            end), tip = 'Turn automatic food use on or off. Selection is kept.' },
            { label = 'Refresh List', cmd = 'food list', tip = 'Re-scan inventory for food items.' },
            { label = 'Use Priority List', cmd = 'food clear',
              tip = 'Clear your clicked pick and go back to this job\'s P1/P2/P3 list below.' },
        },
    },
    {
        tab = 3,
        title = 'FOOD: preferred for this job (click to change)',
        buttons = {
            JobFood_Priority_Button('p1'),
            JobFood_Priority_Button('p2'),
            JobFood_Priority_Button('p3'),
        },
    },
    {
        tab = 3,
        title = 'FOOD: in inventory (click to select)',
        foods = true,
        buttons = {},
    },
    {
        tab = 3,
        title = 'JOB: options by job',
        job_settings = true,
        buttons = {},
    },
}
