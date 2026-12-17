-- Blizzard theme: the client's bar texture, power colors, tooltip borders, cooldown swipes and number fonts.
local _, ns = ...

local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local ENERGY = PowerBarColor.ENERGY
-- One color per kind in Theme.lua: energy is the client's own power color.
local COLORS = {
    energy = { ENERGY.r, ENERGY.g, ENERGY.b },
    combo = { 1, 0.3, 0.1 },
    duration = { 1, 0.82, 0 },
}
local TONES = {
    normal = { 1, 1, 1 },
    good = { 0.1, 1, 0.1 },
    warn = { 1, 0.82, 0 },
    bad = { 1, 0.1, 0.1 },
}

-- Timer kinds: one color per timer in the timer list, saturated as the client's own bars.
local TIMERS = {
    sliceAndDice = { 1, 0.78, 0.1 },
    rupture = { 0.85, 0.12, 0.12 },
    garrote = { 0.8, 0.3, 0.45 },
    exposeArmor = { 0.62, 0.4, 0.95 },
    adrenalineRush = { 1, 0.5, 0.12 },
    bladeFlurry = { 0.25, 0.8, 0.85 },
    sap = { 0.35, 0.6, 1 },
}
for kind, color in pairs(TIMERS) do COLORS[kind] = color end

local function tooltipBorder(frame, outset, edgeSize)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", -outset, outset)
    frame:SetPoint("BOTTOMRIGHT", outset, -outset)
    frame:SetBackdrop({ edgeFile = BORDER, edgeSize = edgeSize })
    frame:SetBackdropBorderColor(1, 1, 1, 1)
end

-- Other themes set fonts and colors outright; a font object alone would keep their color.
local function font(text, object)
    text:SetFontObject(object)
    text:SetTextColor(1, 1, 1)
end

local function inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

local function iconButton(button, big)
    inset(button.icon, button, 0)
    button.icon:SetTexCoord(0, 1, 0, 1)
    button.cooldown:SetAllPoints(button)
    button.cooldown:SetDrawSwipe(true)
    button.cooldown:SetDrawEdge(true)
    button.cooldown:SetHideCountdownNumbers(true)
    tooltipBorder(button.border, 3, 12)
    font(button.count, big and "NumberFontNormalLarge" or "NumberFontNormal")
    button.count:ClearAllPoints()
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
end

-- A timer row as the client's own tracked-buff bar (CooldownViewerBuffBarItemTemplate in Blizzard_CooldownViewer),
-- fitted to the row: the icon in its frame, the bar art with its shadowed backdrop, small number fonts.
local function timerBar(row)
    local h = row.size
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.icon:SetSize(h, h)
    row.icon:SetTexCoord(0, 1, 0, 1)
    ns.ui.Theme.Extra(row, "iconFrame", function()
        local frame = row:CreateTexture(nil, "OVERLAY")
        frame:SetAtlas("UI-HUD-CoolDownManager-IconOverlay")
        frame:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -4, 4)
        frame:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 4, -4)
        return frame
    end)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 3, -3)
    row.bar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -3, -3)
    row.bar:SetHeight(h - 6)
    row.bar:SetStatusBarTexture("UI-HUD-CoolDownManager-Bar")
    row.bar:SetStatusBarColor(unpack(COLORS[row.kind]))
    row.back:ClearAllPoints()
    row.back:SetPoint("TOPLEFT", row.bar, "TOPLEFT", -2, 2)
    row.back:SetPoint("BOTTOMRIGHT", row.bar, "BOTTOMRIGHT", 3, -6)
    row.back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
    font(row.name, "NumberFontNormalSmall")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.bar, "LEFT", 5, 0)
    row.name:SetPoint("RIGHT", row.bar, "RIGHT", -38, 0)
    font(row.time, "NumberFontNormalSmall")
    row.time:ClearAllPoints()
    row.time:SetPoint("RIGHT", row.bar, "RIGHT", -5, 0)
end

ns.ui.Theme.Register("blizzard", {
    colors = COLORS,
    tones = TONES,

    Bar = function(bar)
        inset(bar.status, bar, 3)
        bar.status:SetStatusBarTexture(BAR)
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(0, 0, 0, 0.5)
        tooltipBorder(bar.border, 0, 12)
        if bar.text then font(bar.text, "GameFontHighlightSmall") end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(1, 1, 1, 0.8)
            mark:SetWidth(1)
        end
    end,

    Pips = function(pips)
        pips.spacing = 3
        for _, pip in ipairs(pips.pips) do
            pip:SetStatusBarTexture(BAR)
            pip:SetStatusBarColor(unpack(COLORS.combo))
            pip.background:SetColorTexture(0, 0, 0, 0.5)
            tooltipBorder(pip.border, 2, 8)
        end
    end,

    AuraIcon = function(icon)
        local big = icon.size == "big"
        for _, button in ipairs(icon.buttons) do
            iconButton(button, big)
            font(button.text, big and "GameFontHighlight" or "GameFontHighlightSmall")
            button.text:ClearAllPoints()
            button.text:SetPoint("TOP", button, "BOTTOM", 0, -8)
            button.bar:ClearAllPoints()
            button.bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -3)
            button.bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -3)
            button.bar:SetHeight(big and 5 or 4)
            button.bar:SetStatusBarTexture(BAR)
            button.bar:SetStatusBarColor(unpack(COLORS.duration))
            button.barBackground:SetColorTexture(0, 0, 0, 0.6)
        end
    end,

    Label = function(label)
        font(label.text, label.size == "big" and "GameFontNormalLarge" or "GameFontHighlight")
    end,

    Indicator = function(indicator)
        inset(indicator.icon, indicator, 0)
        indicator.icon:SetTexCoord(0, 1, 0, 1)
        tooltipBorder(indicator.border, 3, 12)
    end,

    ActionButton = function(button)
        iconButton(button, false)
        button.highlight:SetAllPoints()
        button.highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        button.highlight:SetBlendMode("ADD")
    end,

    TimerBar = timerBar,
})
