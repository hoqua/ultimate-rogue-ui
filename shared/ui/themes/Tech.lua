-- Tech theme: near-black panels, thin cyan outlines with a soft cyan glow, bright corner brackets that make the
-- corners look cut, and the client's condensed Arial Narrow.
local _, ns = ...

local Theme = ns.ui.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local FONT = "Fonts\\ARIALN.TTF"
local CYAN = { 0, 0.85, 1 }
local PANEL = { 0.02, 0.03, 0.04, 0.92 }
local COLORS = {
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
    frame:SetBackdrop({ edgeFile = FLAT, edgeSize = 1 })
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

-- A faint cyan line 2px outside the box, read by the eye as glow.
local function glow(owner, spread)
    local frame = CreateFrame("Frame", nil, owner, "BackdropTemplate")
    frame:SetPoint("TOPLEFT", -spread, spread)
    frame:SetPoint("BOTTOMRIGHT", spread, -spread)
    frame:SetFrameLevel(math.max(owner:GetFrameLevel() - 1, 0))
    frame:SetBackdrop({ edgeFile = FLAT, edgeSize = 2 })
    frame:SetBackdropBorderColor(CYAN[1], CYAN[2], CYAN[3], 0.25)
    return frame
end

-- The full tech frame around a box: outline on border, corner brackets and glow as theme extras.
local function chrome(widget, name, owner, border, length)
    outline(border, owner)
    Theme.Extra(widget, name .. "Corners", function() return corners(owner, length) end)
    Theme.Extra(widget, name .. "Glow", function() return glow(owner, 2) end)
end

local function iconButton(widget, name, button, big)
    inset(button.icon, button, 2)
    button.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    button.cooldown:SetAllPoints(button.icon)
    button.cooldown:SetDrawSwipe(false)
    button.cooldown:SetDrawEdge(false)
    button.cooldown:SetHideCountdownNumbers(true)
    chrome(widget, name, button, button.border, big and 9 or 6)
    font(button.count, big and 14 or 11)
    button.count:SetTextColor(COLORS.energy[1], COLORS.energy[2], COLORS.energy[3])
    button.count:ClearAllPoints()
    button.count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
end

Theme.Register("tech", {
    colors = COLORS,
    tones = TONES,

    Bar = function(bar)
        inset(bar.status, bar, 2)
        bar.status:SetStatusBarTexture(FLAT)
        bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        bar.background:SetColorTexture(unpack(PANEL))
        chrome(bar, "bar", bar, bar.border, 6)
        if bar.text then font(bar.text, 12) end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 0.9)
            mark:SetWidth(1)
        end
    end,

    Pips = function(pips)
        pips.spacing = 3
        for i, pip in ipairs(pips.pips) do
            pip:SetStatusBarTexture(FLAT)
            pip:SetStatusBarColor(unpack(COLORS.combo))
            pip.background:SetColorTexture(unpack(PANEL))
            outline(pip.border, pip)
            Theme.Extra(pips, "pipGlow" .. i, function() return glow(pip, 1) end)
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
    end,

    ActionButton = function(button)
        iconButton(button, "button", button, false)
        button.highlight:SetAllPoints(button.icon)
        button.highlight:SetColorTexture(CYAN[1], CYAN[2], CYAN[3], 0.2)
        button.highlight:SetBlendMode("ADD")
    end,
})
