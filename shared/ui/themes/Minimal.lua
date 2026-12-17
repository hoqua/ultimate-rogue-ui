-- Minimal theme: a flat fill on a dark background with a 1px black border.
local _, ns = ...

local COLORS = {
    energy = { 0.95, 0.8, 0.25 },
}

ns.ui.Theme.themes.minimal = {
    Bar = function(bar)
        bar.status:ClearAllPoints()
        bar.status:SetPoint("TOPLEFT", 1, -1)
        bar.status:SetPoint("BOTTOMRIGHT", -1, 1)
        bar.status:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(0.08, 0.08, 0.08, 0.9)
        bar.border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        bar.border:SetBackdropBorderColor(0, 0, 0, 1)
    end,
}
