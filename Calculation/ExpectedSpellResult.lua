-------------------------------------------------------------------------------
-- ExpectedSpellResult.lua
-- Critical strike and hit chance expected value computation
-- Pure Lua — no WoW API calls
-------------------------------------------------------------------------------

local _, ns = ...

local ExpectedSpellResult = {}
ns.Calculation.ExpectedSpellResult = ExpectedSpellResult

local SCHOOL_PHYSICAL = ns.SCHOOL_PHYSICAL

---Calculate the fractional reduction for a target with positive armor, capped by the client rules.
---@param playerState table Attacker level and estimated targetArmor; absent armor means no reduction.
---@param combatRules? table Profile armor constants and cap; defaults to those of the active client.
---@return number reduction Fraction such as 0.25 for a 25% reduction.
function ExpectedSpellResult.ComputeArmorReduction(playerState, combatRules)
    local armor = playerState.targetArmor or 0
    if armor <= 0 then return 0 end

    local rules = (combatRules or ns.GameProfile.combat).armor
    local level = playerState.level or rules.fallbackLevel
    local K = rules.levelScale * level - rules.offset
    if K <= 0 then K = 1 end

    local reduction = armor / (armor + K)
    if reduction > rules.maxReduction then reduction = rules.maxReduction end
    if reduction < 0 then reduction = 0 end

    return reduction
end

---Apply crit, hit, avoidance, armor, and timing to the modified spell values.
---@param modifiedResult table Intermediate values produced by SpellModifiers.
---@param spellData table Catalog spell definition, including school, type, and crit eligibility.
---@param playerState table Snapshot with crit, hit, haste, expertise, and target armor.
---@param modifiers table Accumulated chance, damage, and timing adjustments from SpellModifiers.
---@param combatRules? table Profile combat rules; defaults to those of the active client.
---@return table result Final fields consumed by diagnostics, tooltips, and action bars.
function ExpectedSpellResult.Calculate(modifiedResult, spellData, playerState, modifiers, combatRules)
    combatRules = combatRules or ns.GameProfile.combat
    local isRanged = spellData.scalingType == "ranged"
    local isMelee = spellData.scalingType == "melee"

    local hastePercent
    if isRanged then
        hastePercent = playerState.stats.rangedHaste or 0
    elseif isMelee then
        hastePercent = playerState.stats.meleeHaste or 0
    else
        hastePercent = playerState.stats.spellHaste or 0
    end
    local hastedGCD = combatRules.globalCooldown / (1 + hastePercent)
    if hastedGCD < combatRules.minimumGlobalCooldown then
        hastedGCD = combatRules.minimumGlobalCooldown
    end

    ---------------------------------------------------------------------------
    -- Utility spells — no crit/hit, just pass through
    ---------------------------------------------------------------------------
    if spellData.spellType == "utility" then
        return {
            spellID = modifiedResult.rankData and modifiedResult.rankData.spellID,
            spellName = spellData.name,
            school = spellData.school,
            spellType = spellData.spellType,
            coefficient = modifiedResult.coefficient,
            spellPowerBonus = modifiedResult.spellPowerBonus,
            healthCost = modifiedResult.healthCost,
            manaGain = modifiedResult.manaGain,
            castTime = math.max(modifiedResult.castTime or 0, hastedGCD),
            dps = 0,
            isDot = false,
            isChanneled = false,
        }
    end

    ---------------------------------------------------------------------------
    -- Crit chance
    ---------------------------------------------------------------------------
    local baseCrit
    if isRanged then
        baseCrit = playerState.stats.rangedCrit or 0
    elseif isMelee then
        baseCrit = playerState.stats.meleeCrit or 0
    else
        baseCrit = playerState.stats.spellCrit[spellData.school] or 0
    end
    local critChance = baseCrit + modifiers.critBonus
    if spellData.canCrit == false then
        critChance = 0
    end
    if critChance < 0 then
        critChance = 0
    elseif critChance > 1 then
        critChance = 1
    end

    ---------------------------------------------------------------------------
    -- Crit multiplier
    ---------------------------------------------------------------------------
    local baseCritMult
    if isMelee then
        baseCritMult = combatRules.meleeCritMultiplier
    else
        baseCritMult = combatRules.spellCritMultiplier
    end
    local critMultiplier = baseCritMult + modifiers.critMultBonus

    ---------------------------------------------------------------------------
    -- Hit chance
    ---------------------------------------------------------------------------
    local hitBonus, hitProbability
    local dodgeChance, parryChance = 0, 0
    if isRanged then
        hitBonus = (playerState.stats.rangedHit or 0) + modifiers.spellHitBonus
        hitProbability = math.min(combatRules.maxRangedHit, 1 - combatRules.rangedMissRate + hitBonus)
    elseif isMelee then
        hitBonus = (playerState.stats.meleeHit or 0) + modifiers.spellHitBonus
        local missChance = math.max(0, combatRules.meleeMissRate - hitBonus)
        -- Expertise reduces dodge and parry
        local expertiseReduction = (playerState.stats.expertise or 0) * combatRules.expertiseReductionPerPoint
        dodgeChance = math.max(0, combatRules.dodgeRate - expertiseReduction)
        parryChance = 0
        if playerState.attackingFromBehind == false then
            -- Only face attacks can be parried; default (true/nil) is attacking from behind
            parryChance = math.max(0, combatRules.parryRate - expertiseReduction)
        end
        hitProbability = math.max(0, 1 - missChance - dodgeChance - parryChance)
    else
        hitBonus = (playerState.stats.spellHit or 0) + modifiers.spellHitBonus
        hitProbability = math.min(combatRules.maxSpellHit, 1 - combatRules.spellMissRate + hitBonus)
    end
    if hitProbability < 0 then
        hitProbability = 0
    end
    if spellData.noMiss then hitProbability = 1.0 end

    ---------------------------------------------------------------------------
    -- Effective cast time
    ---------------------------------------------------------------------------
    local rawCastTime = modifiedResult.castTime or 0
    local hastedCast = rawCastTime
    if rawCastTime > 0 then
        hastedCast = rawCastTime / (1 + hastePercent)
    end
    local effectiveCastTime = math.max(hastedCast, hastedGCD)

    ---------------------------------------------------------------------------
    -- Build final result based on spell type
    ---------------------------------------------------------------------------
    local finalResult
    if spellData.spellType == "hybrid" then
        finalResult = ExpectedSpellResult.BuildHybridResult(
            modifiedResult, spellData, critChance, critMultiplier,
            hitBonus, hitProbability, effectiveCastTime, rawCastTime, playerState, combatRules
        )
    elseif spellData.spellType == "direct" then
        finalResult = ExpectedSpellResult.BuildDirectResult(
            modifiedResult, spellData, critChance, critMultiplier,
            hitBonus, hitProbability, effectiveCastTime, rawCastTime, playerState, combatRules
        )
    else
        -- DoT / Channel
        finalResult = ExpectedSpellResult.BuildPeriodicResult(
            modifiedResult, spellData, critChance, critMultiplier,
            hitBonus, hitProbability, effectiveCastTime, rawCastTime,
            hastePercent, playerState, combatRules
        )
    end

    -- Attach melee avoidance info for UI display
    if isMelee then
        finalResult.dodgeChance = dodgeChance
        finalResult.parryChance = parryChance
    end

    return finalResult
