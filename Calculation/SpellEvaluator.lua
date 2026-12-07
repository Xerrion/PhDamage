-------------------------------------------------------------------------------
-- SpellEvaluator.lua
-- Evaluate spells using the selected client data and an explicit player snapshot
-- Pure Lua — no WoW API calls
-------------------------------------------------------------------------------

local _, ns = ...

local SpellEvaluator = {}
ns.Calculation.SpellEvaluator = SpellEvaluator

---Evaluate one catalog spell: base values, modifiers, then expected output.
---@param spellID number Base spell ID from the catalog; use SpellRankLookup for a cast, rank, or tick ID.
---@param playerState table Snapshot with player level, stats, learned talents, and active player/target auras.
---@param rankIndex? number Existing rank to evaluate explicitly; otherwise choose the highest rank by player level.
---@param clientProfile? table Client combat rules and spell/talent/aura tables; defaults to the profile in the TOC.
---@return table? result Expected damage, healing, or utility output; nil for unknown, unlearned, or unsupported spells.
function SpellEvaluator.Evaluate(spellID, playerState, rankIndex, clientProfile)
    clientProfile = clientProfile or ns.GameProfile
    local spellData = clientProfile.spells[spellID]
    if not spellData then
        return nil
    end

    local BaseSpellValues = ns.Calculation.BaseSpellValues
    local SpellModifiers = ns.Calculation.SpellModifiers
    local ExpectedSpellResult = ns.Calculation.ExpectedSpellResult

    -- Step 1: Determine rank
    local rankNum, rankData
    if rankIndex and spellData.ranks and spellData.ranks[rankIndex] then
        rankNum = rankIndex
        rankData = spellData.ranks[rankIndex]
    else
        rankNum, rankData = BaseSpellValues.GetCurrentRank(spellData, playerState)
    end
    if not rankNum then
        return nil
    end

    -- Step 2: Compute the rank’s unmodified values
    local baseResult = BaseSpellValues.CalculateForRank(spellData, rankData, playerState, clientProfile.combat)
    if not baseResult then
        return nil
    end

    -- Step 3: Apply talent and aura modifiers
    local modifiedResult, modifiers = SpellModifiers.Apply(
        baseResult, spellData, playerState, clientProfile.talents, clientProfile.auras, clientProfile
    )
    if not modifiedResult then
        return nil
    end

    -- Step 4: Calculate the expected result
    local finalResult = ExpectedSpellResult.Calculate(
        modifiedResult, spellData, playerState, modifiers, clientProfile.combat
    )

    -- Step 5: Attach rank number
    finalResult.rank = rankNum
    finalResult.outputType = spellData.outputType

    return finalResult
end

---Evaluate every spell in the selected catalog and sort results by descending DPS, then by name.
---@param playerState table Same player snapshot used by Evaluate.
---@param clientProfile? table Profile override; defaults to the client profile loaded by the TOC.
---@return table[] results Results for spells that can be evaluated; an empty list if there are none.
function SpellEvaluator.EvaluateAll(playerState, clientProfile)
    clientProfile = clientProfile or ns.GameProfile
    local allResults = {}
    local n = 0

    for spellID, _ in pairs(clientProfile.spells) do
        local result = SpellEvaluator.Evaluate(spellID, playerState, nil, clientProfile)
        if result then
            n = n + 1
            allResults[n] = result
        end
    end

    table.sort(allResults, function(a, b)
        local aDps = a.dps or 0
        local bDps = b.dps or 0
        if aDps ~= bDps then
            return aDps > bDps
        end
        return (a.spellName or "") < (b.spellName or "")
    end)

    return allResults
end

---Evaluate the first catalog spell whose name matches, ignoring case.
---@param spellName string Full spell name as stored in the selected catalog, not a substring.
---@param playerState table Same player snapshot used by Evaluate.
---@param clientProfile? table Profile override; defaults to the client profile loaded by the TOC.
---@return table? result Expected spell output, or nil if no matching spell can be evaluated.
function SpellEvaluator.EvaluateByName(spellName, playerState, clientProfile)
    clientProfile = clientProfile or ns.GameProfile
    local lowerName = string.lower(spellName)

    for spellID, spellData in pairs(clientProfile.spells) do
        if string.lower(spellData.name) == lowerName then
            return SpellEvaluator.Evaluate(spellID, playerState, nil, clientProfile)
        end
    end

    return nil
end
