-------------------------------------------------------------------------------
-- BaseSpellValues.lua
-- Base damage computation: raw damage + spell power contribution
-- Pure Lua — no WoW API calls
-------------------------------------------------------------------------------

local _, ns = ...

local BaseSpellValues = {}
ns.Calculation.BaseSpellValues = BaseSpellValues

---Choose the highest rank whose required level is at or below the player’s level.
---@param spellData table Catalog spell definition, with ranks keyed by rank number (gaps are allowed).
---@param playerState table Player snapshot; this lookup only reads level.
---@return number? rankIndex Eligible rank number, or nil.
---@return table? rankData That rank’s catalog entry, or nil.
function BaseSpellValues.GetCurrentRank(spellData, playerState)
    local bestRank, bestData = nil, nil

    -- pairs used intentionally: handles sparse rank tables gracefully
    for rank, data in pairs(spellData.ranks) do
        if data.level <= playerState.level then
            if bestRank == nil or rank > bestRank then
                bestRank = rank
                bestData = data
            end
        end
    end

    return bestRank, bestData
end

---Calculate base values for the rank before talents, auras, crit, hit, or armor.
---@param spellData table Catalog definition: spell type, scaling type, school, and default coefficients.
---@param rankData table Selected rank: base values and optional per-rank overrides.
---@param playerState table Player snapshot providing spell power, attack power, and weapon stats.
---@param combatRules? table Profile weapon scaling rules; defaults to those of the active client.
---@return table? baseResult Intermediate values for the modifier step, or nil for an unsupported spell type.
function BaseSpellValues.CalculateForRank(spellData, rankData, playerState, combatRules)
    local spellType = spellData.spellType

    if spellType == "direct" then
        return BaseSpellValues.ComputeDirect(spellData, rankData, playerState, combatRules)
    elseif spellType == "dot" then
        return BaseSpellValues.ComputeDot(spellData, rankData, playerState, combatRules)
    elseif spellType == "hybrid" then
        return BaseSpellValues.ComputeHybrid(spellData, rankData, playerState)
    elseif spellType == "channel" then
        return BaseSpellValues.ComputeChannel(spellData, rankData, playerState)
    elseif spellType == "utility" then
        return BaseSpellValues.ComputeUtility(spellData, rankData, playerState)
    end

    return nil
end

---Compute the base amount for a direct spell, delegating attack-power scaling when needed.
---@param spellData table Catalog spell definition.
---@param rankData table Selected rank with base values and optional overrides.
---@param playerState table Current spell power, attack power, and/or weapon snapshot.
---@param combatRules? table Profile weapon scaling rules; defaults to those of the active client.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeDirect(spellData, rankData, playerState, combatRules)
    local avgBase = (rankData.minDmg + rankData.maxDmg) / 2

    if spellData.scalingType == "ranged" then
        return BaseSpellValues.ComputeRangedDirect(spellData, rankData, playerState, avgBase)
    elseif spellData.scalingType == "melee" then
        return BaseSpellValues.ComputeMeleeDirect(spellData, rankData, playerState, combatRules)
    end

    local sp = playerState.stats.spellPower[spellData.school] or 0
    -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
    -- Allows individual ranks to use different SP coefficients.
    local effectiveCoeff = rankData.coefficient or spellData.coefficient or 0
    local spBonus = sp * effectiveCoeff

    return {
        spellData = spellData,
        rankData = rankData,
        avgBaseDamage = avgBase,
        minBaseDamage = rankData.minDmg,
        maxBaseDamage = rankData.maxDmg,
        coefficient = effectiveCoeff,
        spellPowerBonus = spBonus,
        totalDamage = avgBase + spBonus,
        totalMin = rankData.minDmg + spBonus,
        totalMax = rankData.maxDmg + spBonus,
        castTime = spellData.castTime,
    }
end

