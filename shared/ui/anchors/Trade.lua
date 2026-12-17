-- Trade anchor: puts a frame beside the recipient's seventh trade slot, the one for items not traded, such as a
-- lockbox to pick. As the trade window's child the frame shows only while the window is open.
local _, ns = ...

local Gate = ns.platform.Gate

function ns.ui.anchors.Trade(frame)
    ns.ui.anchors.Unpin(frame)
    Gate.When("protected", function()
        frame:SetParent(TradeFrame)
        frame:ClearAllPoints()
        frame:SetPoint("LEFT", TradeRecipientItem7, "RIGHT", 4, 0)
    end)
end
