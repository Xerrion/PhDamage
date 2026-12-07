-------------------------------------------------------------------------------
-- PlayerStateReader.lua
-- Reads WoW APIs to produce a PlayerState snapshot for the engine
-- This is the bridge between WoW and the pure-Lua engine
--
-- Client API adapter (not part of the pure calculation engine)
-------------------------------------------------------------------------------

local _, ns = ...

-- Cache WoW API functions as locals
local UnitLevel = UnitLevel
local UnitClass = UnitClass
local GetSpellBonusDamage = GetSpellBonusDamage
local GetSpellBonusHealing = GetSpellBonusHealing
local GetSpellCritChance = GetSpellCritChance
local GetCombatRatingBonus = GetCombatRatingBonus
local GetTalentInfo = GetTalentInfo
local GetNumTalentTabs = GetNumTalentTabs
local GetNumTalents = GetNumTalents
local GetManaRegen = GetManaRegen
local UnitRangedAttackPower = UnitRangedAttackPower
local GetRangedCritChance = GetRangedCritChance
local UnitCreatureType = UnitCreatureType
local UnitExists = UnitExists
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitCanAttack = UnitCanAttack
local UnitRangedDamage = UnitRangedDamage
local UnitAttackPower = UnitAttackPower
local GetCritChance = GetCritChance
local GetExpertise = GetExpertise
local UnitDamage = UnitDamage
local UnitAttackSpeed = UnitAttackSpeed
local GetInventoryItemLink = GetInventoryItemLink
local GetItemInfo = GetItemInfo

local PlayerStateReader = {}
ns.PlayerStateReader = PlayerStateReader

-- Client-specific spell IDs and rating indices come from the active data profile.
local profile = ns.GameProfile
local stateRules = profile.state

-------------------------------------------------------------------------------
-- EstimateTargetArmor(state)
-- Estimates target armor based on level and tracked armor debuffs.
-------------------------------------------------------------------------------
local function EstimateTargetArmor(state)
    if not UnitExists("target") or not UnitCanAttack("player", "target") then
        return 0
    end

    local targetLevel = UnitLevel("target") or -1
    if targetLevel == -1 then
        targetLevel = state.level + stateRules.bossLevelOffset  -- Boss: assume player level + 3
    end

    local baseArmor = stateRules.baseMobArmor[targetLevel] or stateRules.defaultMobArmor

    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return baseArmor end

    -- Scan for armor reduction debuffs on target
    local totalReduction = 0
    for i = 1, 40 do
        local ok, auraData = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
        if not ok or not auraData then break end

        local debuffInfo = stateRules.armorDebuffs[auraData.spellId]
        if debuffInfo then
            if debuffInfo.stacks then
                local stacks = auraData.applications or 1
                if stacks > debuffInfo.maxStacks then
                    stacks = debuffInfo.maxStacks
                end
                totalReduction = totalReduction + (debuffInfo.reduction * stacks)
            else
                totalReduction = totalReduction + debuffInfo.reduction
            end
        end
    end

    local effectiveArmor = baseArmor - totalReduction
    if effectiveArmor < 0 then effectiveArmor = 0 end

    return effectiveArmor
end

-- School index to bitmask constant mapping
-- GetSpellBonusDamage(school) uses: 1=Physical, 2=Holy, 3=Fire, 4=Nature, 5=Frost, 6=Shadow, 7=Arcane
local schoolIndexToConstant = {
    [1] = ns.SCHOOL_PHYSICAL,
    [2] = ns.SCHOOL_HOLY,
    [3] = ns.SCHOOL_FIRE,
    [4] = ns.SCHOOL_NATURE,
    [5] = ns.SCHOOL_FROST,
    [6] = ns.SCHOOL_SHADOW,
    [7] = ns.SCHOOL_ARCANE,
}