---Calculate ranged base damage before hit or crit.
---@param spellData table Catalog spell definition.
---@param rankData table Rank min/max damage and optional coefficient.
---@param playerState table Ranged attack power and weapon damage.
---@param avgBase number Average of the rank’s minimum and maximum damage.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeRangedDirect(spellData, rankData, playerState, avgBase)
    local rap = playerState.stats.rangedAttackPower or 0
    -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
    -- Allows individual ranks to use different RAP coefficients.
    local coefficient = rankData.coefficient or spellData.coefficient or 0
    local rapBonus = rap * coefficient

    -- Weapon damage integration for spells like Steady Shot / Aimed Shot
    local weaponBonus = 0
    if spellData.weaponDamage then
        local weaponData = playerState.stats.weaponDamage
        if weaponData then
            local weaponAvg = (weaponData.min + weaponData.max) / 2
            weaponBonus = weaponAvg * (spellData.weaponMultiplier or 1)
        end
    end

    local totalDamage = avgBase + rapBonus + weaponBonus
    local totalMin = rankData.minDmg + rapBonus + weaponBonus
    local totalMax = rankData.maxDmg + rapBonus + weaponBonus

    return {
        spellData = spellData,
        rankData = rankData,
        avgBaseDamage = avgBase,
        minBaseDamage = rankData.minDmg,
        maxBaseDamage = rankData.maxDmg,
        coefficient = coefficient,
        spellPowerBonus = rapBonus,   -- re-use field name for display compatibility
        weaponBonus = weaponBonus,
        totalDamage = totalDamage,
        totalMin = totalMin,
        totalMax = totalMax,
        castTime = spellData.castTime,
    }
end

---Compute a melee strike using weapon damage, an AP coefficient, or flat base damage.
---@param spellData table Catalog spell definition.
---@param rankData table Selected rank with base values and optional overrides.
---@param playerState table Current spell power, attack power, and/or weapon snapshot.
---@param combatRules? table Profile weapon scaling rules; defaults to those of the active client.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeMeleeDirect(spellData, rankData, playerState, combatRules)
    local stats = playerState.stats
    local ap = stats.attackPower or 0

    if spellData.weaponDamage then
        combatRules = combatRules or ns.GameProfile.combat
        -- Type 1: Weapon strike — weapon damage + normalized AP + flat bonus
        local normalizedSpeed = spellData.normalizedSpeed
            or combatRules.normalizedWeaponSpeed[stats.mainHandWeaponType] or combatRules.defaultWeaponSpeed
        local weaponMin = stats.mainHandWeaponDmgMin or 0
        local weaponMax = stats.mainHandWeaponDmgMax or 0
        local apBonus = ap / combatRules.attackPowerPerDps * normalizedSpeed
        local flatBonus = rankData.minDmg or 0
        local weaponMult = spellData.weaponMultiplier or 1.0

        local minResult = (weaponMin + apBonus + flatBonus) * weaponMult
        local maxResult = (weaponMax + apBonus + flatBonus) * weaponMult
        local avgResult = (minResult + maxResult) / 2

        return {
            spellData = spellData,
            rankData = rankData,
            avgBaseDamage = avgResult,
            minBaseDamage = minResult,
            maxBaseDamage = maxResult,
            coefficient = 0,
            spellPowerBonus = 0,
            weaponBonus = 0,  -- weapon damage already included in base
            totalDamage = avgResult,
            totalMin = minResult,
            totalMax = maxResult,
            castTime = spellData.castTime,
        }

    elseif spellData.apCoefficient or rankData.apCoefficient then
        -- Type 2: AP-based - AP * coefficient + optional base damage
        -- Bloodthirst-style (no base) and Eviscerate/Envenom-style (with base)
        -- Per-rank override: rank.apCoefficient takes precedence over spell-level.
        -- Note: rank.coefficient is reserved for SP-scaling spells; do not accept it
        -- here to avoid ambiguous SP vs AP semantics for melee spells.
        local effectiveCoeff = rankData.apCoefficient or spellData.apCoefficient or 0
        local apDmg = ap * effectiveCoeff
        local baseMin = rankData.minDmg or 0
        local baseMax = rankData.maxDmg or 0
        local avgBase = (baseMin + baseMax) / 2
        return {
            spellData = spellData,
            rankData = rankData,
            avgBaseDamage = avgBase,
            minBaseDamage = baseMin,
            maxBaseDamage = baseMax,
            coefficient = effectiveCoeff,
            spellPowerBonus = apDmg,
            totalDamage = avgBase + apDmg,
            totalMin = baseMin + apDmg,
            totalMax = baseMax + apDmg,
            castTime = spellData.castTime,
        }

    else
        -- Type 3: Flat damage (Thunder Clap-style) — just rank min/max
        local avgBase = (rankData.minDmg + rankData.maxDmg) / 2
        return {
            spellData = spellData,
            rankData = rankData,
            avgBaseDamage = avgBase,
            minBaseDamage = rankData.minDmg,
            maxBaseDamage = rankData.maxDmg,
            coefficient = 0,
            spellPowerBonus = 0,
            totalDamage = avgBase,
            totalMin = rankData.minDmg,
            totalMax = rankData.maxDmg,
            castTime = spellData.castTime,
        }
    end
