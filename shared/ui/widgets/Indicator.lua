-- Indicator: an icon shown or hidden by a boolean that may be secret, or by its opposite. The client applies it through
-- SetAlphaFromBoolean, so Lua never tests a secret value. A crossed indicator wears a slash over its icon, corner to
-- corner, the sign for "not possible". Icon is the same themed icon with ordinary Show/Hide, for states that are
-- never secret.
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

-- Shown while flag is false, which may be secret: the other side of an indicator SetActive(flag) shows.
function Indicator:SetActiveUnless(flag)
    if not Secret.Is(flag) then flag = flag and true or false end
    self:SetAlphaFromBoolean(flag, 0, 1)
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

-- A themed icon with ordinary Show/Hide, for non-secret states. opts.icon is a texture path or FileDataID,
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

local function paintEdge(edge)
    if not edge.tones then return end
    for _, line in ipairs(edge.sides) do line:SetColorTexture(unpack(edge.tones[edge.tone])) end
end

local IconEdge = {}

-- tone is one of Theme.Tones(), painted in the current theme's color for it, and again after every theme switch.
function IconEdge:SetTone(tone)
    self.tone = ns.ui.Theme.Check("tone", tone, "IconEdge:SetTone")
    paintEdge(self)
end

-- A persistent two-pixel edge above a themed icon, in a tone. Kept separate from its border so a theme's skin of the
-- icon never touches it.
function ns.ui.IconEdge(parent)
    local edge = Mixin(CreateFrame("Frame", nil, parent), IconEdge)
    edge:SetAllPoints()
    edge:SetFrameLevel(parent:GetFrameLevel() + 5)
    edge.tone, edge.sides = "normal", {}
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
        edge.sides[#edge.sides + 1] = line
    end
    ns.ui.Theme.Track(edge, nil, nil, function(_, theme)
        edge.tones = theme.tones
        paintEdge(edge)
    end)
    return edge
end

-- A spell icon with the client's cooldown swipe and an edge in a tone, also used in settings pictures.
function ns.ui.SpellChip(parent, texture, size)
    local chip = ns.ui.Icon(parent, { icon = texture, size = size })
    chip.edge = ns.ui.IconEdge(chip)
    chip.cooldown = CreateFrame("Cooldown", nil, chip, "CooldownFrameTemplate")
    chip.cooldown:SetAllPoints(chip)
    chip.cooldown:SetDrawSwipe(true)
    chip.cooldown:SetHideCountdownNumbers(false)
    -- duration is the client's duration object for the swipe, or nil for none.
    function chip:Display(tone, duration)
        self.edge:SetTone(tone)
        if duration then self.cooldown:SetCooldownFromDurationObject(duration) else self.cooldown:Clear() end
    end
    return chip
end
