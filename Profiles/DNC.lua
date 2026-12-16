-- DNC JOB PROFILE
-- Dancer weaponskill and rotation settings. Most of DNC lives in dnc_logic.

JOB_PROFILES.DNC = {
	auto_engage = true,
	use_weaponskills = true,

	haste_active = false,
	self_buffs = {},

	ws_sc_starter = { "Rudra's Storm", 2000 },
	ws_sc_closers = { "Rudra's Storm" },

--Dnc_logic Plug
	dnc_rotation = true,
	food = 'Soy Ramen',
}
-- [BatchC_ProfileSchema]
PreferredTrusts = {}
BackupTrusts    = {}
JobSettingsExtra = {
    WSMode          = "Party Chain",
    MagicType       = "Fire",
    HighTierNuke    = "MB Only",
    ImpactEnabled   = false,
}
