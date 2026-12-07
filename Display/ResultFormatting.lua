-------------------------------------------------------------------------------
-- ResultFormatting.lua
-- Shared formatting helpers for Presentation layer (Tooltip, ActionBar)
--
-- Supported versions: Retail, MoP Classic, TBC Anniversary, Cata, Classic
-------------------------------------------------------------------------------

local ADDON_NAME, ns = ...

local format = string.format
local floor = math.floor

local ResultFormatting = {}
ns.ResultFormatting = ResultFormatting

-------------------------------------------------------------------------------
-- Color Palette (shared across Tooltip and ActionBar)
-------------------------------------------------------------------------------
ResultFormatting.COLOR_GOLD   = "|cffd1a800"    -- Headers, addon name
ResultFormatting.COLOR_GREEN  = "|cff00ff00"    -- DPS values, positive modifiers
ResultFormatting.COLOR_WHITE  = "|cffffffff"    -- Default stat values
ResultFormatting.COLOR_LABEL  = "|cffc0a060"    -- Dim labels (Coeff, Cast, etc.)
ResultFormatting.COLOR_RESET  = "|r"

-------------------------------------------------------------------------------
-- Symbol Constants (replace raw UTF-8 escape sequences)
-------------------------------------------------------------------------------
ResultFormatting.MULTIPLY = "x"     -- crit multiplier prefix
ResultFormatting.ARROW    = "->"    -- used in utility spells (HP -> mana)
ResultFormatting.BULLET   = "-"     -- list separator

-------------------------------------------------------------------------------
-- FormatNumber(n)
-- Compact display: 10000+ -> "15k", 1000-9999 -> "1.5k", else integer "581"
-------------------------------------------------------------------------------
function ResultFormatting.FormatNumber(n)
    if n == nil then return "?" end
    if n >= 10000 then
        return format("%.0fk", n / 1000)
    elseif n >= 1000 then
        return format("%.1fk", n / 1000)
    else
        return tostring(floor(n + 0.5))
    end
end

-------------------------------------------------------------------------------
-- FormatNumberFull(n)
-- Full integer display without "k" abbreviation: 15000 -> "15000"
-------------------------------------------------------------------------------
function ResultFormatting.FormatNumberFull(n)
    if n == nil then return "?" end
    return tostring(floor(n + 0.5))
end

-------------------------------------------------------------------------------
-- FormatDPS(n)
-- DPS/HPS with one decimal place, "k" suffix for large values.
-------------------------------------------------------------------------------
function ResultFormatting.FormatDPS(n)
    if n == nil then return "?" end
    if n >= 10000 then
        return format("%.0fk", n / 1000)
    elseif n >= 1000 then
        return format("%.1fk", n / 1000)
    else
        return format("%.1f", n)
    end
end

-------------------------------------------------------------------------------
-- GetSchoolColor(school)
-- Returns the WoW color escape code for a spell school bitmask.
-- Falls back to white for unknown schools.
-------------------------------------------------------------------------------
function ResultFormatting.GetSchoolColor(school)
    return ns.SCHOOL_COLORS and ns.SCHOOL_COLORS[school] or ResultFormatting.COLOR_WHITE
end

-------------------------------------------------------------------------------
-- ColorValue(text, school)
-- Wraps a string in school color codes with reset.
-------------------------------------------------------------------------------
function ResultFormatting.ColorValue(text, school)
    return ResultFormatting.GetSchoolColor(school) .. text .. ResultFormatting.COLOR_RESET
end
