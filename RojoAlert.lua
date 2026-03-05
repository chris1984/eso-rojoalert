local ADDON_NAME = "RojoAlert"

-- Roaring Opportunist constants
local RO_BUFF_NAME   = "Major Slayer"
local RO_SET_NAME    = "Roaring Opportunist"
local RO_COOLDOWN_DURATION = 22 -- seconds
local RO_MAX_BUFF_DURATION = 12 -- max buff duration (cap for display)

-- Available alert sounds
local SOUND_CHOICES = {
    "Champion Points Committed",
    "Quest Completed",
    "Skill Gained",
    "Level Up Reward",
    "Duel Start",
    "New Notification",
}

local SOUND_MAP = {
    ["Champion Points Committed"] = SOUNDS.CHAMPION_POINTS_COMMITTED,
    ["Quest Completed"]           = SOUNDS.QUEST_COMPLETED,
    ["Skill Gained"]              = SOUNDS.SKILL_GAINED,
    ["Level Up Reward"]           = SOUNDS.LEVEL_UP_REWARD,
    ["Duel Start"]                = SOUNDS.DUEL_START,
    ["New Notification"]          = SOUNDS.NEW_NOTIFICATION,
}

-- Default colors (r, g, b, a)
local DEFAULT_COLORS = {
    active   = {0.2, 1.0, 0.2, 1},  -- Green
    cooldown = {1.0, 0.8, 0.0, 1},  -- Yellow
    alert    = {1.0, 0.3, 0.0, 1},  -- Orange
    ready    = {0.0, 1.0, 1.0, 1},  -- Cyan
}

-- Saved variable defaults
local defaults = {
    posX            = 0,
    posY            = -200,
    locked          = true,
    soundEnabled    = true,
    visualEnabled   = true,
    alertThreshold  = 3,
    scale           = 1.0,
    alertSound      = "Champion Points Committed",
    hideWhenSolo    = true,
    combatOnly      = false,
    showProgressBar = true,
    firstRun        = true,
    colorActive     = {0.2, 1.0, 0.2, 1},
    colorCooldown   = {1.0, 0.8, 0.0, 1},
    colorAlert      = {1.0, 0.3, 0.0, 1},
    colorReady      = {0.0, 1.0, 1.0, 1},
}

-- Color accessors (read from saved vars at runtime)
local function COLOR_ACTIVE()   return sv and sv.colorActive   or DEFAULT_COLORS.active   end
local function COLOR_COOLDOWN() return sv and sv.colorCooldown or DEFAULT_COLORS.cooldown end
local function COLOR_ALERT()    return sv and sv.colorAlert    or DEFAULT_COLORS.alert    end
local function COLOR_READY()    return sv and sv.colorReady    or DEFAULT_COLORS.ready    end

-- Runtime state
local sv            -- saved variables
local control       -- top-level UI control
local label         -- text label
local bg            -- backdrop
local bar           -- progress bar

local isWearingRO = false
local isInGroup   = false
local isInCombat  = false
local isTestMode  = false

local state = {
    buffActive       = false,
    buffEndTime      = 0,
    buffDuration     = 0,
    cooldownEndTime  = 0,
    cooldownDuration = 0,
    alertFired       = false,
    readyShown       = false,
}

---------------------------------------------------------------------------
-- Equipment check: is Roaring Opportunist 5-piece active?
---------------------------------------------------------------------------

local EQUIP_SLOTS = {
    EQUIP_SLOT_HEAD, EQUIP_SLOT_NECK, EQUIP_SLOT_CHEST, EQUIP_SLOT_SHOULDERS,
    EQUIP_SLOT_MAIN_HAND, EQUIP_SLOT_OFF_HAND, EQUIP_SLOT_WAIST,
    EQUIP_SLOT_LEGS, EQUIP_SLOT_FEET, EQUIP_SLOT_RING1, EQUIP_SLOT_RING2,
    EQUIP_SLOT_HAND, EQUIP_SLOT_BACKUP_MAIN, EQUIP_SLOT_BACKUP_OFF,
}

local function CheckWearingRO()
    for _, slot in ipairs(EQUIP_SLOTS) do
        local itemLink = GetItemLink(BAG_WORN, slot)
        if itemLink and itemLink ~= "" then
            local hasSet, setName, _, numEquipped = GetItemLinkSetInfo(itemLink)
            if hasSet and setName == RO_SET_NAME and numEquipped >= 5 then
                isWearingRO = true
                return
            end
        end
    end
    isWearingRO = false
