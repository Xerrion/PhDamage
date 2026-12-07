-------------------------------------------------------------------------------
-- TBC Anniversary data profile. The TOC selects exactly one profile.
-- Keep the rules declarative: no API calls or computation in data files.
-------------------------------------------------------------------------------

local _, ns = ...

local profile = {
    id = "tbc",
    defaultTalentClass = "WARLOCK",
    spells = {},
    talents = {},
    auras = {},
    combat = {
        globalCooldown = 1.5,
        minimumGlobalCooldown = 1.0,
        spellCritMultiplier = 1.5,
        meleeCritMultiplier = 2.0,
        -- Baseline miss and avoidance rates against a +3 boss.
        spellMissRate = 0.17,
        maxSpellHit = 0.99,
        rangedMissRate = 0.09,
        maxRangedHit = 1.0,
        meleeMissRate = 0.08,
        dodgeRate = 0.065,
        parryRate = 0.14,
        expertiseReductionPerPoint = 0.0025,
        attackPowerPerDps = 14,
        defaultWeaponSpeed = 2.4,
        normalizedWeaponSpeed = {
            TWO_HAND = 3.3,
            ONE_HAND = 2.4,
            DAGGER = 1.7,
            FIST = 2.4,
        },
        armor = {
            fallbackLevel = 70,
            levelScale = 467.5,
            offset = 22167.5,
            maxReduction = 0.75,
        },
    },
    state = {
        rangedClasses = { HUNTER = true },
        meleeClasses = {
            WARRIOR = true, ROGUE = true, PALADIN = true,
            DEATHKNIGHT = true, DRUID = true, SHAMAN = true,
        },
        weaponTypes = {
            ["Two-Handed Swords"] = "TWO_HAND",
            ["Two-Handed Maces"] = "TWO_HAND",
            ["Two-Handed Axes"] = "TWO_HAND",
            Polearms = "TWO_HAND",
            Staves = "TWO_HAND",
            ["Fishing Poles"] = "TWO_HAND",
            Daggers = "DAGGER",
            ["Fist Weapons"] = "FIST",
        },
        bossLevelOffset = 3,
        defaultMobArmor = 7684,
        ratingIDs = {
            spellHit = 8,
            rangedHit = 7,
            meleeHit = 6,
            spellHaste = 20,
            rangedHaste = 19,
            meleeHaste = 18,
        },
        armorDebuffs = {
            [7386]  = { reduction = 520,  stacks = true,  maxStacks = 5 },   -- Sunder Armor
            [770]   = { reduction = 610,  stacks = false },                   -- Faerie Fire
            [704]   = { reduction = 800,  stacks = false },                   -- Curse of Recklessness
            [26866] = { reduction = 2050, stacks = false },                   -- Expose Armor (Rank 5)
            [11198] = { reduction = 2550, stacks = false },                   -- Expose Armor (Rank 4)
        },
        baseMobArmor = {
            [70] = 7684,
            [71] = 7684,
            [72] = 7684,
            [73] = 7684,  -- Boss
        },
        -- Tracked for Soul Siphon.
        afflictionSpellIDs = {
            -- Corruption (all ranks - base spellID 172)
            [172] = true, [6222] = true, [6223] = true, [7648] = true,
            [11671] = true, [11672] = true, [25311] = true, [27216] = true,
            -- Curse of Agony (all ranks - base 980)
            [980] = true, [1014] = true, [6217] = true, [11711] = true,
            [11712] = true, [11713] = true, [27218] = true,
            -- Unstable Affliction (all ranks - base 30108)
            [30108] = true, [30404] = true, [30405] = true,
            -- Siphon Life (all ranks - base 18265)
            [18265] = true, [18879] = true, [18880] = true, [18881] = true,
            [27264] = true, [30911] = true,
            -- Curse of Doom (all ranks)
            [603] = true, [30910] = true,
            -- Curse of Elements (all ranks)
            [1490] = true, [11721] = true, [11722] = true, [27228] = true,
            -- Curse of Shadow (all ranks)
            [17862] = true, [17937] = true, [32862] = true,
            -- Curse of Recklessness (all ranks)
            [704] = true, [7658] = true, [7659] = true, [11717] = true, [27226] = true,
            -- Curse of Tongues (all ranks)
            [1714] = true, [11719] = true,
            -- Curse of Weakness (all ranks)
            [702] = true, [1108] = true, [6205] = true, [7646] = true,
            [11707] = true, [11708] = true, [27224] = true, [30909] = true,
            -- Seed of Corruption
            [27243] = true,
            -- Drain Life (all ranks - self counts as affliction effect)
            [689] = true, [699] = true, [709] = true, [7651] = true,
            [11699] = true, [11700] = true, [27219] = true, [27220] = true,
            -- Fear
            [5782] = true, [6213] = true, [6215] = true,
            -- Immolate (all ranks - counts as affliction dot on target)
            [348] = true, [707] = true, [1094] = true, [2941] = true,
            [11665] = true, [11667] = true, [11668] = true, [25309] = true, [27215] = true,
        },
    },
}

ns.GameProfile = profile

-- Existing data modules and the UI read these aliases from the active profile.
ns.SpellData = profile.spells
ns.TalentMap = profile.talents
ns.AuraMap = profile.auras