---Read a fresh player/target snapshot for the pure-Lua calculator.
---@return table snapshot Level, class, stats, talent ranks, auras, and modeled target properties.
function PlayerStateReader.CollectPlayerState()
    local state = {
        level = UnitLevel("player"),
        class = select(2, UnitClass("player")),  -- English class token
        stats = {
            spellPower = {},
            healingPower = 0,
            spellCrit = {},
            spellHit = 0,
            spellHaste = 0,

            -- Ranged stats (for Hunter)
            rangedAttackPower = 0,
            rangedCrit = 0,
            rangedHit = 0,
            rangedHaste = 0,
            weaponDamage = nil,
            rangedSpeed = 0,
        },
        talents = {},
        auras = {
            player = {},
            target = {},
        },
        gear = {
            setBonuses = {},
        },
    }

    local ok, result

    -- Collect spell power per school (skip physical at index 1)
    for i = 2, 7 do
        ok, result = pcall(GetSpellBonusDamage, i)
        if ok and result ~= nil then
            state.stats.spellPower[schoolIndexToConstant[i]] = result
        end
    end

    -- Healing power
    ok, result = pcall(GetSpellBonusHealing)
    if ok and result ~= nil then
        state.stats.healingPower = result
    end

    -- Spell crit per school (same school indices as spell power)
    for i = 2, 7 do
        ok, result = pcall(GetSpellCritChance, i)
        if ok and result ~= nil then
            state.stats.spellCrit[schoolIndexToConstant[i]] = result / 100  -- Convert percentage to fraction
        end
    end

    -- Spell hit from rating (CR_HIT_SPELL)
    ok, result = pcall(GetCombatRatingBonus, stateRules.ratingIDs.spellHit)
    if ok and result ~= nil then
        state.stats.spellHit = result / 100
    end

    -- Spell haste from rating (CR_HASTE_SPELL)
    ok, result = pcall(GetCombatRatingBonus, stateRules.ratingIDs.spellHaste)
    if ok and result ~= nil then
        state.stats.spellHaste = result / 100
    end

    -- Mana regen
    do
        local ok, base, casting = pcall(GetManaRegen)
        if ok then
            state.stats.manaRegen = { base = base or 0, casting = casting or 0 }
        end
    end

    -- Intellect (needed for stat-conversion talents like Lunar Guidance)
    do
        local ok, _, intel = pcall(UnitStat, "player", 4)
        if ok and intel then
            state.stats.intellect = intel
        end
    end

    ---------------------------------------------------------------------------
    -- Ranged combat stats (Hunter, etc.)
    ---------------------------------------------------------------------------
    if stateRules.rangedClasses[state.class] then
        local ok, base, pos, neg = pcall(UnitRangedAttackPower, "player")
        if ok then
            state.stats.rangedAttackPower = base + pos + neg
        end

        local val
        ok, val = pcall(GetRangedCritChance)
        if ok and val then
            state.stats.rangedCrit = val / 100
        end

        ok, val = pcall(GetCombatRatingBonus, stateRules.ratingIDs.rangedHit)
        if ok and val then
            state.stats.rangedHit = val / 100
        end

        ok, val = pcall(GetCombatRatingBonus, stateRules.ratingIDs.rangedHaste)
        if ok and val then
            state.stats.rangedHaste = val / 100
        end

        -- Ranged weapon damage
        local ok2, speed, minDmg, maxDmg = pcall(UnitRangedDamage, "player")
        if ok2 and speed and speed > 0 then
            state.stats.weaponDamage = { min = minDmg or 0, max = maxDmg or 0 }
            state.stats.rangedSpeed = speed
        end
    end

    ---------------------------------------------------------------------------
    -- Melee combat stats
    ---------------------------------------------------------------------------
    if stateRules.meleeClasses[state.class] then
        local base, posBuff, negBuff = UnitAttackPower("player")
        state.stats.attackPower = base + posBuff + negBuff

        state.stats.meleeCrit = GetCritChance() / 100

        local hitRating = GetCombatRatingBonus(stateRules.ratingIDs.meleeHit)
        state.stats.meleeHit = hitRating / 100

        local hasteRating = GetCombatRatingBonus(stateRules.ratingIDs.meleeHaste)
        state.stats.meleeHaste = hasteRating / 100

        state.stats.expertise = GetExpertise()

        -- Main hand weapon damage (subtract AP contribution to get raw weapon damage,
        -- since UnitDamage includes AP and the engine adds normalized AP separately)
        local minDmg, maxDmg, _, _, _, _, _ = UnitDamage("player")
        local mainSpeed, _ = UnitAttackSpeed("player")
        state.stats.mainHandWeaponSpeed = mainSpeed

        local apContribution = (state.stats.attackPower / profile.combat.attackPowerPerDps) * mainSpeed
        state.stats.mainHandWeaponDmgMin = minDmg - apContribution
        state.stats.mainHandWeaponDmgMax = maxDmg - apContribution

        -- Determine weapon type for normalization
        local weaponLink = GetInventoryItemLink("player", 16)  -- INVSLOT_MAINHAND
        if weaponLink then
            local _, _, _, _, _, _, itemSubType = GetItemInfo(weaponLink)
            if itemSubType then
                state.stats.mainHandWeaponType = stateRules.weaponTypes[itemSubType] or "ONE_HAND"
            end
        end

        state.stats.attackingFromBehind = true  -- Default assumption for PvE
    end

    -- Talents
    PlayerStateReader.CollectTalents(state)

    -- Auras
    PlayerStateReader.CollectAuras(state)

    -- Target armor estimation (for physical damage calculations)
    state.targetArmor = EstimateTargetArmor(state)

    -- Target creature type (for Monster/Humanoid Slaying talents)
    if UnitExists("target") then
        state.targetCreatureType = UnitCreatureType("target")
    end

    -- Target health percentage (for Molten Fury etc.)
    if UnitExists("target") then
        local hp = UnitHealth("target")
        local hpMax = UnitHealthMax("target")
        state.targetHealthPercent = (hpMax > 0) and (hp / hpMax * 100) or 100
    else
        state.targetHealthPercent = 100
    end

    return state