end

---------------------------------------------------------------------------
-- Group check
---------------------------------------------------------------------------

local function CheckInGroup()
    isInGroup = IsUnitGrouped("player")
end

---------------------------------------------------------------------------
-- UI helpers
---------------------------------------------------------------------------

local function ApplyPosition()
    control:ClearAnchors()
    control:SetAnchor(CENTER, GuiRoot, CENTER, sv.posX, sv.posY)
end

local function ApplyScale()
    control:SetScale(sv.scale)
end

local function SetMovable(movable)
    control:SetMovable(movable)
    control:SetMouseEnabled(movable)
end

local function ShouldSuppress()
    if isTestMode then return false end
    if sv.hideWhenSolo and not isInGroup then return true end
    if sv.combatOnly and not isInCombat then return true end
    return false
end

local function UpdateDisplay(text, color)
    if not sv.visualEnabled or ShouldSuppress() then
        control:SetHidden(true)
        return
    end
    label:SetText(text)
    label:SetColor(unpack(color))
    control:SetHidden(false)
end

local function HideDisplay()
    control:SetHidden(true)
    control:SetAlpha(1.0)
    if bar then bar:SetHidden(true) end
end

---------------------------------------------------------------------------
-- Pulse animation
---------------------------------------------------------------------------

local PULSE_SPEED = 4 -- cycles per second
local PULSE_MIN_ALPHA = 0.3
local PULSE_MAX_ALPHA = 1.0

local function GetPulseAlpha()
    local t = GetFrameTimeSeconds() * PULSE_SPEED * math.pi * 2
    -- Oscillate between min and max alpha
    local range = PULSE_MAX_ALPHA - PULSE_MIN_ALPHA
    return PULSE_MIN_ALPHA + (math.sin(t) * 0.5 + 0.5) * range
end

---------------------------------------------------------------------------
-- Progress bar
---------------------------------------------------------------------------

local function UpdateBar(fraction, color)
    if not sv.showProgressBar then
        bar:SetHidden(true)
        return
    end
    bar:SetHidden(false)
    bar:SetMinMax(0, 1)
    bar:SetValue(fraction)
    bar:SetColor(unpack(color))
end

local function HideBar()
    bar:SetHidden(true)
end

---------------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------------

local function PlayAlertSound()
    if sv.soundEnabled and not ShouldSuppress() then
        local sound = SOUND_MAP[sv.alertSound] or SOUNDS.CHAMPION_POINTS_COMMITTED
        PlaySound(sound)
    end
end

---------------------------------------------------------------------------
-- Update loop (runs at 100 ms while tracking)
---------------------------------------------------------------------------

local function StopUpdateLoop()
    EVENT_MANAGER:UnregisterForUpdate(ADDON_NAME .. "_Update")
end

local function OnUpdate()
    local now = GetFrameTimeSeconds()

    -- Phase 1: buff is still active
    if state.buffActive then
        local remaining = state.buffEndTime - now
        if remaining > 0 then
            local cdRemaining = state.cooldownEndTime - now
            local activeColor = COLOR_ACTIVE()
            if cdRemaining > 0 then
                UpdateDisplay(string.format("RO ACTIVE: %.1fs | CD: %.1fs", remaining, cdRemaining), activeColor)
            else
                UpdateDisplay(string.format("RO ACTIVE: %.1fs", remaining), activeColor)
            end
            UpdateBar(remaining / state.buffDuration, activeColor)
            control:SetAlpha(1.0)
            return
        else
            state.buffActive = false
        end
    end

    -- Phase 2: cooldown ticking
    if state.cooldownEndTime > 0 then
        local remaining = state.cooldownEndTime - now
        if remaining > 0 then
            -- Fire alert once when crossing threshold
            if remaining <= sv.alertThreshold and not state.alertFired then
                state.alertFired = true
                PlayAlertSound()
            end
            local inAlert = remaining <= sv.alertThreshold
            local color = inAlert and COLOR_ALERT() or COLOR_COOLDOWN()
            UpdateDisplay(string.format("RO CD: %.1fs", remaining), color)
            -- Cooldown bar drains from the post-buff portion only
            local cdOnly = state.cooldownDuration - state.buffDuration
            if cdOnly > 0 then
                UpdateBar(remaining / cdOnly, color)
            end
            -- Pulse the control alpha during alert phase
            if inAlert then
                control:SetAlpha(GetPulseAlpha())
            else
                control:SetAlpha(1.0)
            end
            return
        end

        -- Cooldown just expired
        state.cooldownEndTime = 0
        if not state.readyShown then
            state.readyShown = true
            UpdateDisplay("RO: READY!", COLOR_READY())
            HideBar()
            PlayAlertSound()
            zo_callLater(function()
                if state.cooldownEndTime == 0 and not state.buffActive then
                    HideDisplay()
                end
            end, 5000)
        end
        StopUpdateLoop()
    end
