-- Screen anchor: puts a frame on UIParent at the point saved in its layout. While unlocked, every frame on the
-- screen shows an overlay with its feature's title; dragging the overlay moves the frame and saves where it lands.
-- The frame's own mouse handling stays untouched, so secure buttons keep their clicks.
local _, ns = ...
ns.ui.anchors = ns.ui.anchors or {}

local Store, Gate = ns.platform.Store, ns.platform.Gate

local overlays = setmetatable({}, { __mode = "k" })

-- The client forbids moving protected frames in combat; a drag started then does nothing.
local function newOverlay(frame)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints()
    overlay:SetFrameStrata("DIALOG")
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    local fill = overlay:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.1, 0.55, 1, 0.4)
    overlay.title = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    overlay.title:SetPoint("CENTER")
    overlay:SetScript("OnDragStart", function()
        if Gate.Allows("protected") then frame:StartMoving() end
    end)
    overlay:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = frame:GetPoint(1)
        overlay.layout.point = { point, "UIParent", relativePoint, x, y }
    end)
    return overlay
end

-- layout.point holds SetPoint arguments with the relative frame by name, such as { "CENTER", "UIParent", "CENTER", 0, -180 }.
-- title names the frame on its overlay, usually the feature's title.
function ns.ui.anchors.Screen(frame, layout, title)
    local overlay = overlays[frame] or newOverlay(frame)
    overlays[frame] = overlay
    overlay.layout = layout
    overlay.pinned = true
    overlay.title:SetText(title)
    overlay:SetShown(not Store.Get("locked"))
    Gate.When("protected", function()
        frame:SetParent(UIParent)
        frame:ClearAllPoints()
        frame:SetPoint(unpack(layout.point))
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
    end)
end

-- Takes a frame off the screen anchor, so it shows no overlay. Every other anchor calls it before placing a frame.
function ns.ui.anchors.Unpin(frame)
    local overlay = overlays[frame]
    if overlay then
        overlay.pinned = false
        overlay:Hide()
    end
end

function ns.ui.anchors.IsLocked()
    return Store.Get("locked")
end

function ns.ui.anchors.SetLocked(locked)
    Store.Set("locked", locked)
    for _, overlay in pairs(overlays) do overlay:SetShown(overlay.pinned and not locked) end
end
