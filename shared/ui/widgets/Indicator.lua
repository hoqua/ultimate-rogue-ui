-- Indicator: an icon shown or hidden by a boolean that may be secret. The client applies it through
-- SetAlphaFromBoolean, so Lua never tests a secret value. A crossed indicator wears a slash over its icon, corner to
-- corner, the sign for "not possible". Icon is the same themed icon with ordinary Show/Hide, for states that are
-- never secret and for badges.
-- Parts for skins: icon, border, slash and slashEdge, two lines in the frame cross above the border: the slash, and an
-- edge under it that sets it off a busy icon. Values for skins: slashWidth, the slash's thickness as a share of the
-- indicator's side; the edge is 2 pixels thicker.
local _, ns = ...

local Secret = ns.platform.Secret

local Indicator = {}

function Indicator:SetActive(active)
    if not Secret.Is(active) then active = active and true or false end
    self:SetAlphaFromBoolean(active, 1, 0)
end

-- texture is a texture path or FileDataID.
function Indicator:SetIcon(texture)
    self.icon:SetTexture(texture)
end

-- Whether the slash crosses the icon. crossed is plain.
function Indicator:SetCrossed(crossed)
    self.cross:SetShown(crossed)
end

-- The slash's thickness follows the side, so it reads the same at 10 pixels and at 40. A side that reads secret, as on
-- a plate with secret geometry, keeps the last thickness.
local function derive(indicator)
    local side = indicator:GetWidth()
    if Secret.Is(side) or not indicator.slashWidth then return end
    local thickness = math.max(1, side * indicator.slashWidth)
    indicator.slash:SetThickness(thickness)
    indicator.slashEdge:SetThickness(thickness + 2)
end

-- A themed icon with ordinary Show/Hide, for non-secret states and badges. opts.icon is a texture path or FileDataID,
-- opts.size the side in pixels (16 by default). Its slash stays hidden.
function ns.ui.Icon(parent, opts)
    local indicator = CreateFrame("Frame", nil, parent)
    indicator:SetSize(opts.size or 16, opts.size or 16)
    indicator.icon = indicator:CreateTexture(nil, "ARTWORK")
    indicator.icon:SetTexture(opts.icon)
    indicator.border = CreateFrame("Frame", nil, indicator, "BackdropTemplate")
    indicator.border:SetAllPoints()
    -- Above the border and a theme's corners, so the slash runs over the whole icon.
    indicator.cross = CreateFrame("Frame", nil, indicator)
    indicator.cross:SetAllPoints()
    indicator.cross:SetFrameLevel(indicator:GetFrameLevel() + 6)
    indicator.slashEdge = indicator.cross:CreateLine(nil, "OVERLAY", nil, 0)
    indicator.slash = indicator.cross:CreateLine(nil, "OVERLAY", nil, 1)
    indicator.cross:Hide()
    indicator:SetScript("OnSizeChanged", derive)
    ns.ui.Theme.Track(indicator, "Indicator", nil, derive)
    return indicator
end

-- opts as for Icon; opts.crossed puts the slash over the icon. Starts hidden.
function ns.ui.Indicator(parent, opts)
    local indicator = Mixin(ns.ui.Icon(parent, opts), Indicator)
    indicator:SetCrossed(opts.crossed == true)
    indicator:SetActive(false)
    return indicator
end

-- A persistent two-pixel edge above a themed icon. Kept separate from its border so a theme change preserves it.
function ns.ui.IconEdge(parent)
    local edge = CreateFrame("Frame", nil, parent)
    edge:SetAllPoints()
    edge:SetFrameLevel(parent:GetFrameLevel() + 5)
    local sides = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = edge:CreateTexture(nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            line:SetPoint(side .. "LEFT")
            line:SetPoint(side .. "RIGHT")
            line:SetHeight(2)
        else
            line:SetPoint("TOP" .. side)
            line:SetPoint("BOTTOM" .. side)
            line:SetWidth(2)
        end
        sides[#sides + 1] = line
    end
    function edge:SetColor(color)
        for _, line in ipairs(sides) do line:SetColorTexture(unpack(color)) end
    end
    return edge
end

-- A spell icon with a native countdown and an optional corner badge, also used in settings pictures.
function ns.ui.SpellChip(parent, texture, size)
    local chip = ns.ui.Icon(parent, { icon = texture, size = size })
    chip.edge = ns.ui.IconEdge(chip)
    chip.cooldown = CreateFrame("Cooldown", nil, chip, "CooldownFrameTemplate")
    chip.cooldown:SetAllPoints(chip)
    chip.cooldown:SetDrawSwipe(true)
    chip.cooldown:SetHideCountdownNumbers(false)
    chip.badge = ns.ui.Icon(chip.edge, { size = 18 })
    chip.badge:SetPoint("BOTTOMRIGHT", 4, -4)
    function chip:Display(color, badge, duration)
        self.edge:SetColor(color)
        self.icon:SetDesaturated(badge ~= nil)
        self.icon:SetAlpha(badge and 0.45 or 1)
        self.badge:SetShown(badge ~= nil)
        if badge then self.badge.icon:SetTexture(badge) end
        if duration then self.cooldown:SetCooldownFromDurationObject(duration) else self.cooldown:Clear() end
    end
    return chip
end
