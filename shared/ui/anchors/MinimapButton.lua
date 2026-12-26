-- The button on the minimap's edge: a click opens the settings window, a drag slides it round the minimap. It stands on
-- a rogue only, as every other frame does. Settings hide it.
local _, ns = ...
local Store = ns.platform.Store

local MinimapButton = {}
ns.ui.anchors.MinimapButton = MinimapButton

-- The sizes the game's own round minimap buttons have, and how far past the map's edge the centre stands.
local SIZE, ICON, BACK, RING, OUT = 31, 18, 24, 50, 5
local button

local function place()
    local angle = math.rad(Store.Get("minimap").angle)
    local radius = Minimap:GetWidth() / 2 + OUT
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Follows the mouse: the button stands where the line from the map's centre to the cursor crosses the edge.
local function follow()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    Store.Get("minimap").angle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
    place()
end

local function stop(self) self:SetScript("OnUpdate", nil) end

local function create()
    button = CreateFrame("Button", nil, Minimap)
    button:SetSize(SIZE, SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    back:SetSize(BACK, BACK)
    back:SetPoint("CENTER")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Ability_Stealth")
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetSize(ICON, ICON)
    icon:SetPoint("CENTER")
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(RING, RING)
    ring:SetPoint("TOPLEFT")
    button:SetScript("OnClick", function() EventRegistry:TriggerEvent("UltimateRogueUI.OpenSettings") end)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", follow)
    end)
    button:SetScript("OnDragStop", stop)
    button:SetScript("OnHide", stop)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Ultimate Rogue UI")
        GameTooltip:AddLine("Click: settings", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function refresh()
    if not ns.platform.Running() then return end
    local shown = Store.Get("minimap").shown
    if shown and not button then create() end
    if not button then return end
    place()
    button:SetShown(shown)
end

ns.platform.Events.Listen({ PLAYER_LOGIN = refresh })

function MinimapButton.IsShown() return Store.Get("minimap").shown end

function MinimapButton.SetShown(shown)
    Store.Get("minimap").shown = shown == true
    refresh()
end

function MinimapButton.Reset()
    Store.Reset("minimap")
    refresh()
end