end

local function StartUpdateLoop()
    EVENT_MANAGER:UnregisterForUpdate(ADDON_NAME .. "_Update")
    EVENT_MANAGER:RegisterForUpdate(ADDON_NAME .. "_Update", 100, OnUpdate)
end

---------------------------------------------------------------------------
-- Buff tracking
---------------------------------------------------------------------------

local function BeginTracking(beginTime, endTime)
    local now = GetFrameTimeSeconds()
    -- Cap buff duration to RO's max (12s) to filter out non-RO Major Slayer
    local buffDuration = endTime - beginTime
    if buffDuration > RO_MAX_BUFF_DURATION then
        endTime = beginTime + RO_MAX_BUFF_DURATION
    end
    state.buffActive       = true
    state.buffEndTime      = endTime
    state.buffDuration     = endTime - beginTime
    state.cooldownEndTime  = beginTime + RO_COOLDOWN_DURATION
    state.cooldownDuration = RO_COOLDOWN_DURATION
    state.alertFired       = false
    state.readyShown       = false
    StartUpdateLoop()
end

local function OnEffectChanged(_, changeType, _, effectName, unitTag,
        beginTime, endTime, _, _, _, _, _, _, _, _, _, sourceType)

    if unitTag ~= "player" then return end
    if effectName ~= RO_BUFF_NAME then return end
    if not isWearingRO then return end

    if changeType == EFFECT_RESULT_GAINED or changeType == EFFECT_RESULT_UPDATED then
        BeginTracking(beginTime, endTime)
    elseif changeType == EFFECT_RESULT_FADED then
        state.buffActive = false
        -- cooldownEndTime was set on GAINED; keep the update loop running
    end
end

---------------------------------------------------------------------------
-- Scan for existing buffs (in case addon loads mid-combat)
---------------------------------------------------------------------------

local function ScanExistingBuffs()
    if not isWearingRO then return end
    local numBuffs = GetNumBuffs("player")
    for i = 1, numBuffs do
        local buffName, timeStarted, timeEnding, _, _, _,
              _, _, _, _, _, _ = GetUnitBuffInfo("player", i)
        if buffName == RO_BUFF_NAME then
            BeginTracking(timeStarted, timeEnding)
            return
        end
    end
end

---------------------------------------------------------------------------
-- Position save on drag stop
---------------------------------------------------------------------------

local function OnMoveStop()
    if not sv.locked then
        local _, point, _, relPoint, offsetX, offsetY = control:GetAnchor(0)
        sv.posX = offsetX
        sv.posY = offsetY
    end
end

---------------------------------------------------------------------------
-- Test mode
---------------------------------------------------------------------------

local TEST_BUFF_DURATION = 4   -- seconds of simulated buff
local TEST_CD_DURATION   = 8   -- seconds of simulated total cooldown

local function RunTestMode()
    if isTestMode then
        d("|cFFFF00[RojoAlert]|r Test already running.")
        return
    end
    isTestMode = true
    d("|cFFFF00[RojoAlert]|r Test mode started - simulating a full proc cycle.")

    local now = GetFrameTimeSeconds()
    state.buffActive       = true
    state.buffEndTime      = now + TEST_BUFF_DURATION
    state.buffDuration     = TEST_BUFF_DURATION
    state.cooldownEndTime  = now + TEST_CD_DURATION
    state.cooldownDuration = TEST_CD_DURATION
    state.alertFired       = false
    state.readyShown       = false
    StartUpdateLoop()

    -- End test mode after cycle completes + ready display time
    zo_callLater(function()
        isTestMode = false
        d("|cFFFF00[RojoAlert]|r Test mode finished.")
    end, (TEST_CD_DURATION + 6) * 1000)
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function OnSlashCommand(args)
    local cmd = string.lower(args or "")
    if cmd == "unlock" then
        sv.locked = false
        SetMovable(true)
        d("|cFFFF00[RojoAlert]|r Indicator unlocked. Drag to reposition, then type |c00FFFF/ra lock|r.")
    elseif cmd == "lock" then
        sv.locked = true
        SetMovable(false)
        d("|cFFFF00[RojoAlert]|r Indicator locked.")
    elseif cmd == "test" then
        RunTestMode()
    else
        d("|cFFFF00[RojoAlert]|r Commands:")
        d("  /ra unlock  - Unlock indicator for dragging")
        d("  /ra lock    - Lock indicator in place")
        d("  /ra test    - Simulate a proc cycle for preview")
        d("  Settings available in: Settings > Addons > RojoAlert")
    end
