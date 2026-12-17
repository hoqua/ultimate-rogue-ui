-- Minimal theme: flat fills on dark backgrounds, 1px black borders, cropped icons and no swipes.
local _, ns = ...

local FLAT = "Interface\\Buttons\\WHITE8X8"
local EDGE = { edgeFile = FLAT, edgeSize = 1 }
local COLORS = {
    energy = { 0.95, 0.8, 0.25 },
    combo = { 0.9, 0.25, 0.2 },
    duration = { 0.85, 0.85, 0.85 },
}
local TONES = {
    normal = { 1, 1, 1 },
    good = { 0.45, 0.9, 0.45 },
    warn = { 0.95, 0.8, 0.25 },
    bad = { 0.95, 0.35, 0.3 },
}

-- Timer kinds: one muted color per timer in the timer list.
local TIMERS = {
    sliceAndDice = { 0.9, 0.75, 0.3 },
    rupture = { 0.8, 0.3, 0.28 },
    garrote = { 0.75, 0.4, 0.5 },
    exposeArmor = { 0.6, 0.5, 0.85 },
    adrenalineRush = { 0.9, 0.55, 0.3 },
    bladeFlurry = { 0.4, 0.75, 0.78 },
    sap = { 0.5, 0.65, 0.9 },
}
for kind, color in pairs(TIMERS) do COLORS[kind] = color end

local function font(text, size)
    text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    text:SetTextColor(1, 1, 1)
end

local function blackEdge(frame)
    frame:ClearAllPoints()
    frame:SetAllPoints()
    frame:SetBackdrop(EDGE)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

local function inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

local function iconButton(button, big)
    inset(button.icon, button, 1)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.cooldown:SetAllPoints(button.icon)
    button.cooldown:SetDrawSwipe(false)
    button.cooldown:SetDrawEdge(false)
    button.cooldown:SetHideCountdownNumbers(true)
    blackEdge(button.border)
    font(button.count, big and 14 or 10)
    button.count:ClearAllPoints()
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 2)
end

-- A timer row without a frame: the cropped icon, name and time on one line, and a 3px bar under the text.
local function timerBar(row)
    local h = row.size
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.icon:SetSize(h, h)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 4, 1)
    row.bar:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, 1 - h)
    row.bar:SetHeight(3)
    row.bar:SetStatusBarTexture(FLAT)
    row.bar:SetStatusBarColor(unpack(COLORS[row.kind]))
    row.back:ClearAllPoints()
    row.back:SetAllPoints(row.bar)
    row.back:SetColorTexture(0, 0, 0, 0.5)
    font(row.name, 11)
    row.name:ClearAllPoints()
    row.name:SetPoint("BOTTOMLEFT", row.bar, "TOPLEFT", 0, 3)
    row.name:SetPoint("BOTTOMRIGHT", row.bar, "TOPRIGHT", -36, 3)
    font(row.time, 11)
    row.time:ClearAllPoints()
    row.time:SetPoint("BOTTOMRIGHT", row.bar, "TOPRIGHT", 0, 3)
end

ns.ui.Theme.Register("minimal", {
    colors = COLORS,
    tones = TONES,

    Bar = function(bar)
        inset(bar.status, bar, 1)
        bar.status:SetStatusBarTexture(FLAT)
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(0.08, 0.08, 0.08, 0.9)
        blackEdge(bar.border)
        if bar.text then font(bar.text, 10) end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(0, 0, 0, 0.9)
            mark:SetWidth(1)
        end
    end,

    Pips = function(pips)
        pips.spacing = 2
        for _, pip in ipairs(pips.pips) do
            pip:SetStatusBarTexture(FLAT)
            pip:SetStatusBarColor(unpack(COLORS.combo))
            pip.background:SetColorTexture(0.08, 0.08, 0.08, 0.9)
            blackEdge(pip.border)
        end
    end,

    AuraIcon = function(icon)
        local big = icon.size == "big"
        for _, button in ipairs(icon.buttons) do
            iconButton(button, big)
            font(button.text, big and 16 or 11)
            button.text:ClearAllPoints()
            button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
            button.bar:ClearAllPoints()
            button.bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
            button.bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            button.bar:SetHeight(big and 4 or 3)
            button.bar:SetStatusBarTexture(FLAT)
            button.bar:SetStatusBarColor(unpack(COLORS.duration))
            button.barBackground:SetColorTexture(0, 0, 0, 0.7)
        end
    end,

    Label = function(label)
        font(label.text, label.size == "big" and 16 or 11)
    end,

    Indicator = function(indicator)
        inset(indicator.icon, indicator, 1)
        indicator.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        blackEdge(indicator.border)
    end,

    ActionButton = function(button)
        iconButton(button, false)
        button.highlight:SetAllPoints(button.icon)
        button.highlight:SetColorTexture(1, 1, 1, 0.15)
        button.highlight:SetBlendMode("BLEND")
    end,

    TimerBar = timerBar,
})
