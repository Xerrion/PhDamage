-------------------------------------------------------------------------------
-- PlayerStateEvents.lua
-- WoW event registration and state invalidation triggers
--
-- Supported versions: TBC Anniversary
-------------------------------------------------------------------------------

local ADDON_NAME, ns = ...

local PlayerStateEvents = {}
ns.PlayerStateEvents = PlayerStateEvents

-- Cache WoW API
local C_Timer = C_Timer

-- Guard to skip redundant ActionBar.Initialize() calls after the first success
local actionBarInitialized = false

-- PlayerStateEvents that should trigger a full state rebuild
local STATE_EVENTS = {
    "PLAYER_ENTERING_WORLD",
    "UNIT_AURA",
    "CHARACTER_POINTS_CHANGED",
    "PLAYER_DAMAGE_DONE_MODS",
    "SPELL_POWER_CHANGED",          -- Exists in TBC 2.5.5; pcall as defensive measure
    "UNIT_STATS",
    "PLAYER_TALENT_UPDATE",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_TARGET_CHANGED",
}

-- Resolve the Addon object lazily to handle load order gracefully
local function GetAddon()
    return ns.Addon
end

function PlayerStateEvents.RegisterAll()
    local addon = GetAddon()
    if not addon then return end

    for _, event in ipairs(STATE_EVENTS) do
        pcall(function()
            addon:RegisterEvent(event, PlayerStateEvents.OnStateEvent)
        end)
    end
end

function PlayerStateEvents.UnregisterAll()
    local addon = GetAddon()
    if not addon then return end

    for _, event in ipairs(STATE_EVENTS) do
        pcall(function()
            addon:UnregisterEvent(event)
        end)
    end
end

-- State change throttling: coalesce rapid events into a single SendMessage
local stateChangePending = false
local function FlushStateChange()
    stateChangePending = false
    local addon = GetAddon()
    if addon then
        addon:SendMessage("PHDAMAGE_STATE_CHANGED")
    end
end

---Invalidate the snapshot and schedule one coalesced refresh for relevant game events.
---@param event string WoW event name sent by AceEvent.
---@param unitToken? string Unit token for unit-scoped events; ignored for other events.
function PlayerStateEvents.OnStateEvent(event, unitToken)
    -- UNIT_AURA and UNIT_STATS fire for all units; care about player and target
    if (event == "UNIT_AURA" or event == "UNIT_STATS") and unitToken ~= "player" and unitToken ~= "target" then
        return
    end

    -- Invalidate cached state (cheap: just sets dirty flag)
    if ns.PlayerStateReader then
        ns.PlayerStateReader.Invalidate()
    end

    -- Initialize ActionBar on first PLAYER_ENTERING_WORLD (buttons must exist)
    if event == "PLAYER_ENTERING_WORLD" and not actionBarInitialized then
        if ns.ActionBarOverlay and ns.ActionBarOverlay.Initialize then
            ns.ActionBarOverlay.Initialize()
            actionBarInitialized = true
        end
    end

    -- Throttle the state-changed message to avoid redundant recomputes
    if not stateChangePending then
        stateChangePending = true
        C_Timer.After(0.1, FlushStateChange)
    end
end
