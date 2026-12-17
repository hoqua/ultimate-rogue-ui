-- Portrait anchor: lays a frame over the target frame's portrait, at the portrait's size, so it shows only with a target.
local _, ns = ...

local Gate = ns.platform.Gate

-- Returns false when the client's target frame is missing, as with a unit frame addon that replaces it.
function ns.ui.anchors.Portrait(frame)
    local container = TargetFrame and TargetFrame.TargetFrameContainer
    local portrait = container and container.Portrait
    if not portrait then return false end
    ns.ui.anchors.Unpin(frame)
    Gate.When("protected", function()
        frame:SetParent(TargetFrame)
        frame:SetFrameLevel(container:GetFrameLevel() + 5)
        frame:ClearAllPoints()
        frame:SetAllPoints(portrait)
    end)
    return true
end
