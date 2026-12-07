-------------------------------------------------------------------------------
-- CalculationDiagnostics.lua
-- Slash command diagnostic output for PhDamage
-- Provides /phd, /phd state, /phd spell <name>, /phd config, /phd debug [slot] commands.
--
-- Supported versions: TBC Anniversary
-------------------------------------------------------------------------------

local ADDON_NAME, ns = ...

local CalculationDiagnostics = {}
ns.CalculationDiagnostics = CalculationDiagnostics

-- Color codes
local COLOR_HEADER = "|cff00ccff"   -- cyan
local COLOR_SPELL = "|cffffcc00"    -- gold
local COLOR_VALUE = "|cffffffff"    -- white
local COLOR_LABEL = "|cffaaaaaa"    -- gray
local COLOR_GOOD = "|cff00ff00"     -- green
local COLOR_RESET = "|r"

-- School-specific colors
local SCHOOL_COLORS = ns.SCHOOL_COLORS

-- Decorative line characters (WoW chat supports UTF-8)
local LINE_DOUBLE = string.rep("=", 40)  -- ═ repeated
local LINE_SINGLE = string.rep("-", 28)  -- ─ repeated

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

function CalculationDiagnostics.Print(msg)
    ns.Addon:Print(msg)
end

function CalculationDiagnostics.FormatNumber(n)
    if n == nil then
        return "?"
    end
    if n == math.floor(n) then
        return tostring(math.floor(n))
    end
    return string.format("%.1f", n)
end

function CalculationDiagnostics.FormatPercent(fraction)
    if fraction == nil then
        return "?"
    end
    return string.format("%.1f%%", fraction * 100)
end

function CalculationDiagnostics.GetSchoolColor(school)
    return SCHOOL_COLORS[school] or COLOR_VALUE
end

local function GetSchoolName(school)
    return ns.SCHOOL_NAMES[school] or "Unknown"
end

local function SafeCoefficient(coeff)
    return (coeff and coeff > 0) and coeff or 1
end

local function LabelValue(label, value)
    return COLOR_LABEL .. label .. ": " .. COLOR_RESET .. COLOR_VALUE .. value .. COLOR_RESET
end

-------------------------------------------------------------------------------
-- PrintAll()
-- Dump all spell computations: header + one-line summary per spell
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintAll()
    local state = ns.PlayerStateReader.GetCachedState()
    if not state then
        CalculationDiagnostics.Print("No player state available.")
        return
    end

    local results = ns.Calculation.SpellEvaluator.EvaluateAll(state)
    if not results or #results == 0 then
        CalculationDiagnostics.Print("No spells computed. Is spell data loaded for your class?")
        return
    end

    -- Header
    local className = state.class or "Unknown"
    local level = state.level or "?"
CalculationDiagnostics.Print(COLOR_HEADER .. "PhDamage - "
        .. className .. " (Level " .. level .. ")" .. COLOR_RESET)
    CalculationDiagnostics.Print(COLOR_HEADER .. LINE_DOUBLE .. COLOR_RESET)

    for _, r in ipairs(results) do
        CalculationDiagnostics.PrintSpellSummary(r)
    end
end

