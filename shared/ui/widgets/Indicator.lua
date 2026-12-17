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

-- A themed icon with ordinary Show/Hide, for non-secret states and badges.
function ns.ui.Icon(parent, opts)
    local indicator = CreateFrame("Frame", nil, parent)
    indicator:SetSize(opts.size or 16, opts.size or 16)
    indicator.icon = indicator:CreateTexture(nil, "ARTWORK")
    indicator.icon:SetTexture(opts.icon)
    indicator.border = CreateFrame("Frame", nil, indicator, "BackdropTemplate")
    indicator.border:SetAllPoints()
    ns.ui.Theme.Track(indicator, "Indicator")
    return indicator
end

-- opts.icon is a texture path or FileDataID, opts.size the side in pixels (16 by default). Starts hidden.
function ns.ui.Indicator(parent, opts)
    local indicator = Mixin(ns.ui.Icon(parent, opts), Indicator)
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
