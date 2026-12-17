-- Blizzard theme: the client's bar texture and power colors inside a tooltip border.
local _, ns = ...

ns.ui.Theme.themes.blizzard = {
    Bar = function(bar)
        local color = PowerBarColor[bar.kind:upper()]
        bar.status:ClearAllPoints()
        bar.status:SetPoint("TOPLEFT", 3, -3)
        bar.status:SetPoint("BOTTOMRIGHT", -3, 3)
        bar.status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar.status:SetStatusBarColor(color.r, color.g, color.b)
        bar.background:SetColorTexture(0, 0, 0, 0.5)
        bar.border:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
        bar.border:SetBackdropBorderColor(1, 1, 1, 1)
    end,
}
