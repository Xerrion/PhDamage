-------------------------------------------------------------------------------
-- AddonLifecycle.lua
-- Ace3 addon object creation and namespace wiring
--
-- Supported versions: TBC Anniversary
-------------------------------------------------------------------------------

local ADDON_NAME, ns = ...

-------------------------------------------------------------------------------
-- Ace3 Addon Creation
-------------------------------------------------------------------------------
local PhDamage = LibStub("AceAddon-3.0"):NewAddon(ADDON_NAME, "AceConsole-3.0", "AceEvent-3.0")
ns.Addon = PhDamage

-- Sub-tables on the namespace for each layer to populate
ns.Calculation = {}         -- populated by Calculation/*.lua

-------------------------------------------------------------------------------
-- Saved Variables Defaults
-------------------------------------------------------------------------------
local DB_DEFAULTS = {
    profile = {
        enabled = true,
        verbose = false,
        overlay = {
            anchor             = "BOTTOM",
            offsetX            = 0,
            offsetY            = 2,
            fontSize           = 10,
            abbreviateNumbers  = true,
        },
        tooltip = {
            position = "BOTTOM",
            offsetX  = 0,
            offsetY  = 0,
        },
    },
}
ns.DB_DEFAULTS = DB_DEFAULTS

-------------------------------------------------------------------------------
-- Lifecycle: OnInitialize (runs once, before PLAYER_LOGIN)
-------------------------------------------------------------------------------
function PhDamage:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("PhDamageDB", DB_DEFAULTS, true)

    -- Register slash commands
    self:RegisterChatCommand("phd", "OnSlashCommand")
    self:RegisterChatCommand("phdamage", "OnSlashCommand")

    -- Register the AceConfig options panel
    if ns.AddonOptions and ns.AddonOptions.Register then
        ns.AddonOptions:Register()
    end

    -- Apply tooltip position settings
    if ns.SpellTooltip and ns.SpellTooltip.ApplySettings then
        ns.SpellTooltip.ApplySettings()
    end

    self:Print("PhDamage loaded. Type /phd for diagnostics.")
end

-------------------------------------------------------------------------------
-- Lifecycle: OnEnable (runs when addon is enabled)
-------------------------------------------------------------------------------
function PhDamage:OnEnable()
    -- Events module handles all event registration
    if ns.PlayerStateEvents and ns.PlayerStateEvents.RegisterAll then
        ns.PlayerStateEvents.RegisterAll()
    end
end

-------------------------------------------------------------------------------
-- Lifecycle: OnDisable
-------------------------------------------------------------------------------
function PhDamage:OnDisable()
    -- Events module handles cleanup
    if ns.PlayerStateEvents and ns.PlayerStateEvents.UnregisterAll then
        ns.PlayerStateEvents.UnregisterAll()
    end
    -- Invalidate cached state so stale data isn't served on re-enable
    if ns.PlayerStateReader and ns.PlayerStateReader.Invalidate then
        ns.PlayerStateReader.Invalidate()
    end
end

-------------------------------------------------------------------------------
-- Slash Command Router
-------------------------------------------------------------------------------

---Route a /phd or /phdamage command to settings, diagnostics, or help.
---@param input string Raw command text after the slash command; may be empty.
function PhDamage:OnSlashCommand(input)
    if not ns.CalculationDiagnostics then
        self:Print("Diagnostics module not loaded.")
        return
    end

    local args = { strsplit(" ", input) }
    local cmd = args[1] and strlower(args[1]) or ""

    if cmd == "state" then
        ns.CalculationDiagnostics.PrintState()
    elseif cmd == "spell" then
        local spellInput = table.concat(args, " ", 2)
        local linkName = spellInput:match("|Hspell:%d+.-|h%[(.-)%]|h")
        ns.CalculationDiagnostics.PrintSpell(linkName or spellInput)
    elseif cmd == "config" then
        if ns.AddonOptions and ns.AddonOptions.Open then
            ns.AddonOptions:Open()
        else
            self:Print("Options module not loaded.")
        end
    elseif cmd == "debug" then
        local slot = tonumber(args[2])
        ns.CalculationDiagnostics.PrintDebug(slot)
    elseif cmd == "help" then
        self:Print("Usage:")
        self:Print("  /phd - Show all spell computations")
        self:Print("  /phd state - Show current player state snapshot")
        self:Print("  /phd spell <name> - Detailed breakdown for one spell")
        self:Print("  /phd config - Open the overlay options panel")
        self:Print("  /phd debug [slot] - Diagnose action slot(s) (default: bar 1-12)")
        self:Print("  /phd help - Show this help")
    else
        ns.CalculationDiagnostics.PrintAll()
    end
end
