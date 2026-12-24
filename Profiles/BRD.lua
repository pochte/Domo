-- BRD JOB PROFILE
--
-- Bard: songs for the party, debuff songs on the enemy.
--
-- BUFF SONGS are not listed here. Logic/Combat/Jobs/brd_logic.lua sings the set picked in the
-- Job tab (4 or 5 songs, Honor March and Aria toggles; see Job_BRD_Songs in JobSettings.lua).
-- It casts each song once on yourself (a party song covers everyone in range), tries the
-- highest tier first and drops down if you don't have it, and recasts when the buff is
-- missing or about to run low. Default order: March, Valor Minuet V, Blade Madrigal,
-- (Aria of Passion), (Sentinel's Scherzo on 5 songs), then Mage's Ballad for the mages.
--
-- DEBUFF SONGS go on the enemy once per mob, each entry tried from the highest tier down:
--   Elegy     slows the enemy (Carnage Elegy is the stronger one).
--   Requiem   damage over time. Switch it off in the Job tab for mobs it is bad against.
--   Lullaby   puts the enemy to sleep (Horde = area). Situational, off by default.
--
-- Loaded by Domo.lua into JOB_PROFILES.BRD
JOB_PROFILES.BRD = {
	-- MELEE / ENGAGE SETTINGS
	auto_engage = true,
	use_weaponskills = true,
	haste_active = false,
	self_buffs = {},
	-- DEBUFF SONGS (highest tier first; each `when` is a Job-tab toggle)
	debuffs = {
		{ name = { 'Carnage Elegy', 'Battlefield Elegy' } },
		{
			name = {
				'Foe Requiem VII', 'Foe Requiem VI', 'Foe Requiem V', 'Foe Requiem IV',
				'Foe Requiem III', 'Foe Requiem II', 'Foe Requiem',
			},
			when = function() return Job_BRD_Requiem == nil or Job_BRD_Requiem() end,
		},
		{
			name = { 'Horde Lullaby II', 'Foe Lullaby II', 'Horde Lullaby', 'Foe Lullaby' },
			when = function() return Job_BRD_Lullaby ~= nil and Job_BRD_Lullaby() end,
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
