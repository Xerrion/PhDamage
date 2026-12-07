-------------------------------------------------------------------------------
-- bootstrap.lua
-- Test bootstrap for PhDamage engine - loads pure Lua modules without WoW API
--
-- Usage: local b = require("tests.bootstrap"); local ns = b.ns
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- WoW global stubs (referenced by ClientProfiles/Constants files)
-------------------------------------------------------------------------------
Enum = Enum or {}

-------------------------------------------------------------------------------
-- Namespace setup (mirrors Runtime/AddonLifecycle.lua without Ace3 dependencies)
-------------------------------------------------------------------------------
local ns = {}
ns.Calculation = {}

-------------------------------------------------------------------------------
-- File loader helper
-------------------------------------------------------------------------------
local function LoadFile(path)
    local fn, err = loadfile(path)
    if not fn then
        error("Failed to load " .. path .. ": " .. tostring(err))
    end
    fn("PhDamage", ns)
end

-------------------------------------------------------------------------------
-- Load modules in TOC order
-------------------------------------------------------------------------------
LoadFile("Calculation/SpellDefinitions.lua")
-- Use the same profile manifest as the addon instead of a duplicate class list.
local toc = assert(io.open("PhDamage.toc", "r"))
local tocContents = toc:read("*a")
toc:close()
local manifestPath = assert(tocContents:match("(ClientProfiles[^\r\n]+%.xml)")):gsub("\\", "/")
local manifestDirectory = assert(manifestPath:match("^(.*/)"))
local manifest = assert(io.open(manifestPath, "r"))
local xml = manifest:read("*a")
manifest:close()
for filename in xml:gmatch('<Script file="([^"]+)"/>') do
    LoadFile(manifestDirectory .. filename)
end
LoadFile("Calculation/SpellRankLookup.lua")
LoadFile("Calculation/BaseSpellValues.lua")
LoadFile("Calculation/SpellModifiers.lua")
LoadFile("Calculation/ExpectedSpellResult.lua")
LoadFile("Calculation/SpellEvaluator.lua")

-------------------------------------------------------------------------------
-- Deep copy utility (ensures each test gets an independent state)
-------------------------------------------------------------------------------
local function DeepCopy(orig)
    if type(orig) ~= "table" then
        return orig
    end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

