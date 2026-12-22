-- Minimal theme: flat fills on dark backgrounds, 1px black borders, cropped icons and no swipes; combo points as
-- dots in dark rings.
local _, ns = ...

local Theme = ns.ui.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local EDGE = { edgeFile = FLAT, edgeSize = 1 }
local COLORS = {
    health = { 0.30, 0.82, 0.46 },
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

-- Timer kinds by what the timer watches: buffs on you, your debuffs on the target, Sap; Ghostly Strike's permit green.
local BUFF, DEBUFF = { 0.9, 0.6, 0.3 }, { 0.8, 0.3, 0.28 }
local TIMERS = {
    sliceAndDice = BUFF,
    adrenalineRush = BUFF,
    bladeFlurry = BUFF,
    ghostlyStrike = { 0.45, 0.8, 0.45 },
    rupture = DEBUFF,
    garrote = DEBUFF,
    exposeArmor = DEBUFF,
    deathMark = DEBUFF,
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
    Theme.Backdrop(frame, EDGE)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

local function inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

-- The slash of a crossed indicator, corner to corner px inside the icon, top left to bottom right as on a "no" sign,
-- with its edge under it; width is its thickness as a share of the side.
local function slash(indicator, px, width, color, edgeColor)
    for _, line in ipairs({ indicator.slash, indicator.slashEdge }) do
        line:SetStartPoint("TOPLEFT", indicator, px, -px)
        line:SetEndPoint("BOTTOMRIGHT", indicator, -px, px)
    end
    indicator.slash:SetColorTexture(color[1], color[2], color[3], color[4])
    indicator.slashEdge:SetColorTexture(edgeColor[1], edgeColor[2], edgeColor[3], edgeColor[4])
    indicator.slashWidth = width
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

-- A timer row without a frame: the cropped icon left of the row, name and time on one line, and a 3px bar under the
-- text.
local function timerBar(row)
    local h = row.size
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPRIGHT", row, "TOPLEFT", -4, 0)
    row.icon:SetSize(h, h)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, 1 - h)
    row.bar:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, 1 - h)
    row.bar:SetHeight(3)
    row.bar:SetStatusBarTexture(FLAT)
    row.bar:SetStatusBarColor(unpack(row.color or COLORS[row.kind]))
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

-- Combo point effects -------------------------------------------------------------------------------------------
-- A disc of the combo color over each dot, clear at rest: it swells and fades when the point comes, and shrinks
-- away when it goes. Pip -> its disc frame.
local drops = setmetatable({}, { __mode = "k" })
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function effect(drop, scaleFrom, scaleTo, alphaFrom, seconds)
    local group = drop:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    local scale = group:CreateAnimation("Scale")
    scale:SetScaleFrom(scaleFrom, scaleFrom)
    scale:SetScaleTo(scaleTo, scaleTo)
    scale:SetDuration(seconds)
    scale:SetSmoothing("OUT")
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(alphaFrom)
    alpha:SetToAlpha(0)
    alpha:SetDuration(seconds)
    alpha:SetSmoothing("OUT")
    return group
end

local function newDrop(pip)
    local drop = CreateFrame("Frame", nil, pip)
    drop:SetAllPoints(pip.bar)
    drop:SetFrameLevel(pip.bar:GetFrameLevel() + 2)
    drop:SetAlpha(0)
    local disc = drop:CreateTexture(nil, "OVERLAY")
    disc:SetAllPoints()
    disc:SetColorTexture(COLORS.combo[1], COLORS.combo[2], COLORS.combo[3], 1)
    local mask = drop:CreateMaskTexture()
    mask:SetAllPoints()
    mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    disc:AddMaskTexture(mask)
    drop.gain = effect(drop, 1, 1.9, 0.8, 0.35)
    drop.spend = effect(drop, 1, 0.3, 0.9, 0.25)
    return drop
end

local function play(drop, group, other)
    if not (drop and drop:IsShown()) then return end
    other:Stop()
    group:Restart()
end
local function ripple(pips, pip)
    local drop = drops[pip]
    if drop then play(drop, drop.gain, drop.spend) end
end
local function drain(pips, pip)
    local drop = drops[pip]
    if drop then play(drop, drop.spend, drop.gain) end
end

-- Movers -----------------------------------------------------------------------------------------------------
-- A dim box in a thin white line that brightens under the mouse; the title in a black tab right above it.
local MOVER_IDLE = { shade = { 0, 0, 0, 0.35 }, edge = { 1, 1, 1, 0.35 } }
local MOVER_LIT = { shade = { 0, 0, 0, 0.5 }, edge = { 1, 1, 1, 0.9 } }

local function mover(m)
    Theme.Backdrop(m.border, EDGE)
    m.idle, m.lit, m.lift, m.glow = MOVER_IDLE, MOVER_LIT, 1, nil
    font(m.title, 11)
    m.tab:SetColorTexture(0, 0, 0, 0.75)
end

ns.ui.Theme.Register("minimal", {
    colors = COLORS,
    tones = TONES,
    Mover = mover,

    Bar = function(bar)
        inset(bar.status, bar, 1)
        bar.status:SetStatusBarTexture(FLAT)
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(0.08, 0.08, 0.08, 0.9)
        blackEdge(bar.border)
        if bar.text then font(bar.text, 11) end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(0, 0, 0, 0.9)
            mark:SetSize(1, 5)
        end
        bar.glint = { 1, 1, 1, 0.18, width = 28, seconds = 1.8, pause = 2.6 }
    end,

    -- A dot in a dark ring that fills like paint; a ripple of its color when it comes, a shrinking drop when it goes.
    Pips = function(pips)
        pips.spacing, pips.shape, pips.inset, pips.flow, pips.cascade = 3, "round", 0.16, true, 0.06
        pips.gain, pips.spend, pips.tint = ripple, drain, COLORS.combo
        for i, pip in ipairs(pips.pips) do
            pip.background:SetColorTexture(0.08, 0.08, 0.08, 0.9)
            pip.bar:SetStatusBarTexture(FLAT)
            pip.bar:SetStatusBarColor(unpack(COLORS.combo))
            pip.border:ClearAllPoints()
            pip.border:SetAllPoints(pip)
            Theme.Backdrop(pip.border, nil)
            pip.border:SetBackdropBorderColor(0, 0, 0, 0)
            drops[pip] = Theme.Extra(pips, "drop" .. i, function() return newDrop(pip) end)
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
        slash(indicator, 1, 0.12, { 1, 0.15, 0.15, 1 }, { 0, 0, 0, 0.7 })
    end,

    ActionButton = function(button)
        iconButton(button, false)
        button.highlight:SetAllPoints(button.icon)
        button.highlight:SetColorTexture(1, 1, 1, 0.15)
        button.highlight:SetBlendMode("BLEND")
    end,

    TimerBar = timerBar,
})
