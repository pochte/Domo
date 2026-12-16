-- MNK JOB PROFILE
-- Standard H2H: Shijin Spiral -> Victory Smite (Fusion path).
-- Buffs cover native MNK + common /WAR /DRK /SAM needed abilities.

JOB_PROFILES.MNK = {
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

    -- needed_buffs: tried when missing (sub job JAs ignored if not available)
    needed_buffs = {
        -- MNK native
        'Impetus',
        'Focus',
        'Dodge',
        'Footwork',
        'Inner Strength',
        -- /WAR
        'Berserk',
        'Aggressor',
        'Warcry',
        -- /DRK
        'Last Resort',
        -- /SAM
        'Hasso',
        'Meditate',
        'Sekkanoki',
    },

    -- Pull: Chi Blast when mnk_logic mode allows pull
    ranged_pull = {
        ja = 'Chi Blast',
        range = 12,
        max_tries = 2,
        engage_distance = 3,
    },

    self_abilities = {},
    magic_burst = false,
    burst_spells = {},
    emergency_cure = false,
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
