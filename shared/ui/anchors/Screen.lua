-- Screen anchor: puts a frame at the point saved in its layout and, while unlocked, lets the player drag it and saves where it lands.
local _, ns = ...
ns.ui.anchors = ns.ui.anchors or {}

local Store = ns.platform.Store

local anchored = setmetatable({}, { __mode = "k" })

-- The client forbids moving frames in combat.
local function startMoving(frame)
    if not InCombatLockdown() then frame:StartMoving() end
end

-- layout.point holds SetPoint arguments with the relative frame by name, such as { "CENTER", "UIParent", "CENTER", 0, -180 }.
function ns.ui.anchors.Screen(frame, layout)
    frame:ClearAllPoints()
    frame:SetPoint(unpack(layout.point))
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", startMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        layout.point = { point, "UIParent", relativePoint, x, y }
    end)
    frame:EnableMouse(not Store.Get("locked"))
    anchored[frame] = true
end

function ns.ui.anchors.SetLocked(locked)
    Store.Set("locked", locked)
    for frame in pairs(anchored) do frame:EnableMouse(not locked) end
end
