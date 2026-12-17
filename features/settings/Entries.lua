-- RogueUI in the game's own menus: a page under Options → AddOns and a line in the minimap's addon compartment.
-- Both open the settings window through the EventRegistry event the window listens to.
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