end

---------------------------------------------------------------------------
-- LibAddonMenu settings
---------------------------------------------------------------------------

local function BuildSettingsMenu()
    local LAM = LibAddonMenu2
    if not LAM then return end

    local panelData = {
        type = "panel",
        name = "RojoAlert",
        displayName = "|cFF6600Rojo|cFFFFFFAlert|r",
        author = "Chris Roberts",
        version = "1.0.0",
        registerForDefaults = true,
    }

    local optionsTable = {
        {
            type = "checkbox",
            name = "Sound Alert",
            tooltip = "Play a sound when the cooldown is about to expire.",
            getFunc = function() return sv.soundEnabled end,
            setFunc = function(value) sv.soundEnabled = value end,
            default = defaults.soundEnabled,
        },
        {
            type = "dropdown",
            name = "Alert Sound",
            tooltip = "Choose which sound to play for alerts.",
            choices = SOUND_CHOICES,
            getFunc = function() return sv.alertSound end,
            setFunc = function(value)
                sv.alertSound = value
                -- Preview the sound on selection
                local sound = SOUND_MAP[value]
                if sound then PlaySound(sound) end
            end,
            default = defaults.alertSound,
            disabled = function() return not sv.soundEnabled end,
        },
        {
            type = "checkbox",
            name = "Visual Alert",
            tooltip = "Show the on-screen countdown indicator.",
            getFunc = function() return sv.visualEnabled end,
            setFunc = function(value)
                sv.visualEnabled = value
                if not value then HideDisplay() end
            end,
            default = defaults.visualEnabled,
        },
        {
            type = "checkbox",
            name = "Show Progress Bar",
            tooltip = "Show a colored progress bar beneath the text that drains as the timer counts down.",
            getFunc = function() return sv.showProgressBar end,
            setFunc = function(value) sv.showProgressBar = value end,
            default = defaults.showProgressBar,
        },
        {
            type = "checkbox",
            name = "Hide When Solo",
            tooltip = "Hide the indicator when you are not in a group (RO is a group set).",
            getFunc = function() return sv.hideWhenSolo end,
            setFunc = function(value)
                sv.hideWhenSolo = value
                if value and ShouldSuppress() then HideDisplay() end
            end,
            default = defaults.hideWhenSolo,
        },
        {
            type = "checkbox",
            name = "Combat Only",
            tooltip = "Only show the indicator while in combat.",
            getFunc = function() return sv.combatOnly end,
            setFunc = function(value)
                sv.combatOnly = value
                if value and ShouldSuppress() then HideDisplay() end
            end,
            default = defaults.combatOnly,
        },
        {
            type = "slider",
            name = "Alert Threshold (seconds)",
            tooltip = "How many seconds before cooldown expiry to trigger the alert.",
            min = 1,
            max = 10,
            step = 1,
            getFunc = function() return sv.alertThreshold end,
            setFunc = function(value) sv.alertThreshold = value end,
            default = defaults.alertThreshold,
        },
        {
            type = "slider",
            name = "Display Scale",
            tooltip = "Scale of the on-screen indicator.",
            min = 50,
            max = 200,
            step = 10,
            getFunc = function() return sv.scale * 100 end,
            setFunc = function(value)
                sv.scale = value / 100
                ApplyScale()
            end,
            default = defaults.scale * 100,
        },
        {
            type = "header",
            name = "Colors",
        },
        {
            type = "colorpicker",
            name = "Active Color",
            tooltip = "Color of the indicator while the buff is active.",
            getFunc = function() return unpack(sv.colorActive) end,
            setFunc = function(r, g, b, a) sv.colorActive = {r, g, b, a} end,
            default = ZO_ColorDef:New(unpack(defaults.colorActive)),
        },
        {
            type = "colorpicker",
            name = "Cooldown Color",
            tooltip = "Color of the indicator during cooldown.",
            getFunc = function() return unpack(sv.colorCooldown) end,
            setFunc = function(r, g, b, a) sv.colorCooldown = {r, g, b, a} end,
            default = ZO_ColorDef:New(unpack(defaults.colorCooldown)),
        },
        {
            type = "colorpicker",
            name = "Alert Color",
            tooltip = "Color of the indicator when cooldown is near expiry.",
            getFunc = function() return unpack(sv.colorAlert) end,
            setFunc = function(r, g, b, a) sv.colorAlert = {r, g, b, a} end,
            default = ZO_ColorDef:New(unpack(defaults.colorAlert)),
        },
        {
            type = "colorpicker",
            name = "Ready Color",
            tooltip = "Color of the indicator when cooldown has expired and set is ready.",
            getFunc = function() return unpack(sv.colorReady) end,
            setFunc = function(r, g, b, a) sv.colorReady = {r, g, b, a} end,
            default = ZO_ColorDef:New(unpack(defaults.colorReady)),
        },
        {
            type = "header",
            name = "Position",
        },
        {
            type = "checkbox",
            name = "Lock Position",
            tooltip = "When unlocked, you can drag the indicator to reposition it.",
            getFunc = function() return sv.locked end,
            setFunc = function(value)
                sv.locked = value
                SetMovable(not value)
            end,
            default = defaults.locked,
        },
        {
            type = "button",
            name = "Reset Position",
            tooltip = "Move the indicator back to the default position.",
            func = function()
                sv.posX = defaults.posX
                sv.posY = defaults.posY
                ApplyPosition()
            end,
        },
    }

    LAM:RegisterAddonPanel(ADDON_NAME .. "Options", panelData)
    LAM:RegisterOptionControls(ADDON_NAME .. "Options", optionsTable)