end

---Compute raw damage per tick and over the full duration, before periodic damage modifiers.
---@param spellData table Catalog spell definition.
---@param rankData table Selected rank with base values and optional overrides.
---@param playerState table Current spell power, attack power, and/or weapon snapshot.
---@param combatRules? table Profile weapon scaling rules; defaults to those of the active client.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeDot(spellData, rankData, playerState, combatRules)
    local scalingPower
    if spellData.scalingType == "ranged" then
        scalingPower = playerState.stats.rangedAttackPower or 0
    elseif spellData.scalingType == "melee" then
        local ap = playerState.stats.attackPower or 0
        -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
        -- Allows individual ranks to use different SP/AP coefficients.
        local coefficient = rankData.coefficient or rankData.apCoefficient
            or spellData.coefficient or spellData.apCoefficient or 0
        local baseDmg = rankData.totalDmg or 0
        -- For melee bleeds with weapon scaling (like Rend)
        if spellData.weaponDotCoefficient then
            combatRules = combatRules or ns.GameProfile.combat
            local weaponAvg = ((playerState.stats.mainHandWeaponDmgMin or 0)
                + (playerState.stats.mainHandWeaponDmgMax or 0)) / 2
            local weaponSpeed = playerState.stats.mainHandWeaponSpeed or combatRules.defaultWeaponSpeed
            local normalizedDmg = weaponAvg + ap / combatRules.attackPowerPerDps * weaponSpeed
            baseDmg = baseDmg + spellData.weaponDotCoefficient * (rankData.numTicks or 1) * normalizedDmg
        end
        local spBonus = ap * coefficient
        local totalDmg = baseDmg + spBonus
        local numTicks = rankData.numTicks or spellData.numTicks
        if not numTicks or numTicks == 0 then numTicks = 1 end
        local tickDmg = totalDmg / numTicks
        return {
            spellData = spellData,
            rankData = rankData,
            avgBaseDamage = baseDmg,
            coefficient = coefficient,
            spellPowerBonus = spBonus,
            totalDamage = totalDmg,
            tickDamage = tickDmg,
            numTicks = numTicks,
            duration = rankData.duration or spellData.duration,
            castTime = spellData.castTime,
        }
    else
        scalingPower = playerState.stats.spellPower[spellData.school] or 0
    end
    -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
    -- Allows individual ranks to use different SP coefficients.
    local effectiveCoeff = rankData.coefficient or spellData.coefficient or 0
    local spBonus = scalingPower * effectiveCoeff
    local totalDmg = rankData.totalDmg + spBonus
    local numTicks = rankData.numTicks or spellData.numTicks
    if not numTicks or numTicks == 0 then numTicks = 1 end
    local tickDmg = totalDmg / numTicks

    return {
        spellData = spellData,
        rankData = rankData,
        avgBaseDamage = rankData.totalDmg,
        coefficient = effectiveCoeff,
        spellPowerBonus = spBonus,
        totalDamage = totalDmg,
        tickDamage = tickDmg,
        numTicks = numTicks,
        duration = rankData.duration or spellData.duration,
        castTime = spellData.castTime,
    }
end