end

-------------------------------------------------------------------------------
-- BuildDirectResult — final result for direct damage spells
-------------------------------------------------------------------------------
function ExpectedSpellResult.BuildDirectResult(
    modResult, spellData, critChance, critMultiplier,
    hitBonus, hitProbability, effectiveCastTime, rawCastTime, playerState, combatRules)
    local totalDmg = modResult.totalDamage
    local expectedDamage = totalDmg * (1 + critChance * (critMultiplier - 1))
    local expectedWithMiss = expectedDamage * hitProbability

    -- Armor reduction for physical damage
    local armorReduction = 0
    if spellData.school == SCHOOL_PHYSICAL and playerState then
        armorReduction = ExpectedSpellResult.ComputeArmorReduction(playerState, combatRules)
        expectedWithMiss = expectedWithMiss * (1 - armorReduction)
    end

    local dps = expectedWithMiss / effectiveCastTime

    return {
        spellID = modResult.rankData and modResult.rankData.spellID,
        spellName = spellData.name,
        school = spellData.school,
        spellType = spellData.spellType,
        baseDamage = { min = modResult.minBaseDamage, max = modResult.maxBaseDamage },
        avgBaseDamage = modResult.avgBaseDamage,
        coefficient = modResult.coefficient,
        spellPowerBonus = modResult.spellPowerBonus,
        damageBeforeMods = modResult.damageBeforeMods,
        damageAfterMods = modResult.totalDamage,
        talentDamageBonus = modResult.talentDamageBonus,
        minDmg = modResult.totalMin,
        maxDmg = modResult.totalMax,
        critChance = critChance,
        critMultiplier = critMultiplier,
        critMult = critMultiplier,
        expectedDamage = expectedDamage,
        hitChance = hitBonus,
        hitProbability = hitProbability,
        expectedDamageWithMiss = expectedWithMiss,
        armorReduction = armorReduction,
        castTime = effectiveCastTime,
        baseCastTime = rawCastTime,
        dps = dps,
        isDot = false,
        isChanneled = false,
    }
end

