-- Indicator: an icon shown or hidden by a boolean that may be secret. The client applies it through
-- SetAlphaFromBoolean, so Lua never tests a secret value. A crossed indicator wears a slash over its icon, corner to
-- corner, the sign for "not possible".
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

-- opts.icon is a texture path or FileDataID, opts.size the side in pixels (16 by default), opts.crossed puts the slash
-- over it. Starts hidden.
function ns.ui.Indicator(parent, opts)
    local indicator = Mixin(CreateFrame("Frame", nil, parent), Indicator)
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
    indicator:SetCrossed(opts.crossed == true)
    indicator:SetScript("OnSizeChanged", derive)
    ns.ui.Theme.Track(indicator, "Indicator", nil, derive)
    indicator:SetActive(false)
    return indicator
end