---Calculate the direct and periodic portions independently before modifiers.
---@param spellData table Catalog spell definition.
---@param rankData table Rank base values for the direct hit and ticks.
---@param playerState table Relevant spell power and attack power.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeHybrid(spellData, rankData, playerState)
    local scalingPower
    if spellData.scalingType == "ranged" then
        scalingPower = playerState.stats.rangedAttackPower or 0
    elseif spellData.scalingType == "melee" then
        scalingPower = playerState.stats.attackPower or 0
    else
        scalingPower = playerState.stats.spellPower[spellData.school] or 0
    end

    -- Per-rank override: rank.directCoefficient/dotCoefficient take precedence over the
    -- spell-level values so each rank can provide its own scaling.
    local directCoeff = rankData.directCoefficient
        or spellData.directCoefficient or spellData.apCoefficient or 0
    local directAvg = (rankData.minDmg + rankData.maxDmg) / 2
    local directSpBonus = scalingPower * directCoeff
    local directDamage = directAvg + directSpBonus

    -- DoT portion
    local dotCoeff = rankData.dotCoefficient
        or spellData.dotCoefficient or spellData.dotApCoefficient or 0
    local dotSpBonus = scalingPower * dotCoeff
    local dotDamage = rankData.dotDmg + dotSpBonus
    local numTicks = rankData.numTicks or spellData.numTicks
    if not numTicks or numTicks == 0 then numTicks = 1 end
    local tickDamage = dotDamage / numTicks

    return {
        spellData = spellData,
        rankData = rankData,
        -- Direct fields
        avgBaseDamage = directAvg,
        minBaseDamage = rankData.minDmg,
        maxBaseDamage = rankData.maxDmg,
        directCoefficient = directCoeff,
        directSpBonus = directSpBonus,
        directDamage = directDamage,
        directMin = rankData.minDmg + directSpBonus,
        directMax = rankData.maxDmg + directSpBonus,
        -- DoT fields
        dotCoefficient = dotCoeff,
        dotSpBonus = dotSpBonus,
        dotBaseDamage = rankData.dotDmg,
        dotDamage = dotDamage,
        tickDamage = tickDamage,
        numTicks = numTicks,
        duration = rankData.duration or spellData.duration,
        -- Combined
        coefficient = directCoeff + dotCoeff,
        spellPowerBonus = directSpBonus + dotSpBonus,
        totalDamage = directDamage + dotDamage,
        castTime = spellData.castTime,
    }
end

---Calculate the base output per tick and over a full channel.
---@param spellData table Catalog spell definition.
---@param rankData table Rank base values, tick count, and optional coefficient.
---@param playerState table Relevant spell power and attack power.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeChannel(spellData, rankData, playerState)
    local scalingPower
    if spellData.scalingType == "ranged" then
        scalingPower = playerState.stats.rangedAttackPower or 0
    elseif spellData.scalingType == "melee" then
        scalingPower = playerState.stats.attackPower or 0
    else
        scalingPower = playerState.stats.spellPower[spellData.school] or 0
    end
    -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
    -- Allows individual ranks to use different SP coefficients.
    local effectiveCoeff = rankData.coefficient or spellData.coefficient or 0
    local spBonus = scalingPower * effectiveCoeff
    local totalDmg = rankData.totalDmg + spBonus
    local numTicks = rankData.numTicks or spellData.numTicks
    if not numTicks or numTicks == 0 then numTicks = 1 end
    local tickDmg = totalDmg / numTicks

    return {
        spellData = spellData,
        rankData = rankData,
        avgBaseDamage = rankData.totalDmg,
        coefficient = effectiveCoeff,
        spellPowerBonus = spBonus,
        totalDamage = totalDmg,
        tickDamage = tickDmg,
        numTicks = numTicks,
        duration = rankData.duration or spellData.duration,
        castTime = spellData.castTime,
    }
end

---Calculate a utility spell’s resource cost and gain.
---@param spellData table Catalog spell definition.
---@param rankData table Rank resource cost/gain and optional coefficient.
---@param playerState table Spell power used by the utility spell.
---@return table baseResult Unmodified spell values.
function BaseSpellValues.ComputeUtility(spellData, rankData, playerState)
    local scalingPower
    if spellData.scalingType == "ranged" then
        scalingPower = playerState.stats.rangedAttackPower or 0
    elseif spellData.scalingType == "melee" then
        scalingPower = playerState.stats.attackPower or 0
    else
        scalingPower = playerState.stats.spellPower[spellData.school] or 0
    end
    -- Per-rank override: rank.coefficient takes precedence over spellData.coefficient.
    -- Allows individual ranks to use different SP coefficients.
    local effectiveCoeff = rankData.coefficient or spellData.coefficient or 0
    local spBonus = scalingPower * effectiveCoeff
    local manaGain = rankData.manaGain + spBonus

    return {
        spellData = spellData,
        rankData = rankData,
        coefficient = effectiveCoeff,
        spellPowerBonus = spBonus,
        healthCost = rankData.healthCost,
        manaGain = manaGain,
        castTime = spellData.castTime or 0,
    }
end
