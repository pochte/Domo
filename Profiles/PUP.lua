-- PUP JOB PROFILE
-- Master-side only for now: H2H weaponskills + common sub-job buffs.
-- Automaton control (Activate / Deploy / Maneuvers / Repair) lives in
-- Logic/Combat/Jobs/pup_logic.lua — currently a stub until pet logic is designed.
JOB_PROFILES.PUP = {
    auto_engage = true,
    debuffs_engaged_only = true,
    debuff_hold_hpp = 50,
    use_weaponskills = true,
    weaponskills = {
        min_tp = 1000,
        rotations = {
            {
                name = 'H2H Standard',
                weapon_type = 'Hand-to-Hand',
                required_ws = { 'Shijin Spiral', 'Victory Smite' },
                sequence = {
                    'Shijin Spiral',
                    'Victory Smite',
                    'Victory Smite',
                },
                priority = 1,
            },
            {
                name = 'H2H Asuran',
                weapon_type = 'Hand-to-Hand',
                required_ws = { 'Asuran Fists' },
                sequence = { 'Asuran Fists' },
                priority = 2,
            },
            {
                name = 'H2H Stringing',
                weapon_type = 'Hand-to-Hand',
                required_ws = { 'Stringing Pummel' },
                sequence = { 'Stringing Pummel' },
                priority = 3,
            },
        },
    },
    -- Legacy chain (chainmode): Shijin -> Smite -> Smite
    ws_sc_starter = { 'Shijin Spiral', 1000 },
    ws_sc_closers = { 'Victory Smite' },
    ws_sc_chain = {
        { 'Shijin Spiral', 1000 },
        { 'Victory Smite', 1000 },
        { 'Victory Smite', 1000 },
    },
    self_buffs = {},
    debuffs = {},
    party_buffs = {},
    -- Master-side only. Pet JAs (Activate, Deploy, Maneuvers, Repair, …)
    -- are reserved for pup_logic.lua.
    needed_buffs = {
        -- Common subs while on PUP
        'Berserk',
        'Aggressor',
        'Warcry',
        'Hasso',
        'Meditate',
        'Last Resort',
    },
    -- Optional master-only abilities (not pet). Left empty by default.
    self_abilities = {
        -- 'Overdrive',      -- 2hr — usually manual
        -- 'Cooldown',       -- clears maneuver overload
        -- 'Maintenance',    -- clears pet status (main PUP)
        -- 'Role Reversal',  -- merit
        -- 'Ventriloquy',    -- merit
    },
    magic_burst = false,
    burst_spells = {},
    emergency_cure = false,
    emergency_cure_threshold = 25,
    cure_tiers = {},
    food = 'Red Curry Bun',
    -- Hook for Logic/Combat/Jobs/pup_logic.lua (automaton — not implemented yet)
    pup_logic = true,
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