-------------------------------------------------------------------------------
-- PrintSpellSummary(r)
-- One-line + detail line for a single SpellResult in the PrintAll list
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellSummary(r)
    local FN = CalculationDiagnostics.FormatNumber
    local FP = CalculationDiagnostics.FormatPercent
    local schoolColor = CalculationDiagnostics.GetSchoolColor(r.school)
    local rankStr = r.rank and (" (R" .. r.rank .. ")") or ""

    if r.spellType == "utility" then
        -- Utility: health/pet mana → player mana
        local sourceStr
        if r.healthCost then
            sourceStr = COLOR_VALUE .. FN(r.healthCost) .. COLOR_RESET .. " HP -> "
        else
            sourceStr = ""
        end
        CalculationDiagnostics.Print(
            COLOR_SPELL .. r.spellName .. rankStr .. COLOR_RESET .. ": "
            .. sourceStr
            .. COLOR_GOOD .. FN(r.manaGain) .. COLOR_RESET .. " mana"
        )
        CalculationDiagnostics.Print(
            "  " .. LabelValue("Coeff", string.format("%.4f", r.coefficient or 0))
            .. " | " .. LabelValue("+SP", FN(r.spellPowerBonus))
        )
        return
    end

    if r.spellType == "hybrid" then
        -- Immolate style: direct + DoT
        local castStr = r.castTime and (FN(r.castTime) .. "s cast") or "instant"
        CalculationDiagnostics.Print(
            COLOR_SPELL .. r.spellName .. rankStr .. COLOR_RESET .. ": "
            .. COLOR_VALUE .. FN(r.directDamage) .. COLOR_RESET .. " direct + "
            .. COLOR_VALUE .. FN(r.dotDamage) .. COLOR_RESET .. " DoT expected | "
            .. castStr
        )
        local baseMin = r.baseDamage and (r.baseDamage.min or 0) or 0
        local baseMax = r.baseDamage and (r.baseDamage.max or 0) or 0
        local directBase = (r.baseDamage and baseMin > 0)
            and FN((baseMin + baseMax) / 2)
            or FN(r.avgBaseDamage)
        local hybridDetailLine = "  "
            .. LabelValue("Direct", directBase .. " base + "
                .. FN(r.directSpBonus or r.spellPowerBonus) .. " SP")
            .. " | " .. LabelValue("Crit", (r.critChance or 0) > 0
and (FP(r.critChance) .. " (x" .. string.format("%.2f", r.critMultiplier or 0) .. ")")
                or "n/a")
        if r.armorReduction and r.armorReduction > 0 then
            hybridDetailLine = hybridDetailLine .. " | " .. LabelValue("Armor",
                "-" .. string.format("%.1f%%", r.armorReduction * 100))
        end
        CalculationDiagnostics.Print(hybridDetailLine)
        return
    end

    if r.isDot or r.spellType == "dot" then
        -- Pure DoT
        local durStr = r.duration and (FN(r.duration) .. "s DoT") or "DoT"
        CalculationDiagnostics.Print(
            COLOR_SPELL .. r.spellName .. rankStr .. COLOR_RESET .. ": "
            .. schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET .. " expected | "
            .. durStr .. " | "
            .. COLOR_GOOD .. FN(r.dps) .. " DPS" .. COLOR_RESET
        )
        local dotDetailLine = "  " .. LabelValue("Base", FN(r.avgBaseDamage))
            .. " | " .. LabelValue("+SP", FN(r.spellPowerBonus))
            .. " | " .. LabelValue("Crit", "n/a")
        if r.armorReduction and r.armorReduction > 0 then
            dotDetailLine = dotDetailLine .. " | " .. LabelValue("Armor",
                "-" .. string.format("%.1f%%", r.armorReduction * 100))
        end
        CalculationDiagnostics.Print(dotDetailLine)
        return
    end

    if r.isChanneled or r.spellType == "channel" then
        -- Channel (damage or healing)
        local isHealing = r.outputType == "healing"
        local valueLabel = isHealing and "healing expected" or "expected"
        local rateLabel = isHealing and "HPS" or "DPS"
        local durStr = r.duration and (FN(r.duration) .. "s channel") or "channel"
        CalculationDiagnostics.Print(
            COLOR_SPELL .. r.spellName .. rankStr .. COLOR_RESET .. ": "
            .. schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET .. " " .. valueLabel .. " | "
            .. durStr .. " | "
            .. COLOR_GOOD .. FN(r.dps) .. " " .. rateLabel .. COLOR_RESET
        )
        local chanDetailLine = "  " .. LabelValue("Base", FN(r.avgBaseDamage))
            .. " | " .. LabelValue("+SP", FN(r.spellPowerBonus))
            .. " | " .. LabelValue("Ticks", (r.numTicks or "?") .. "x" .. FN(r.tickDamage))
        if r.armorReduction and r.armorReduction > 0 then
            chanDetailLine = chanDetailLine .. " | " .. LabelValue("Armor",
                "-" .. string.format("%.1f%%", r.armorReduction * 100))
        end
        CalculationDiagnostics.Print(chanDetailLine)
        return
    end

    -- Direct (damage or absorption)
    local isAbsorption = r.outputType == "absorption"
    local valueLabel = isAbsorption and "absorption" or "expected"
    local rateLabel = isAbsorption and "APS" or "DPS"
    local castStr = (r.castTime and r.castTime > 0)
        and (FN(r.castTime) .. "s cast")
        or "instant"
    CalculationDiagnostics.Print(
        COLOR_SPELL .. r.spellName .. rankStr .. COLOR_RESET .. ": "
        .. schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET .. " " .. valueLabel .. " | "
        .. castStr .. " | "
        .. COLOR_GOOD .. FN(r.dps) .. " " .. rateLabel .. COLOR_RESET
    )
    local critStr = (r.critChance or 0) > 0
        and (FP(r.critChance) .. " (x" .. string.format("%.2f", r.critMultiplier or 0) .. ")")
        or "n/a"
    local detailLine = "  " .. LabelValue("Base", FN(r.avgBaseDamage))
        .. " | " .. LabelValue("+SP", FN(r.spellPowerBonus))
        .. " | " .. LabelValue("Crit", critStr)
    if r.armorReduction and r.armorReduction > 0 then
        detailLine = detailLine .. " | " .. LabelValue("Armor",
            "-" .. string.format("%.1f%%", r.armorReduction * 100))
    end
    CalculationDiagnostics.Print(detailLine)