-------------------------------------------------------------------------------
-- Default player state template
-------------------------------------------------------------------------------
local DEFAULT_PLAYER_STATE = {
    level = 70,
    class = "WARLOCK",
    stats = {
        spellPower = {
            [2] = 0,      -- SCHOOL_HOLY
            [4] = 1000,   -- SCHOOL_FIRE
            [8] = 0,      -- SCHOOL_NATURE
            [16] = 0,     -- SCHOOL_FROST
            [32] = 1000,  -- SCHOOL_SHADOW
            [64] = 0,     -- SCHOOL_ARCANE
        },
        healingPower = 0,
        spellCrit = {
            [4] = 0.10,   -- Fire
            [32] = 0.10,  -- Shadow
        },
        spellHit = 0.03,
        spellHaste = 0,
        manaRegen = { base = 50, casting = 20 },
    },
    talents = {},
    auras = {
        player = {},
        target = {},
    },
    gear = {
        setBonuses = {},
    },
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default player state
-------------------------------------------------------------------------------
local function MakePlayerState()
    return DeepCopy(DEFAULT_PLAYER_STATE)
end

-------------------------------------------------------------------------------
-- Default Hunter player state for testing
-------------------------------------------------------------------------------
local DEFAULT_HUNTER_STATE = {
    level = 70,
    class = "HUNTER",
    stats = {
        spellPower = {},
        healingPower = 0,
        spellCrit = {},
        spellHit = 0,
        spellHaste = 0,
        rangedAttackPower = 1000,
        rangedCrit = 0.15,
        rangedHit = 0.05,
        rangedHaste = 0,
        weaponDamage = { min = 100, max = 200 },
        rangedSpeed = 2.8,
        manaRegen = { base = 100, casting = 50 },
    },
    talents = {},
    auras = {
        player = {},
        target = {},
    },
    gear = {
        setBonuses = {},
    },
    targetArmor = 0,
    targetLevel = 73,
    targetHealthPercent = 100,
    targetCreatureType = nil,
    afflictionCountOnTarget = 0,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Hunter state
-------------------------------------------------------------------------------
local function MakeHunterState()
    return DeepCopy(DEFAULT_HUNTER_STATE)
end

-------------------------------------------------------------------------------
-- Default Mage player state for testing
-------------------------------------------------------------------------------
local DEFAULT_MAGE_STATE = {
    level = 70,
    class = "MAGE",
    stats = {
        spellPower = { [4] = 1000, [16] = 1000, [64] = 1000 },
        healingPower = 0,
        spellCrit = { [4] = 0.10, [16] = 0.10, [64] = 0.10 },
        spellHit = 0.03,
        spellHaste = 0,
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    targetArmor = 0,
    targetLevel = 73,
    targetHealthPercent = 100,
    targetCreatureType = nil,
    afflictionCountOnTarget = 0,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Mage state
-------------------------------------------------------------------------------
local function MakeMageState()
    return DeepCopy(DEFAULT_MAGE_STATE)
end

-------------------------------------------------------------------------------
-- Default Priest player state for testing
-------------------------------------------------------------------------------
local DEFAULT_PRIEST_STATE = {
    level = 70,
    class = "PRIEST",
    stats = {
        spellPower = { [2] = 1000, [32] = 1000 },
        healingPower = 0,
        spellCrit = { [2] = 0.10, [32] = 0.10 },
        spellHit = 0.03,
        spellHaste = 0,
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    targetArmor = 0,
    targetLevel = 73,
    targetHealthPercent = 100,
    targetCreatureType = nil,
    afflictionCountOnTarget = 0,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Priest state
-------------------------------------------------------------------------------
local function MakePriestState()
    return DeepCopy(DEFAULT_PRIEST_STATE)
end

-------------------------------------------------------------------------------
-- Default Warrior player state for testing
-------------------------------------------------------------------------------
local DEFAULT_WARRIOR_STATE = {
    level = 70,
    targetLevel = 73,
    class = "WARRIOR",
    stats = {
        spellPower = {},
        healingPower = 0,
        spellCrit = {},
        spellHit = 0,
        spellHaste = 0,
        attackPower = 2000,
        meleeCrit = 0.25,
        meleeHit = 0.00,
        meleeHaste = 0.00,
        expertise = 0,
        mainHandWeaponDmgMin = 200,
        mainHandWeaponDmgMax = 350,
        mainHandWeaponSpeed = 3.6,
        mainHandWeaponType = "TWO_HAND",
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    attackingFromBehind = true,
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Warrior state
-------------------------------------------------------------------------------
local function makeWarriorState(overrides)
    local state = DeepCopy(DEFAULT_WARRIOR_STATE)
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end
    return state
end

-------------------------------------------------------------------------------
-- Default Rogue player state for testing
-------------------------------------------------------------------------------
local DEFAULT_ROGUE_STATE = {
    level = 70,
    targetLevel = 73,
    class = "ROGUE",
    stats = {
        spellPower = {},
        healingPower = 0,
        spellCrit = {},
        spellHit = 0,
        spellHaste = 0,
        attackPower = 2000,
        meleeCrit = 0.25,
        meleeHit = 0.00,
        meleeHaste = 0.00,
        expertise = 0,
        mainHandWeaponDmgMin = 130,
        mainHandWeaponDmgMax = 243,
        mainHandWeaponSpeed = 2.6,
        mainHandWeaponType = "ONE_HAND",
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    attackingFromBehind = true,
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Rogue state
-------------------------------------------------------------------------------
local function makeRogueState(overrides)
    local state = DeepCopy(DEFAULT_ROGUE_STATE)
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end
    return state
end

-------------------------------------------------------------------------------
-- Default Druid player state for testing
-------------------------------------------------------------------------------
local DEFAULT_DRUID_STATE = {
    level = 70,
    targetLevel = 73,
    class = "DRUID",
    stats = {
        spellPower = { [2] = 0, [4] = 0, [8] = 800, [16] = 0, [32] = 0, [64] = 800 },
        healingPower = 0,
        spellCrit = { [8] = 0.10, [64] = 0.10 },
        spellHit = 0.03,
        spellHaste = 0,
        intellect = 350,
        attackPower = 2000,
        meleeCrit = 0.25,
        meleeHit = 0.00,
        meleeHaste = 0.00,
        expertise = 0,
        mainHandWeaponDmgMin = 100,
        mainHandWeaponDmgMax = 150,
        mainHandWeaponSpeed = 2.5,
        mainHandWeaponType = "FIST",
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    attackingFromBehind = true,
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Druid state
-------------------------------------------------------------------------------
local function makeDruidState(overrides)
    local state = DeepCopy(DEFAULT_DRUID_STATE)
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end
    return state
end

-------------------------------------------------------------------------------
-- Default Shaman player state for testing
-------------------------------------------------------------------------------
local DEFAULT_SHAMAN_STATE = {
    level = 70,
    targetLevel = 73,
    class = "SHAMAN",
    stats = {
        spellPower = {
            [4] = 800,     -- Fire (for Flame Shock)
            [8] = 800,     -- Nature (for Lightning Bolt, Chain Lightning, shocks, heals)
            [16] = 800,    -- Frost (for Frost Shock)
        },
        healingPower = 0,
        spellCrit = {
            [4] = 0.10,
            [8] = 0.10,
            [16] = 0.10,
        },
        spellHit = 0.03,
        spellHaste = 0,
        intellect = 350,
        attackPower = 2000,
        meleeCrit = 0.25,
        meleeHit = 0,
        meleeHaste = 0,
        expertise = 0,
        mainHandWeaponDmgMin = 100,
        mainHandWeaponDmgMax = 200,
        mainHandWeaponSpeed = 2.6,
        mainHandWeaponType = "ONE_HAND",
    },
    talents = {},
    auras = {
        player = {},
        target = {},
    },
    gear = {
        setBonuses = {},
    },
    attackingFromBehind = true,
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Shaman state
-------------------------------------------------------------------------------
local function makeShamanState(overrides)
    local state = DeepCopy(DEFAULT_SHAMAN_STATE)
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end
    return state
end

-------------------------------------------------------------------------------
-- Default Paladin player state for testing
-------------------------------------------------------------------------------
local DEFAULT_PALADIN_STATE = {
    level = 70,
    targetLevel = 73,
    class = "PALADIN",
    stats = {
        spellPower = { [2] = 800 },   -- SCHOOL_HOLY
        healingPower = 900,
        spellCrit = { [2] = 0.15 },
        spellHit = 0.05,
        spellHaste = 0,
        intellect = 350,
        attackPower = 200,
    },
    talents = {},
    auras = { player = {}, target = {} },
    gear = { setBonuses = {} },
    targetArmor = 0,
    targetHealthPercent = 100,
}

-------------------------------------------------------------------------------
-- Factory function: returns a fresh deep copy of the default Paladin state
-------------------------------------------------------------------------------
local function makePaladinState(overrides)
    local state = DeepCopy(DEFAULT_PALADIN_STATE)
    if overrides then
        for k, v in pairs(overrides) do
            state[k] = v
        end
    end
    return state
end

-------------------------------------------------------------------------------
-- Self-test when run directly
-------------------------------------------------------------------------------
local isMain = (arg and arg[0] and arg[0]:find("bootstrap"))

if isMain then
    -- Verify Constants loaded
    assert(ns.SCHOOL_SHADOW == 32, "Constants: SCHOOL_SHADOW expected 32")
    assert(ns.MOD and ns.MOD.DAMAGE_MULTIPLIER, "Constants: ns.MOD missing")

    -- Verify SpellData populated
    local spellCount = 0
    for _ in pairs(ns.SpellData) do spellCount = spellCount + 1 end
    assert(spellCount > 0, "SpellData is empty")

    -- Verify TalentMap populated
    local talentCount = 0
    for _ in pairs(ns.TalentMap) do talentCount = talentCount + 1 end
    assert(talentCount > 0, "TalentMap is empty")

    -- Verify AuraMap populated
    local auraCount = 0
    for _ in pairs(ns.AuraMap) do auraCount = auraCount + 1 end
    assert(auraCount > 0, "AuraMap is empty")

    -- Verify Engine modules wired
    assert(ns.Calculation.BaseSpellValues, "Calculation.BaseSpellValues not loaded")
    assert(ns.Calculation.SpellModifiers, "Calculation.SpellModifiers not loaded")
    assert(ns.Calculation.ExpectedSpellResult, "Calculation.ExpectedSpellResult not loaded")
    assert(ns.Calculation.SpellEvaluator, "Calculation.SpellEvaluator not loaded")

    -- Verify SpellRankLookup wired
    assert(ns.SpellRankLookup, "SpellRankLookup not loaded")
    assert(type(ns.SpellRankLookup.ResolveSpellID) == "function", "SpellRankLookup.ResolveSpellID not a function")

    -- Verify SpellEvaluator runs end-to-end
    local state = MakePlayerState()
    local result = ns.Calculation.SpellEvaluator.Evaluate(686, state)  -- Shadow Bolt
    assert(result, "SpellEvaluator.Evaluate returned nil for Shadow Bolt (686)")
    assert(result.spellName == "Shadow Bolt", "Unexpected spellName: " .. tostring(result.spellName))
    assert(result.dps and result.dps > 0, "Shadow Bolt DPS should be > 0")

    -- Verify makePlayerState returns independent copies
    local s1 = MakePlayerState()
    local s2 = MakePlayerState()
    s1.level = 60
    assert(s2.level == 70, "makePlayerState should return independent copies")

    print(string.format(
        "Bootstrap loaded successfully — %d spells, %d talents, %d auras, 4 engine modules",
        spellCount, talentCount, auraCount
    ))
end

-------------------------------------------------------------------------------
-- Module export
-------------------------------------------------------------------------------
return {
    ns = ns,
    makePlayerState = MakePlayerState,
    makeHunterState = MakeHunterState,
    makeMageState = MakeMageState,
    makePriestState = MakePriestState,
    makeWarriorState = makeWarriorState,
    makeRogueState = makeRogueState,
    makeDruidState = makeDruidState,
    makeShamanState = makeShamanState,
    makePaladinState = makePaladinState,
}
