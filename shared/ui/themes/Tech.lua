-- Tech theme: near-black panels, thin cyan outlines with a soft cyan glow, bright corner brackets that make the
-- corners look cut, and the client's condensed Arial Narrow. Combo points are square cells that switch on at once
-- behind a scan line, as a display would.
local _, ns = ...

local Theme = ns.ui.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = "Fonts\\ARIALN.TTF"
local CYAN = { 0, 0.85, 1 }
local PANEL = { 0.02, 0.03, 0.04, 0.92 }
local COLORS = {
    health = { 0.1, 1, 0.65 },
    energy = { 1, 0.78, 0.1 },
    combo = CYAN,
    duration = CYAN,
}
local TONES = {
    normal = { 0.85, 1, 1 },
    good = { 0.2, 1, 0.6 },
    warn = { 1, 0.78, 0.1 },
    bad = { 1, 0.25, 0.35 },
}

-- Timer kinds by what the timer watches: buffs on you, your debuffs on the target, Sap.
local BUFF, DEBUFF = { 1, 0.6, 0.1 }, { 1, 0.2, 0.35 }
local TIMERS = {
    sliceAndDice = BUFF,
    adrenalineRush = BUFF,
    bladeFlurry = BUFF,
    rupture = DEBUFF,
    garrote = DEBUFF,
    exposeArmor = DEBUFF,
    sap = { 0.3, 0.55, 1 },
}
for kind, color in pairs(TIMERS) do COLORS[kind] = color end

local function font(text, size)
    text:SetFont(FONT, size, "OUTLINE")
    text:SetTextColor(0.85, 1, 1)
end

local function inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

local function outline(frame, owner)
    frame:ClearAllPoints()
    frame:SetAllPoints(owner)
    Theme.Backdrop(frame, { edgeFile = FLAT, edgeSize = 1 })
    frame:SetBackdropBorderColor(CYAN[1], CYAN[2], CYAN[3], 0.7)
end

-- Two short bright strokes on each corner, 1px outside the outline.
local CORNERS = { TOPLEFT = { -1, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { -1, -1 }, BOTTOMRIGHT = { 1, -1 } }
local function corners(owner, length)
    local frame = CreateFrame("Frame", nil, owner)
    frame:SetAllPoints()
    frame:SetFrameLevel(owner:GetFrameLevel() + 4)
    for point, side in pairs(CORNERS) do
        for _, size in ipairs({ { length, 2 }, { 2, length } }) do
            local stroke = frame:CreateTexture(nil, "OVERLAY")
            stroke:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 1)
            stroke:SetSize(size[1], size[2])
            stroke:SetPoint(point, frame, point, side[1], side[2])
        end
    end
    return frame
end

-- A faint cyan line 2px outside the box, read by the eye as glow: a theme extra, whose backdrop every skin sets again,
-- since Theme.Backdrop may leave it for a later restyle while the box's size reads secret.
local function glow(widget, name, owner, spread)
    local frame = Theme.Extra(widget, name, function()
        local made = CreateFrame("Frame", nil, owner, "BackdropTemplate")
        made:SetPoint("TOPLEFT", -spread, spread)
        made:SetPoint("BOTTOMRIGHT", spread, -spread)
        made:SetFrameLevel(math.max(owner:GetFrameLevel() - 1, 0))
        return made
    end)
    Theme.Backdrop(frame, { edgeFile = FLAT, edgeSize = 2 })
    frame:SetBackdropBorderColor(CYAN[1], CYAN[2], CYAN[3], 0.25)
    return frame
end

-- The full tech frame around a box: outline on border, corner brackets and glow as theme extras.
local function chrome(widget, name, owner, border, length)
    outline(border, owner)
    Theme.Extra(widget, name .. "Corners", function() return corners(owner, length) end)
    glow(widget, name .. "Glow", owner, 2)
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

local function iconButton(widget, name, button, big)
    inset(button.icon, button, 2)
    button.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    button.cooldown:SetAllPoints(button.icon)
    button.cooldown:SetDrawSwipe(false)
    button.cooldown:SetDrawEdge(false)
    button.cooldown:SetHideCountdownNumbers(true)
    -- A round button wears no square frame: the AuraIcon widget shapes it after this skin.
    if widget.shape ~= "round" then chrome(widget, name, button, button.border, big and 9 or 6) end
    font(button.count, big and 14 or 11)
    button.count:SetTextColor(COLORS.energy[1], COLORS.energy[2], COLORS.energy[3])
    button.count:ClearAllPoints()
    button.count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
