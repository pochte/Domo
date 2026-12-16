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
            { label = 'Use Profile Default', cmd = 'food clear',
              tip = 'Clear your pick and fall back to the job profile food.' },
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
