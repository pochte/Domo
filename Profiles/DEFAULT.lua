    
-- DEFAULT JOB PROFILE 
--
-- Fallback profile used for any job without a dedicated profile.
--
-- Loaded by Domo.lua into JOB_PROFILES.DEFAULT 

JOB_PROFILES.DEFAULT = {

	auto_engage = false,
	use_weaponskills = false,

	haste_active = false,
	self_buffs = {},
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