-------------------------------------------------------------------------------
-- BuildPeriodicResult — final result for DoT and channel spells
-------------------------------------------------------------------------------
function ExpectedSpellResult.BuildPeriodicResult(
    modResult, spellData, critChance, critMultiplier,
    hitBonus, hitProbability, effectiveCastTime, rawCastTime,
    hastePercent, playerState, combatRules)
    local totalDmg = modResult.totalDamage
    local tickDmg = modResult.tickDamage

    local expectedDamage = totalDmg * (1 + critChance * (critMultiplier - 1))
    local expectedWithMiss = expectedDamage * hitProbability
    local expectedTick = (tickDmg * (1 + critChance * (critMultiplier - 1))) * hitProbability

    -- Armor reduction for physical periodic damage
    local armorReduction = 0
    if spellData.school == SCHOOL_PHYSICAL and playerState then
        armorReduction = ExpectedSpellResult.ComputeArmorReduction(playerState, combatRules)
        expectedWithMiss = expectedWithMiss * (1 - armorReduction)
        expectedTick = expectedTick * (1 - armorReduction)
    end

    hastePercent = hastePercent or 0
    local effectiveDuration = modResult.duration
    if spellData.isChanneled and hastePercent > 0 and effectiveDuration then
        effectiveDuration = effectiveDuration / (1 + hastePercent)
    end

    local dpsDivisor
    if spellData.isChanneled then
        dpsDivisor = effectiveDuration or effectiveCastTime
    else
        dpsDivisor = effectiveCastTime + (effectiveDuration or 0)
    end
    if dpsDivisor <= 0 then
        dpsDivisor = effectiveCastTime
    end
    local dps = expectedWithMiss / dpsDivisor

    return {
        spellID = modResult.rankData and modResult.rankData.spellID,
        spellName = spellData.name,
        school = spellData.school,
        spellType = spellData.spellType,
        avgBaseDamage = modResult.avgBaseDamage,
        coefficient = modResult.coefficient,
        spellPowerBonus = modResult.spellPowerBonus,
        damageBeforeMods = modResult.damageBeforeMods,
        damageAfterMods = totalDmg,
        talentDamageBonus = modResult.talentDamageBonus,
        totalDmg = totalDmg,
        tickDmg = tickDmg,
        critChance = critChance,
        critMultiplier = critMultiplier,
        critMult = critMultiplier,
        expectedDamage = expectedDamage,
        hitChance = hitBonus,
        hitProbability = hitProbability,
        expectedDamageWithMiss = expectedWithMiss,
        armorReduction = armorReduction,
        castTime = effectiveCastTime,
        baseCastTime = rawCastTime,
        dps = dps,
        isDot = spellData.isDot or false,
        isChanneled = spellData.isChanneled or false,
        tickDamage = expectedTick,
        numTicks = modResult.numTicks,
        duration = effectiveDuration,
    }
end

-------------------------------------------------------------------------------
-- BuildHybridResult — final result for hybrid spells (Immolate)
-------------------------------------------------------------------------------
function ExpectedSpellResult.BuildHybridResult(
    modResult, spellData, critChance, critMultiplier,
    hitBonus, hitProbability, effectiveCastTime, rawCastTime, playerState, combatRules)
    local directDmg = modResult.directDamage
    local expectedDirect = directDmg * (1 + critChance * (critMultiplier - 1))

    local dotDmg = modResult.dotDamage

    local expectedTotal = expectedDirect + dotDmg
    local expectedWithMiss = expectedTotal * hitProbability

    -- Armor reduction for physical hybrid damage
    local armorReduction = 0
    if spellData.school == SCHOOL_PHYSICAL and playerState then
        armorReduction = ExpectedSpellResult.ComputeArmorReduction(playerState, combatRules)
        expectedWithMiss = expectedWithMiss * (1 - armorReduction)
    end

    local directWithHit = expectedDirect * hitProbability * (1 - armorReduction)
    local dotWithHit = dotDmg * hitProbability * (1 - armorReduction)

    local totalDuration = effectiveCastTime + (modResult.duration or 0)
    local dps = 0
    if totalDuration > 0 then
        dps = expectedWithMiss / totalDuration
    end

    return {
        spellID = modResult.rankData and modResult.rankData.spellID,
        spellName = spellData.name,
        school = spellData.school,
        spellType = spellData.spellType,
        avgBaseDamage = modResult.avgBaseDamage,
        coefficient = modResult.coefficient,
        directCoefficient = modResult.directCoefficient,
        dotCoefficient = modResult.dotCoefficient,
        spellPowerBonus = modResult.spellPowerBonus,
        damageBeforeMods = modResult.damageBeforeMods,
        damageAfterMods = directDmg + dotDmg,
        talentDamageBonus = modResult.talentDamageBonus,
        directMin = modResult.directMin,
        directMax = modResult.directMax,
        dotTotalDmg = modResult.dotDamage,
        critChance = critChance,
        critMultiplier = critMultiplier,
        critMult = critMultiplier,
        expectedDamage = expectedTotal,
        hitChance = hitBonus,
        hitProbability = hitProbability,
        expectedDamageWithMiss = expectedWithMiss,
        armorReduction = armorReduction,
        castTime = effectiveCastTime,
        baseCastTime = rawCastTime,
        dps = dps,
        isDot = true,
        isChanneled = false,
        directDamage = directWithHit,
        directSpBonus = modResult.directSpBonus,
        dotDamage = dotWithHit,
        dotSpBonus = modResult.dotSpBonus,
        tickDamage = dotWithHit / (modResult.numTicks or 1),
        numTicks = modResult.numTicks,
        duration = modResult.duration,
    }
end
