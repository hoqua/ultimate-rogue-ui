-- Bags anchor: puts a frame on top of the backpack button of the bag bar. As the button's child the frame moves,
-- scales and hides with the bag bar.
local _, ns = ...

local Gate = ns.platform.Gate

function ns.ui.anchors.Bags(frame)
    ns.ui.anchors.Unpin(frame)
    Gate.When("protected", function()
        frame:SetParent(MainMenuBarBackpackButton)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", MainMenuBarBackpackButton, "TOP", 0, 4)
    end)
end
