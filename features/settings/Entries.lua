-- RogueUI in the game's own menus: a page under Options → AddOns and a line in the minimap's addon compartment.
-- Both open the settings window through the EventRegistry event the window listens to. Also the settings window's
-- control for offset options, which the window takes through the event "RogueUI.SettingsKind".
local _, ns = ...
local platform = ns.platform

local function open()
    EventRegistry:TriggerEvent("RogueUI.OpenSettings")
end

local page = CreateFrame("Frame")
local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
title:SetPoint("TOPLEFT", 10, -15)
title:SetText("RogueUI")
local about = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)
about:SetPoint("RIGHT", -20, 0)
about:SetJustifyH("LEFT")
about:SetText("An interface for the rogue. All RogueUI settings are in a window of their own: the theme, the frame lock and the options of every module. The /rui command opens it too.")
local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
button:SetSize(240, 26)
button:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
button:SetText("Open RogueUI Settings")
button:SetScript("OnClick", open)

local category = Settings.RegisterCanvasLayoutCategory(page, "RogueUI")
Settings.RegisterAddOnCategory(category)

-- RegisterAddon takes a callback, so the compartment needs no global function named in the TOC.
if AddonCompartmentFrame then
    AddonCompartmentFrame:RegisterAddon({
        text = "RogueUI",
        icon = "Interface\\Icons\\Ability_Stealth",
        func = open,
    })
end

-- An offset option's row: its caption, four arrows that move the value a pixel a click, ten with Shift, the value as
-- "x, y", and a button that puts it back to 0, 0. The value stays within the option's min and max. The caption and the
-- controls sit in the window's two columns.
local LABEL_X, CONTROL_X = 30, 214
local ARROW = 22
local STEP, SHIFT_STEP = 1, 10
local HINT = "One pixel a click, ten with Shift."
-- Each arrow: the game's page arrow it draws, turned to point its way, and the way it moves the value.
local ARROWS = {
    { texture = "PrevPage", rotation = 0, x = -1, y = 0 },
    { texture = "NextPage", rotation = 0, x = 1, y = 0 },
    { texture = "NextPage", rotation = math.pi / 2, x = 0, y = 1 },
    { texture = "NextPage", rotation = -math.pi / 2, x = 0, y = -1 },
}

local function showHint(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(HINT, 1, 1, 1)
    GameTooltip:Show()
end

local function hideHint()
    GameTooltip:Hide()
end

local function within(option, n)
    return math.max(option.min, math.min(option.max, n))
end

local function buildOffset(row, feature, option)
    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", LABEL_X, 0)
    label:SetWidth(CONTROL_X - LABEL_X - 10)
    label:SetJustifyH("LEFT")
    label:SetText(option.label)
    local value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    value:SetPoint("LEFT", CONTROL_X + #ARROWS * ARROW + 6, 0)
    value:SetWidth(60)
    value:SetJustifyH("CENTER")
    local function refresh()
        local offset = feature.db[option.key]
        value:SetText(("%g, %g"):format(offset.x, offset.y))
    end
    local function set(x, y)
        platform.SetOption(feature.id, option.key, { x = within(option, x), y = within(option, y) })
        refresh()
    end
    for i, arrow in ipairs(ARROWS) do
        local button = CreateFrame("Button", nil, row)
        button:SetSize(ARROW, ARROW)
        button:SetPoint("LEFT", CONTROL_X + (i - 1) * ARROW, 0)
        local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. arrow.texture
        button:SetNormalTexture(path .. "-Up")
        button:SetPushedTexture(path .. "-Down")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:GetNormalTexture():SetRotation(arrow.rotation)
        button:GetPushedTexture():SetRotation(arrow.rotation)
        button:SetScript("OnClick", function()
            local step = IsShiftKeyDown() and SHIFT_STEP or STEP
            local offset = feature.db[option.key]
            set(offset.x + arrow.x * step, offset.y + arrow.y * step)
        end)
        button:SetScript("OnEnter", showHint)
        button:SetScript("OnLeave", hideHint)
    end
    local zero = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    zero:SetSize(28, 22)
    zero:SetPoint("LEFT", value, "RIGHT", 4, 0)
    zero:SetText("0")
    zero:SetScript("OnClick", function() set(0, 0) end)
    return refresh
end

EventRegistry:TriggerEvent("RogueUI.SettingsKind", "offset", buildOffset)