end

-------------------------------------------------------------------------------
-- PrintSpell(spellName)
-- Detailed breakdown for a single spell
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpell(spellName)
    if not spellName or spellName == "" then
        CalculationDiagnostics.Print("Usage: /phd spell <name>")
        return
    end

    local state = ns.PlayerStateReader.GetCachedState()
    if not state then
        CalculationDiagnostics.Print("No player state available.")
        return
    end

    local r = ns.Calculation.SpellEvaluator.EvaluateByName(spellName, state)
    if not r then
        CalculationDiagnostics.Print("Spell not found: " .. COLOR_SPELL .. spellName .. COLOR_RESET)
        return
    end

    local FN = CalculationDiagnostics.FormatNumber
    local FP = CalculationDiagnostics.FormatPercent
    local schoolColor = CalculationDiagnostics.GetSchoolColor(r.school)
    local schoolName = GetSchoolName(r.school)
    local rankStr = r.rank and ("Rank " .. r.rank) or ""

    -- Header
    CalculationDiagnostics.Print(
        COLOR_SPELL .. r.spellName .. COLOR_RESET
        .. (rankStr ~= "" and (" (" .. rankStr .. ")") or "")
        .. " - " .. schoolColor .. schoolName .. COLOR_RESET
    )
    CalculationDiagnostics.Print(COLOR_LABEL .. LINE_SINGLE .. COLOR_RESET)

    if r.spellType == "utility" then
        CalculationDiagnostics.PrintSpellUtility(r, FN, FP)
        return
    end

    if r.spellType == "hybrid" then
        CalculationDiagnostics.PrintSpellHybrid(r, FN, FP, schoolColor, schoolName, state)
        return
    end

    if r.spellType == "dot" then
        CalculationDiagnostics.PrintSpellDot(r, FN, FP, schoolColor, schoolName, state)
        return
    end

    if r.spellType == "channel" then
        CalculationDiagnostics.PrintSpellChannel(r, FN, FP, schoolColor, schoolName, state)
        return
    end

    -- Direct damage
    CalculationDiagnostics.PrintSpellDirect(r, FN, FP, schoolColor, schoolName, state)
end

