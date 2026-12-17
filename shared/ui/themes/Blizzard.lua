-- Blizzard theme: the client's bar texture, power colors, tooltip borders, cooldown swipes and number fonts.
local _, ns = ...

local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local COMBO = { 1, 0.3, 0.1 }
local GOLD = { 1, 0.82, 0 }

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

-- Bar kinds that are not a power type, in PowerBarColor's shape.
local COLORS = {
    combo = { r = 1, g = 0.2, b = 0.2 },
    duration = { r = 1, g = 0.82, b = 0 },
}

ns.ui.Theme.themes.blizzard = {
    Bar = function(bar)
        local color = PowerBarColor[bar.kind:upper()] or COLORS[bar.kind]
        inset(bar.status, bar, 3)
        bar.status:SetStatusBarTexture(BAR)
        bar.status:SetStatusBarColor(color.r, color.g, color.b)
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
            pip:SetStatusBarColor(unpack(COMBO))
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
            button.bar:SetStatusBarColor(unpack(GOLD))
            button.barBackground:SetColorTexture(0, 0, 0, 0.6)
        end
    end,

    Label = function(label)
        font(label.text, label.size == "big" and "GameFontNormalLarge" or "GameFontHighlight")
        label.palette = { normal = { 1, 1, 1 }, good = { 0.1, 1, 0.1 }, warn = { 1, 0.82, 0 }, bad = { 1, 0.1, 0.1 } }
        label:SetTone(label.tone)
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
}
