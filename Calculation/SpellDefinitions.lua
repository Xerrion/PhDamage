-------------------------------------------------------------------------------
-- SpellDefinitions.lua
-- Immutable reference data: spell schools, combat ratings, modifier types
--
-- Supported versions: TBC Anniversary
-------------------------------------------------------------------------------

local ADDON_NAME, ns = ...

-------------------------------------------------------------------------------
-- Spell Schools (bitmask values matching WoW API)
-------------------------------------------------------------------------------
ns.SCHOOL_PHYSICAL = 1
ns.SCHOOL_HOLY     = 2
ns.SCHOOL_FIRE     = 4
ns.SCHOOL_NATURE   = 8
ns.SCHOOL_FROST    = 16
ns.SCHOOL_SHADOW   = 32
ns.SCHOOL_ARCANE   = 64

-- Ordered list of magic schools (for iteration)
ns.MAGIC_SCHOOLS = {
    ns.SCHOOL_HOLY,
    ns.SCHOOL_FIRE,
    ns.SCHOOL_NATURE,
    ns.SCHOOL_FROST,
    ns.SCHOOL_SHADOW,
    ns.SCHOOL_ARCANE,
}

-- Human-readable names for schools
ns.SCHOOL_NAMES = {
    [ns.SCHOOL_PHYSICAL] = "Physical",
    [ns.SCHOOL_HOLY]     = "Holy",
    [ns.SCHOOL_FIRE]     = "Fire",
    [ns.SCHOOL_NATURE]   = "Nature",
    [ns.SCHOOL_FROST]    = "Frost",
    [ns.SCHOOL_SHADOW]   = "Shadow",
    [ns.SCHOOL_ARCANE]   = "Arcane",
}

-------------------------------------------------------------------------------
-- Modifier Effect Types (used by TalentMap and AuraMap descriptors)
-------------------------------------------------------------------------------
ns.MOD = {
    DAMAGE_MULTIPLIER    = "damageMultiplier",
    COEFFICIENT_BONUS    = "coefficientBonus",
    CRIT_BONUS           = "critBonus",
    CRIT_MULT_BONUS      = "critMultBonus",
    CAST_TIME_REDUCTION  = "castTimeReduction",
    CAST_TIME_OVERRIDE   = "castTimeOverride",
    SPELL_HIT_BONUS      = "spellHitBonus",
    FLAT_DAMAGE_BONUS    = "flatDamageBonus",
    DOT_DAMAGE_MULTIPLIER = "dotDamageMultiplier",
    DIRECT_DAMAGE_MULTIPLIER = "directDamageMultiplier",
    SPELL_POWER_BONUS    = "spellPowerBonus",
}

-------------------------------------------------------------------------------
-- Scaling Types (how spells scale with player stats)
-------------------------------------------------------------------------------
ns.SCALING_TYPE = {
    SPELL  = "spell",   -- default: scales with spell power
    RANGED = "ranged",  -- scales with ranged attack power
    MELEE  = "melee",   -- scales with melee attack power
}

-------------------------------------------------------------------------------
-- Spell Types (for filtering in modifiers)
-- NOTE: Not yet referenced by SpellData; kept for future use when spell data
-- migrates from raw strings to typed constants.
-------------------------------------------------------------------------------
ns.SPELL_TYPE = {
    DIRECT    = "direct",
    DOT       = "dot",
    HYBRID    = "hybrid",
    CHANNEL   = "channel",
    UTILITY   = "utility",
}

-------------------------------------------------------------------------------
-- School Colors — shared by Tooltip and Diagnostics
-------------------------------------------------------------------------------
ns.SCHOOL_COLORS = {
    [ns.SCHOOL_SHADOW]   = "|cff9b59b6",
    [ns.SCHOOL_FIRE]     = "|cffe74c3c",
    [ns.SCHOOL_HOLY]     = "|cfff1c40f",
    [ns.SCHOOL_NATURE]   = "|cff2ecc71",
    [ns.SCHOOL_FROST]    = "|cff3498db",
    [ns.SCHOOL_ARCANE]   = "|cff1abc9c",
    [ns.SCHOOL_PHYSICAL] = "|cffbdc3c7",
}