-------------------------------------------------------------------------------
-- PrintSpellDot — detailed DoT spell
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellDot(r, FN, FP, schoolColor, schoolName, state)
    if r.baseDamage then
        CalculationDiagnostics.Print("  " .. LabelValue("Base damage",
            FN(r.baseDamage.min or 0) .. " - " .. FN(r.baseDamage.max or 0)
            .. " (avg " .. FN(r.avgBaseDamage) .. ")"))
    else
        CalculationDiagnostics.Print("  " .. LabelValue("Base damage", FN(r.avgBaseDamage)))
    end
    CalculationDiagnostics.Print("  " .. LabelValue("SP coefficient", string.format("%.4f", r.coefficient or 0)))
    CalculationDiagnostics.Print("  " .. LabelValue("Spell power",
        schoolColor .. FN(r.spellPowerBonus / SafeCoefficient(r.coefficient)) .. " " .. schoolName .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue("SP contribution",
        COLOR_GOOD .. "+" .. FN(r.spellPowerBonus) .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue("Damage before mods", FN(r.damageBeforeMods)))
    if r.talentDamageBonus and r.talentDamageBonus > 0 then
        CalculationDiagnostics.Print("  " .. LabelValue("Talent Damage Bonus (additive)",
            "+" .. string.format("%.1f%%", r.talentDamageBonus * 100)))
    end
    CalculationDiagnostics.Print("  " .. LabelValue("Damage after mods", FN(r.damageAfterMods)))
    CalculationDiagnostics.Print("  " .. LabelValue("Duration",
        FN(r.duration) .. "s (" .. (r.numTicks or "?") .. " ticks)"))
    CalculationDiagnostics.Print("  " .. LabelValue("Per tick", FN(r.tickDamage)))
    CalculationDiagnostics.Print(
        "  " .. LabelValue("Expected total", COLOR_VALUE .. FN(r.expectedDamage) .. COLOR_RESET)
    )
    CalculationDiagnostics.Print("  " .. LabelValue("Hit chance", FP(r.hitChance)))
    CalculationDiagnostics.Print("  " .. LabelValue("Expected with miss",
        schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET))
    local castStr = (r.castTime and r.castTime > 0) and (FN(r.castTime) .. "s") or "instant"
    CalculationDiagnostics.Print("  " .. LabelValue("Cast time", castStr))
    if r.armorReduction and r.armorReduction > 0 then
        local armorVal = state and state.targetArmor or 0
        CalculationDiagnostics.Print("  " .. LabelValue("Armor",
            "-" .. string.format("%.1f%%", r.armorReduction * 100)
            .. " (" .. CalculationDiagnostics.FormatNumber(armorVal) .. " armor)"))
    end
    CalculationDiagnostics.Print("  " .. LabelValue("DPS", COLOR_GOOD .. FN(r.dps) .. COLOR_RESET))
end

-------------------------------------------------------------------------------
-- PrintSpellDirect — detailed direct damage spell
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellDirect(r, FN, FP, schoolColor, schoolName, state)
    local noun = r.outputType == "absorption" and "absorption" or "damage"
    local Noun = noun:sub(1, 1):upper() .. noun:sub(2)
    if r.baseDamage then
        CalculationDiagnostics.Print("  " .. LabelValue("Base " .. noun,
            FN(r.baseDamage.min or 0) .. " - " .. FN(r.baseDamage.max or 0)
            .. " (avg " .. FN(r.avgBaseDamage) .. ")"))
    else
        CalculationDiagnostics.Print("  " .. LabelValue("Base " .. noun, FN(r.avgBaseDamage)))
    end
    CalculationDiagnostics.Print("  " .. LabelValue("SP coefficient", string.format("%.4f", r.coefficient or 0)))
    CalculationDiagnostics.Print("  " .. LabelValue("Spell power",
        schoolColor .. FN(r.spellPowerBonus / SafeCoefficient(r.coefficient)) .. " " .. schoolName .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue("SP contribution",
        COLOR_GOOD .. "+" .. FN(r.spellPowerBonus) .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue(Noun .. " before mods", FN(r.damageBeforeMods)))
    if r.talentDamageBonus and r.talentDamageBonus > 0 then
        CalculationDiagnostics.Print("  " .. LabelValue("Talent Damage Bonus (additive)",
            "+" .. string.format("%.1f%%", r.talentDamageBonus * 100)))
    end
    CalculationDiagnostics.Print("  " .. LabelValue(Noun .. " after mods", FN(r.damageAfterMods)))
    CalculationDiagnostics.Print("  " .. LabelValue("Crit chance",
        (r.critChance or 0) > 0
and (FP(r.critChance) .. " (x" .. string.format("%.2f", r.critMultiplier or 0) .. " multiplier)")
            or "n/a"))
    CalculationDiagnostics.Print(
        "  " .. LabelValue("Expected " .. noun, COLOR_VALUE .. FN(r.expectedDamage) .. COLOR_RESET)
    )
    CalculationDiagnostics.Print("  " .. LabelValue("Hit chance", FP(r.hitChance)))
    CalculationDiagnostics.Print("  " .. LabelValue("Expected with miss",
        schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET))
    local castStr = (r.castTime and r.castTime > 0) and (FN(r.castTime) .. "s") or "instant"
    CalculationDiagnostics.Print("  " .. LabelValue("Cast time", castStr))
    if r.armorReduction and r.armorReduction > 0 then
        local armorVal = state and state.targetArmor or 0
        CalculationDiagnostics.Print("  " .. LabelValue("Armor",
            "-" .. string.format("%.1f%%", r.armorReduction * 100)
            .. " (" .. CalculationDiagnostics.FormatNumber(armorVal) .. " armor)"))
    end
    CalculationDiagnostics.Print("  " .. LabelValue(
        r.outputType == "absorption" and "APS" or "DPS",
        COLOR_GOOD .. FN(r.dps) .. COLOR_RESET))
end

-------------------------------------------------------------------------------
-- PrintSpellChannel — detailed channel spell
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellChannel(r, FN, FP, schoolColor, schoolName, state)
    local noun = r.outputType == "healing" and "healing" or "damage"
    local Noun = noun:sub(1, 1):upper() .. noun:sub(2)
    local rateLabel = r.outputType == "healing" and "HPS" or "DPS"
    CalculationDiagnostics.Print("  " .. LabelValue("Total base " .. noun, FN(r.avgBaseDamage)))
    CalculationDiagnostics.Print("  " .. LabelValue("SP coefficient", string.format("%.4f", r.coefficient or 0)))
    CalculationDiagnostics.Print("  " .. LabelValue("Spell power",
        schoolColor .. FN(r.spellPowerBonus / SafeCoefficient(r.coefficient)) .. " " .. schoolName .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue("SP contribution",
        COLOR_GOOD .. "+" .. FN(r.spellPowerBonus) .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue(Noun .. " before mods", FN(r.damageBeforeMods)))
    if r.talentDamageBonus and r.talentDamageBonus > 0 then
        CalculationDiagnostics.Print("  " .. LabelValue("Talent Damage Bonus (additive)",
            "+" .. string.format("%.1f%%", r.talentDamageBonus * 100)))
    end
    CalculationDiagnostics.Print("  " .. LabelValue(Noun .. " after mods", FN(r.damageAfterMods)))
    CalculationDiagnostics.Print("  " .. LabelValue("Channel duration",
        FN(r.duration) .. "s (" .. (r.numTicks or "?") .. " ticks)"))
    CalculationDiagnostics.Print("  " .. LabelValue("Per tick", FN(r.tickDamage)))
    CalculationDiagnostics.Print(
        "  " .. LabelValue("Expected total", COLOR_VALUE .. FN(r.expectedDamage) .. COLOR_RESET)
    )
    CalculationDiagnostics.Print("  " .. LabelValue("Hit chance", FP(r.hitChance)))
    CalculationDiagnostics.Print("  " .. LabelValue("Expected with miss",
        schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET))
    if r.armorReduction and r.armorReduction > 0 then
        local armorVal = state and state.targetArmor or 0
        CalculationDiagnostics.Print("  " .. LabelValue("Armor",
            "-" .. string.format("%.1f%%", r.armorReduction * 100)
            .. " (" .. CalculationDiagnostics.FormatNumber(armorVal) .. " armor)"))
    end
    CalculationDiagnostics.Print("  " .. LabelValue(rateLabel, COLOR_GOOD .. FN(r.dps) .. COLOR_RESET))
end

-------------------------------------------------------------------------------
-- PrintSpellHybrid — detailed hybrid spell (Immolate)
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellHybrid(r, FN, FP, schoolColor, _schoolName, state)
    -- Direct portion
    CalculationDiagnostics.Print("  " .. COLOR_HEADER .. "Direct Portion" .. COLOR_RESET)
    if r.baseDamage then
        local baseMin = r.baseDamage.min or 0
        local baseMax = r.baseDamage.max or 0
        CalculationDiagnostics.Print("    " .. LabelValue("Base damage",
            FN(baseMin) .. " - " .. FN(baseMax)
            .. " (avg " .. FN((baseMin + baseMax) / 2) .. ")"))
    else
        CalculationDiagnostics.Print("    " .. LabelValue("Base damage", FN(r.avgBaseDamage)))
    end
    CalculationDiagnostics.Print("    " .. LabelValue("Expected direct",
        COLOR_VALUE .. FN(r.directDamage) .. COLOR_RESET))

    -- DoT portion
    CalculationDiagnostics.Print("  " .. COLOR_HEADER .. "DoT Portion" .. COLOR_RESET)
    CalculationDiagnostics.Print("    " .. LabelValue("Duration",
        FN(r.duration) .. "s (" .. (r.numTicks or "?") .. " ticks)"))
    CalculationDiagnostics.Print("    " .. LabelValue("Per tick", FN(r.tickDamage)))
    CalculationDiagnostics.Print("    " .. LabelValue("Total DoT",
        COLOR_VALUE .. FN(r.dotDamage) .. COLOR_RESET))

    -- Combined
    CalculationDiagnostics.Print("  " .. COLOR_HEADER .. "Combined" .. COLOR_RESET)
    CalculationDiagnostics.Print("    " .. LabelValue("SP coefficient", string.format("%.4f", r.coefficient or 0)))
    CalculationDiagnostics.Print("    " .. LabelValue("SP contribution",
        COLOR_GOOD .. "+" .. FN(r.spellPowerBonus) .. COLOR_RESET))
    if r.talentDamageBonus and r.talentDamageBonus > 0 then
        CalculationDiagnostics.Print("    " .. LabelValue("Talent Damage Bonus (additive)",
            "+" .. string.format("%.1f%%", r.talentDamageBonus * 100)))
    end
    CalculationDiagnostics.Print("    " .. LabelValue("Crit chance",
        (r.critChance or 0) > 0
and (FP(r.critChance) .. " (x" .. string.format("%.2f", r.critMultiplier or 0)
                .. " multiplier, direct only)")
            or "n/a"))
    CalculationDiagnostics.Print(
        "    " .. LabelValue("Expected total", COLOR_VALUE .. FN(r.expectedDamage) .. COLOR_RESET)
    )
    CalculationDiagnostics.Print("    " .. LabelValue("Hit chance", FP(r.hitChance)))
    CalculationDiagnostics.Print("    " .. LabelValue("Expected with miss",
        schoolColor .. FN(r.expectedDamageWithMiss) .. COLOR_RESET))
    local castStr = (r.castTime and r.castTime > 0) and (FN(r.castTime) .. "s") or "instant"
    CalculationDiagnostics.Print("    " .. LabelValue("Cast time", castStr))
    if r.armorReduction and r.armorReduction > 0 then
        local armorVal = state and state.targetArmor or 0
        CalculationDiagnostics.Print("    " .. LabelValue("Armor",
            "-" .. string.format("%.1f%%", r.armorReduction * 100)
            .. " (" .. CalculationDiagnostics.FormatNumber(armorVal) .. " armor)"))
    end
    CalculationDiagnostics.Print("    " .. LabelValue("DPS", COLOR_GOOD .. FN(r.dps) .. COLOR_RESET))
end

-------------------------------------------------------------------------------
-- PrintSpellUtility — detailed utility spell (Life Tap)
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintSpellUtility(r, FN, _FP)
    if r.healthCost then
        CalculationDiagnostics.Print("  " .. LabelValue("Health cost", COLOR_VALUE .. FN(r.healthCost) .. COLOR_RESET))
    end
    CalculationDiagnostics.Print("  " .. LabelValue("Mana gained", COLOR_GOOD .. FN(r.manaGain) .. COLOR_RESET))
    CalculationDiagnostics.Print("  " .. LabelValue("SP coefficient", string.format("%.4f", r.coefficient or 0)))
    CalculationDiagnostics.Print("  " .. LabelValue("SP contribution",
        COLOR_GOOD .. "+" .. FN(r.spellPowerBonus) .. COLOR_RESET))
    local castStr = (r.castTime and r.castTime > 0) and (FN(r.castTime) .. "s") or "instant"
    CalculationDiagnostics.Print("  " .. LabelValue("Cast time", castStr))
end

-------------------------------------------------------------------------------
-- PrintState()
-- Dump the current PlayerState snapshot
-------------------------------------------------------------------------------
function CalculationDiagnostics.PrintState()
    local state = ns.PlayerStateReader.GetCachedState()
    if not state then
        CalculationDiagnostics.Print("No player state available.")
        return
    end

    local FN = CalculationDiagnostics.FormatNumber
    local FP = CalculationDiagnostics.FormatPercent

    -- Header
    CalculationDiagnostics.Print(COLOR_HEADER .. "PhDamage - Player State" .. COLOR_RESET)
    CalculationDiagnostics.Print(COLOR_HEADER .. LINE_DOUBLE .. COLOR_RESET)

    -- Class and level
    CalculationDiagnostics.Print(
        LabelValue("Class", state.class or "?")
        .. " | " .. LabelValue("Level", tostring(state.level or "?")))

    if state.class == "HUNTER" then
        -- Ranged Attack Power
        CalculationDiagnostics.Print("")
        CalculationDiagnostics.Print(COLOR_HEADER .. "Ranged Stats:" .. COLOR_RESET)
        local rapColor = CalculationDiagnostics.GetSchoolColor(ns.SCHOOL_PHYSICAL)
        CalculationDiagnostics.Print("  " .. LabelValue("RAP",
            rapColor .. FN(state.stats.rangedAttackPower or 0) .. COLOR_RESET))

        -- Ranged Crit / Hit / Haste
        CalculationDiagnostics.Print(LabelValue("Ranged Crit", FP(state.stats.rangedCrit or 0)))
        CalculationDiagnostics.Print(LabelValue("Ranged Hit", FP(state.stats.rangedHit or 0)))
        CalculationDiagnostics.Print(LabelValue("Ranged Haste", FP(state.stats.rangedHaste or 0)))

        -- Weapon damage
        if state.stats.weaponDamage then
            CalculationDiagnostics.Print(LabelValue("Weapon Damage",
                FN(state.stats.weaponDamage.min or 0) .. " - " .. FN(state.stats.weaponDamage.max or 0)
                .. " (" .. string.format("%.1f", state.stats.rangedSpeed or 0) .. "s)"))
        end
    else
        -- Spell Power per school
        CalculationDiagnostics.Print("")
        CalculationDiagnostics.Print(COLOR_HEADER .. "Spell Power:" .. COLOR_RESET)
        local spLine = {}
        for _, school in ipairs(ns.MAGIC_SCHOOLS) do
            local name = GetSchoolName(school)
            local color = CalculationDiagnostics.GetSchoolColor(school)
            local sp = state.stats.spellPower[school] or 0
            spLine[#spLine + 1] = color .. name .. ": " .. COLOR_VALUE .. FN(sp) .. COLOR_RESET
        end
        CalculationDiagnostics.Print("  " .. table.concat(spLine, " | "))

        -- Healing power
        CalculationDiagnostics.Print(LabelValue("Healing Power", FN(state.stats.healingPower or 0)))

        -- Spell Crit per school
        CalculationDiagnostics.Print("")
        CalculationDiagnostics.Print(COLOR_HEADER .. "Spell Crit:" .. COLOR_RESET)
        local critLine = {}
        for _, school in ipairs(ns.MAGIC_SCHOOLS) do
            local name = GetSchoolName(school)
            local color = CalculationDiagnostics.GetSchoolColor(school)
            local crit = state.stats.spellCrit[school] or 0
            critLine[#critLine + 1] = color .. name .. ": " .. COLOR_VALUE .. FP(crit) .. COLOR_RESET
        end
        CalculationDiagnostics.Print("  " .. table.concat(critLine, " | "))

        -- Spell Hit and Haste
        CalculationDiagnostics.Print(LabelValue("Spell Hit", FP(state.stats.spellHit or 0)))
        CalculationDiagnostics.Print(LabelValue("Spell Haste", FP(state.stats.spellHaste or 0)))
    end

    -- Mana Regen
    if state.stats.manaRegen then
        CalculationDiagnostics.Print(
            LabelValue("Mana Regen",
                FN(state.stats.manaRegen.base or 0) .. " base / "
                .. FN(state.stats.manaRegen.casting or 0) .. " casting"))
    end

    -- Talents
    CalculationDiagnostics.Print("")
    CalculationDiagnostics.Print(COLOR_HEADER .. "Talents (active):" .. COLOR_RESET)
    local talentLines = {}
    local sortedKeys = {}
    for key, rank in pairs(state.talents) do
        if rank > 0 then
            sortedKeys[#sortedKeys + 1] = key
        end
    end
    table.sort(sortedKeys, function(a, b)
        local aTab, aIdx = a:match("^(%d+):(%d+)$")
        local bTab, bIdx = b:match("^(%d+):(%d+)$")
        aTab = tonumber(aTab) or 99
        aIdx = tonumber(aIdx) or 99
        bTab = tonumber(bTab) or 99
        bIdx = tonumber(bIdx) or 99
        if aTab ~= bTab then
            return aTab < bTab
        end
        return aIdx < bIdx
    end)

    for _, key in ipairs(sortedKeys) do
        local rank = state.talents[key]
        local entry = ns.TalentMap[(state.class or "UNKNOWN") .. ":" .. key]
        local name = entry and entry.name or key
        local maxRank = entry and entry.maxRank or "?"
        talentLines[#talentLines + 1] = COLOR_LABEL .. key .. COLOR_RESET .. " "
            .. COLOR_VALUE .. name .. COLOR_RESET
            .. " (" .. rank .. "/" .. maxRank .. ")"
    end

    if #talentLines > 0 then
        -- Print talents in groups of 2 per line for readability
        for i = 1, #talentLines, 2 do
            local line = "  " .. talentLines[i]
            if talentLines[i + 1] then
                line = line .. " | " .. talentLines[i + 1]
            end
            CalculationDiagnostics.Print(line)
        end
    else
        CalculationDiagnostics.Print("  " .. COLOR_LABEL .. "(none)" .. COLOR_RESET)
    end

    -- Auras
    CalculationDiagnostics.Print("")
    CalculationDiagnostics.Print(COLOR_HEADER .. "Active Auras:" .. COLOR_RESET)

    local function PrintAuras(label, auraSet)
        local names = {}
        for spellID, _ in pairs(auraSet) do
            local entry = ns.AuraMap[spellID]
            local name = entry and entry.name or ("ID:" .. spellID)
            names[#names + 1] = name
        end
        table.sort(names)
        if #names > 0 then
            CalculationDiagnostics.Print("  " .. COLOR_LABEL .. label .. ": " .. COLOR_RESET
                .. COLOR_VALUE .. table.concat(names, ", ") .. COLOR_RESET)
        else
            CalculationDiagnostics.Print("  " .. COLOR_LABEL .. label .. ": (none)" .. COLOR_RESET)
        end
    end

    PrintAuras("Player", state.auras.player or {})
    PrintAuras("Target", state.auras.target or {})
end

-------------------------------------------------------------------------------
-- PrintDebug(slot)
-- Diagnostic dump for action bar slot(s). When slot is nil, iterates the
-- default action bar (slots 1-12). When slot is a number, dumps just that slot.
-- Used to investigate why an expected overlay is missing on a given button.
-------------------------------------------------------------------------------

-- Cached WoW globals (Presentation layer is allowed to call WoW APIs)
local GetActionInfo = GetActionInfo
local GetMacroSpell = GetMacroSpell

-- Spell ID resolution is delegated to ns.SpellRankLookup, which caches its
-- lookup table for the session. If a future feature mutates ns.SpellData
-- at runtime, callers must invoke ns.SpellRankLookup.Rebuild() first.

local function FormatID(id)
    if id == nil then
        return "nil"
    end
    return tostring(id)
end

local function DumpSlot(slot)
    local actionType, id, subType = GetActionInfo(slot)

    if actionType == nil then
        CalculationDiagnostics.Print(COLOR_LABEL .. "slot " .. slot .. ": empty" .. COLOR_RESET)
        return
    end

    CalculationDiagnostics.Print(COLOR_HEADER .. "--- slot " .. slot .. " ---" .. COLOR_RESET)
    CalculationDiagnostics.Print("  " .. LabelValue("actionType", tostring(actionType))
        .. " | " .. LabelValue("id", FormatID(id))
        .. " | " .. LabelValue("subType", tostring(subType)))

    -- Resolve to a candidate spellID
    local spellID
    if actionType == "spell" then
        spellID = id
    elseif actionType == "macro" then
        local ok, result = pcall(GetMacroSpell, id)
        if ok then
            spellID = result
        end
        CalculationDiagnostics.Print("  " .. LabelValue("GetMacroSpell", FormatID(spellID)))
    end

    if actionType ~= "spell" and actionType ~= "macro" then
        CalculationDiagnostics.Print(
            "  " .. COLOR_LABEL .. "(not a spell or macro - skipping resolution)" .. COLOR_RESET
        )
        return
    end

    if not spellID then
        CalculationDiagnostics.Print("  " .. COLOR_LABEL .. "no spellID resolved (macro may not be /cast SpellName)"
            .. COLOR_RESET)
        return
    end

    -- Map any-rank spellID -> base spellID used by ns.SpellData
    local baseID = ns.SpellRankLookup.ResolveSpellID(spellID)
    if not baseID then
        CalculationDiagnostics.Print("  " .. LabelValue("base spellID", "no resolution")
            .. " | " .. LabelValue("SpellData", "absent"))
        return
    end

    if baseID == spellID then
        CalculationDiagnostics.Print("  " .. LabelValue("base spellID", tostring(baseID) .. " (direct)")
            .. " | " .. LabelValue("SpellData", COLOR_GOOD .. "present" .. COLOR_RESET))
    else
        CalculationDiagnostics.Print("  " .. LabelValue("base spellID", tostring(baseID)
            .. " (mapped from rank " .. tostring(spellID) .. ")")
            .. " | " .. LabelValue("SpellData", COLOR_GOOD .. "present" .. COLOR_RESET))
    end

    -- Run the pipeline
    local playerState = ns.PlayerStateReader and ns.PlayerStateReader.GetCachedState
        and ns.PlayerStateReader.GetCachedState() or nil
    if not playerState then
        CalculationDiagnostics.Print("  " .. LabelValue("Spell evaluation", "skipped (no cached player state)"))
        return
    end

    local ok, result = pcall(ns.Calculation.SpellEvaluator.Evaluate, baseID, playerState)
    if not ok then
        CalculationDiagnostics.Print("  " .. LabelValue("Spell evaluation", "error: " .. tostring(result)))
        return
    end

    if not result then
        CalculationDiagnostics.Print(
            "  " .. LabelValue("Spell evaluation", "no result (rank/level gate or unknown spell)")
        )
        return
    end

    local value = result.expectedDamageWithMiss or result.expectedDamage or result.manaGain
    CalculationDiagnostics.Print("  " .. LabelValue("Spell evaluation", COLOR_GOOD .. "ok" .. COLOR_RESET)
        .. " | " .. LabelValue("expected", CalculationDiagnostics.FormatNumber(value))
        .. " | " .. LabelValue("spellType", tostring(result.spellType or "direct")))
end

function CalculationDiagnostics.PrintDebug(slot)
    if slot ~= nil then
        if type(slot) ~= "number" or slot < 1 or slot > 120 then
            CalculationDiagnostics.Print("Usage: /phd debug [slot]  (slot must be 1-120)")
            return
        end
        CalculationDiagnostics.Print(COLOR_HEADER .. "PhDamage - Debug slot " .. slot .. COLOR_RESET)
        CalculationDiagnostics.Print(COLOR_HEADER .. LINE_SINGLE .. COLOR_RESET)
        DumpSlot(slot)
        return
    end

    CalculationDiagnostics.Print(COLOR_HEADER .. "PhDamage - Debug action bar (slots 1-12)" .. COLOR_RESET)
    CalculationDiagnostics.Print(COLOR_HEADER .. LINE_DOUBLE .. COLOR_RESET)
    for i = 1, 12 do
        DumpSlot(i)
    end
end