end

-- A 1px cyan line around box, drawn on owner's lowest layer: the box covers all of it but its edge. Textures only, as
-- a timer row may hang from an aura button, where the client lets no frame of ours anchor without the layout aspect.
local function edge(owner, box)
    local line = owner:CreateTexture(nil, "BACKGROUND", nil, -8)
    line:SetPoint("TOPLEFT", box, "TOPLEFT", -1, 1)
    line:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 1, -1)
    line:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 0.7)
    return line
end

-- A timer row in sharp boxes: icon and bar each in a 1px cyan outline, a flat fill on a black panel, Arial Narrow
-- with its even-width digits.
local function timerBar(row)
    local h = row.size
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    row.icon:SetSize(h - 2, h - 2)
    row.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    Theme.Extra(row, "iconEdge", function() return edge(row, row.icon) end)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 4, 0)
    row.bar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -1, -1)
    row.bar:SetHeight(h - 2)
    row.bar:SetStatusBarTexture(FLAT)
    local color = row.color or COLORS[row.kind]
    row.bar:SetStatusBarColor(color[1], color[2], color[3], 0.8)
    row.back:ClearAllPoints()
    row.back:SetAllPoints(row.bar)
    row.back:SetColorTexture(PANEL[1], PANEL[2], PANEL[3], 1)
    Theme.Extra(row, "barEdge", function() return edge(row.bar, row.bar) end)
    font(row.name, 12)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.bar, "LEFT", 4, 0)
    row.name:SetPoint("RIGHT", row.bar, "RIGHT", -36, 0)
    font(row.time, 13)
    row.time:ClearAllPoints()
    row.time:SetPoint("RIGHT", row.bar, "RIGHT", -4, 0)
end

-- Combo point effects -------------------------------------------------------------------------------------------
-- Over each cell, clipped to it: a flash that flickers like a display switching on, and a scan line that sweeps up
-- when a point comes and down when one goes. Pip -> its scan frame.
local scans = setmetatable({}, { __mode = "k" })

local function flicker(group, target, steps)
    for i, step in ipairs(steps) do
        local alpha = group:CreateAnimation("Alpha")
        alpha:SetTarget(target)
        alpha:SetFromAlpha(step[1])
        alpha:SetToAlpha(step[2])
        alpha:SetDuration(step[3])
        alpha:SetOrder(i)
    end
end

local function sweep(group, line)
    local move = group:CreateAnimation("Translation")
    move:SetTarget(line)
    move:SetDuration(0.16)
    move:SetOrder(1)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetTarget(line)
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0)
    alpha:SetDuration(0.16)
    alpha:SetOrder(1)
    return move
end

local function newScan(pip)
    local scan = CreateFrame("Frame", nil, pip)
    scan:SetAllPoints(pip.bar)
    scan:SetFrameLevel(pip.bar:GetFrameLevel() + 2)
    scan:SetClipsChildren(true)
    scan.flash = scan:CreateTexture(nil, "ARTWORK")
    scan.flash:SetAllPoints()
    scan.flash:SetColorTexture(0.7, 1, 1, 1)
    scan.flash:SetBlendMode("ADD")
    scan.flash:SetAlpha(0)
    scan.line = scan:CreateTexture(nil, "OVERLAY")
    scan.line:SetColorTexture(0.8, 1, 1, 1)
    scan.line:SetHeight(2)
    scan.line:SetAlpha(0)
    scan.gain = scan:CreateAnimationGroup()
    scan.gain:SetToFinalAlpha(true)
    flicker(scan.gain, scan.flash, { { 0, 0.9, 0.04 }, { 0.9, 0.2, 0.05 }, { 0.2, 0.7, 0.05 }, { 0.7, 0, 0.12 } })
    scan.up = sweep(scan.gain, scan.line)
    scan.spend = scan:CreateAnimationGroup()
    scan.spend:SetToFinalAlpha(true)
    flicker(scan.spend, scan.flash, { { 0.6, 0.1, 0.05 }, { 0.1, 0.5, 0.05 }, { 0.5, 0, 0.1 } })
    scan.down = sweep(scan.spend, scan.line)
    return scan
end