end

---------------------------------------------------------------------------
-- Initialization
---------------------------------------------------------------------------

local function OnAddonLoaded(_, addonName)
    if addonName ~= ADDON_NAME then return end
    EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)

    -- Saved variables
    sv = ZO_SavedVars:NewAccountWide("RojoAlertSavedVars", 1, nil, defaults)

    -- UI references
    control = RojoAlertIndicator
    label   = RojoAlertIndicatorLabel
    bg      = RojoAlertIndicatorBG
    bar     = RojoAlertIndicatorBar

    -- First-run welcome message
    if sv.firstRun then
        sv.firstRun = false
        zo_callLater(function()
            d("|cFF6600Rojo|cFFFFFFAlert|r installed! Use |c00FFFF/ra test|r to preview the indicator, |c00FFFF/ra unlock|r to reposition it.")
            d("|cFF6600Rojo|cFFFFFFAlert|r Settings available in: Settings > Addons > RojoAlert")
        end, 3000)
    end

    -- Apply saved settings
    ApplyPosition()
    ApplyScale()
    SetMovable(not sv.locked)
    control:SetHandler("OnMoveStop", OnMoveStop)

    -- Register events
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_EFFECT_CHANGED, OnEffectChanged)
    EVENT_MANAGER:AddFilterForEvent(ADDON_NAME, EVENT_EFFECT_CHANGED,
        REGISTER_FILTER_UNIT_TAG, "player")

    -- Track combat state
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "_Combat", EVENT_PLAYER_COMBAT_STATE,
        function(_, inCombat)
            isInCombat = inCombat
            if not inCombat and ShouldSuppress() then HideDisplay() end
        end)

    -- Track group join/leave
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "_Group", EVENT_GROUP_MEMBER_JOINED,
        function() CheckInGroup() end)
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "_GroupLeft", EVENT_GROUP_MEMBER_LEFT,
        function()
            CheckInGroup()
            if ShouldSuppress() then HideDisplay() end
        end)

    -- Re-check set when equipment changes
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "_Equip", EVENT_INVENTORY_SINGLE_SLOT_UPDATE,
        function(_, bagId)
            if bagId == BAG_WORN then
                CheckWearingRO()
            end
        end)

    -- Check set and scan buffs after player loads
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "_Activate", EVENT_PLAYER_ACTIVATED,
        function()
            EVENT_MANAGER:UnregisterForEvent(ADDON_NAME .. "_Activate", EVENT_PLAYER_ACTIVATED)
            CheckWearingRO()
            CheckInGroup()
            ScanExistingBuffs()
        end)

    -- Slash command
    SLASH_COMMANDS["/ra"] = OnSlashCommand

    -- Settings menu
    BuildSettingsMenu()
end

EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, OnAddonLoaded)