end

---Read talents for the snapshot’s class and store their ranks in snapshot.talents.
---@param state table Mutable snapshot initialized by CollectPlayerState.
function PlayerStateReader.CollectTalents(state)
    -- Build reverse lookup from talent name -> TalentMap key for this class.
    -- This makes talent collection immune to index reordering across client
    -- versions (e.g. TBC Anniversary orders by internal talentID, not grid position).
    local nameToKey = {}
    local classPrefix = (state.class or "UNKNOWN") .. ":"
    for mapKey, entry in pairs(ns.TalentMap) do
        if mapKey:sub(1, #classPrefix) == classPrefix then
            local talentKey = mapKey:sub(#classPrefix + 1)
            nameToKey[entry.name] = talentKey
        end
    end

    local numTabs = GetNumTalentTabs and GetNumTalentTabs() or 0
    for tab = 1, numTabs do
        local numTalents = GetNumTalents and GetNumTalents(tab) or 0
        for index = 1, numTalents do
            local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, index)
            if ok and name and rank and rank > 0 then
                local mappedKey = nameToKey[name]
                if mappedKey then
                    -- Clamp rank to maxRank as defense-in-depth
                    local entry = ns.TalentMap[classPrefix .. mappedKey]
                    if entry and entry.maxRank and rank > entry.maxRank then
                        rank = entry.maxRank
                    end
                    state.talents[mappedKey] = rank
                else
                    -- Untracked talent: store with raw key for diagnostics visibility
                    local rawKey = tab .. ":" .. index
                    state.talents[rawKey] = rank
                end
            end
        end
    end
end

-- Cached watched-auras set; ns.AuraMap is static after addon init
local watchedAurasCache = nil

local function GetWatchedAuras()
    if watchedAurasCache then return watchedAurasCache end
    watchedAurasCache = {}
    if ns.AuraMap then
        for spellID, entry in pairs(ns.AuraMap) do
            watchedAurasCache[spellID] = entry.target
        end
    end
    return watchedAurasCache
end

---Collect relevant active aura stacks into snapshot.auras.player and snapshot.auras.target.
---@param state table Mutable snapshot initialized by CollectPlayerState.
function PlayerStateReader.CollectAuras(state)
    local watchedAuras = GetWatchedAuras()

    -- Scan player buffs using C_UnitAuras.GetPlayerAuraBySpellID if available
    local hasGetPlayerAura = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if hasGetPlayerAura then
        for spellID, target in pairs(watchedAuras) do
            if target == "player" then
                local auraData = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
                if auraData then
                    state.auras.player[spellID] = auraData.applications or 1
                end
            end
        end
    end

    -- Helper to scan auras on a unit via C_UnitAuras
    local scanUnit = function(unit, auraType, stateKey)
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local i = 1
            while true do
                local ok, auraData = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, auraType)
                if not ok or not auraData then break end
                if auraData.spellId and watchedAuras[auraData.spellId] then
                    state.auras[stateKey][auraData.spellId] = auraData.applications or 1
                end
                i = i + 1
            end
        end
    end

    -- Scan target debuffs via C_UnitAuras (also count affliction effects for Soul Siphon)
    local afflictionCount = 0
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local i = 1
        while true do
            local ok, auraData = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
            if not ok or not auraData then break end
            if auraData.spellId then
                if watchedAuras[auraData.spellId] then
                    state.auras.target[auraData.spellId] = auraData.applications or 1
                end
                if stateRules.afflictionSpellIDs[auraData.spellId] then
                    afflictionCount = afflictionCount + 1
                end
            end
            i = i + 1
        end
    end
    state.afflictionCountOnTarget = afflictionCount

    -- Scan player buffs via C_UnitAuras if GetPlayerAuraBySpellID was not available
    if not hasGetPlayerAura then
        scanUnit("player", "HELPFUL", "player")
    end
end

-------------------------------------------------------------------------------
-- Cached state management
-------------------------------------------------------------------------------

local cachedState = nil
local isDirty = true

function PlayerStateReader.Invalidate()
    isDirty = true
end

---Return the current snapshot, refreshing it after Invalidate marks it stale.
---@return table snapshot Shared snapshot; callers should not mutate it.
function PlayerStateReader.GetCachedState()
    if isDirty or not cachedState then
        cachedState = PlayerStateReader.CollectPlayerState()
        isDirty = false
    end
    return cachedState
end

-- PlayerStateReader is accessible via ns.PlayerStateReader
