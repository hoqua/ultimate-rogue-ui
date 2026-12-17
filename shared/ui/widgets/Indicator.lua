-- Indicator: an icon shown or hidden by a boolean that may be secret. The client applies it through
-- SetAlphaFromBoolean, so Lua never tests a secret value.
-- Parts for skins: icon, border.
local _, ns = ...

local Secret = ns.platform.Secret

local Indicator = {}

function Indicator:SetActive(active)
    if not Secret.Is(active) then active = active and true or false end
    self:SetAlphaFromBoolean(active, 1, 0)
end

-- opts.icon is a texture path or FileDataID, opts.size the side in pixels (16 by default). Starts hidden.
function ns.ui.Indicator(parent, opts)
    local indicator = Mixin(CreateFrame("Frame", nil, parent), Indicator)
    indicator:SetSize(opts.size or 16, opts.size or 16)
    indicator.icon = indicator:CreateTexture(nil, "ARTWORK")
    indicator.icon:SetTexture(opts.icon)
    indicator.border = CreateFrame("Frame", nil, indicator, "BackdropTemplate")
    indicator.border:SetAllPoints()
    ns.ui.Theme.Track(indicator, "Indicator")
    indicator:SetActive(false)
    return indicator
end