-- The line starts at the edge it sweeps from and travels the cell, by the side the row laid out: a cell on a
-- nameplate may not tell its height. The scan clips what overshoots the fill.
local function scanFrom(scan, height, edge, group, move, other)
    if not (scan and scan:IsShown()) then return end
    scan.line:ClearAllPoints()
    scan.line:SetPoint(edge .. "LEFT")
    scan.line:SetPoint(edge .. "RIGHT")
    move:SetOffset(0, edge == "BOTTOM" and height or -height)
    other:Stop()
    group:Restart()
end
local function scanIn(pips, pip)
    local scan = scans[pip]
    if scan then scanFrom(scan, pips.side, "BOTTOM", scan.gain, scan.up, scan.spend) end
end
local function scanOut(pips, pip)
    local scan = scans[pip]
    if scan then scanFrom(scan, pips.side, "TOP", scan.spend, scan.down, scan.gain) end
end

-- Movers -----------------------------------------------------------------------------------------------------
-- A dark panel in the cyan outline with corner brackets; under the mouse it tints cyan and glows.
local MOVER_IDLE = { shade = { PANEL[1], PANEL[2], PANEL[3], 0.55 }, edge = { CYAN[1], CYAN[2], CYAN[3], 0.6 } }
local MOVER_LIT = { shade = { CYAN[1], CYAN[2], CYAN[3], 0.12 }, edge = { CYAN[1], CYAN[2], CYAN[3], 1 } }

local function mover(m)
    outline(m.border, m)
    Theme.Extra(m, "moverCorners", function() return corners(m, 8) end)
    m.glow = glow(m, "moverGlow", m, 2)
    m.idle, m.lit, m.lift = MOVER_IDLE, MOVER_LIT, 3
    font(m.title, 12)
    m.tab:SetColorTexture(PANEL[1], PANEL[2], PANEL[3], 0.85)
end

Theme.Register("tech", {
    colors = COLORS,
    tones = TONES,
    Mover = mover,

    Bar = function(bar)
        inset(bar.status, bar, 2)
        bar.status:SetStatusBarTexture(FLAT)
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(unpack(PANEL))
        chrome(bar, "bar", bar, bar.border, 6)
        if bar.text then font(bar.text, 12) end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 0.9)
            mark:SetSize(1, 4)
        end
        -- A thin bright scan line sweeping through the fill.
        bar.glint = { 0.6, 1, 1, 0.8, width = 4, seconds = 1.1, pause = 1.4 }
    end,

    Pips = function(pips)
        pips.spacing, pips.shape, pips.inset, pips.flow, pips.cascade = 2, "square", 0.18, false, 0.04
        pips.gain, pips.spend, pips.tint = scanIn, scanOut, CYAN
        for i, pip in ipairs(pips.pips) do
            pip.background:SetColorTexture(unpack(PANEL))
            pip.bar:SetStatusBarTexture(FLAT)
            pip.bar:SetStatusBarColor(unpack(COLORS.combo))
            outline(pip.border, pip)
            glow(pips, "pipGlow" .. i, pip, 1)
            scans[pip] = Theme.Extra(pips, "scan" .. i, function() return newScan(pip) end)
        end
    end,

    AuraIcon = function(icon)
        local big = icon.size == "big"
        for i, button in ipairs(icon.buttons) do
            iconButton(icon, "button" .. i, button, big)
            font(button.text, big and 18 or 13)
            button.text:ClearAllPoints()
            button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
            button.bar:ClearAllPoints()
            button.bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -3)
            button.bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -3)
            button.bar:SetHeight(2)
            button.bar:SetStatusBarTexture(FLAT)
            button.bar:SetStatusBarColor(unpack(COLORS.duration))
            button.barBackground:SetColorTexture(unpack(PANEL))
        end
    end,

    Label = function(label)
        font(label.text, label.size == "big" and 18 or 13)
    end,

    Indicator = function(indicator)
        inset(indicator.icon, indicator, 2)
        indicator.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        chrome(indicator, "indicator", indicator, indicator.border, 5)
        slash(indicator, 2, 0.1, { TONES.bad[1], TONES.bad[2], TONES.bad[3], 1 }, PANEL)
    end,

    ActionButton = function(button)
        iconButton(button, "button", button, false)
        button.highlight:SetAllPoints(button.icon)
        button.highlight:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 0.2)
        button.highlight:SetBlendMode("ADD")
    end,

    TimerBar = timerBar,
})
