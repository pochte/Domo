-- BRD JOB PROFILE 
--
-- Bard -- Party songs, self buffs.
--
-- Loaded by Domo.lua into JOB_PROFILES.BRD 
JOB_PROFILES.BRD = {
	-- MELEE / ENGAGE SETTINGS
	auto_engage = true,
	use_weaponskills = true,
	haste_active = false,
	self_buffs = {},
	-- PARTY SONGS
	party_buffs = {
		{
			spell    = 'Honor March',
			targets  = 'ALL_PLAYERS',
			interval = 3,
			range    = 20,
			self     = true,
		},
		{
			spell    = "Knight's Minne V",
			targets  = 'ALL_PLAYERS',
			interval = 3,
			range    = 20,
			self     = true,
		},
	},
	ws_sc_starter = {
		"Rudra's Storm",
		1000,
	},
	ws_sc_closers = {
		"Rudra's Storm",
	},
	ws_sc_chain = {
		{ "Rudra's Storm", 1000 },
		{ 'Evisceration', 1000 },
		{ "Rudra's Storm", 1000 },
	},
	needed_buffs = {},
	food = 'Red Curry Bun',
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
