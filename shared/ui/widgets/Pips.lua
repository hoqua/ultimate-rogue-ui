-- Pips: combo points as a row of StatusBars. Pip i spans the range i-1 to i, so a secret point count fills
-- the right pips without Lua comparing it to anything.
-- Parts for skins: pips (StatusBars, each with background and border), spacing (set by the skin, in pixels).
local _, ns = ...

local Secret = ns.platform.Secret
local Theme = ns.ui.Theme

local Pips = {}

-- Splits the width among the shown pips, the skin's spacing apart. It runs after every skin, as the theme's derive,
-- and on every size change. The size is the widget's own, but a frame pinned to a nameplate can report secret
-- geometry in dungeons; then the last layout stays.
local function layout(self)
    if self.count == 0 then return end
    local width, height = self:GetSize()
    if Secret.Is(width) or Secret.Is(height) then return end
    local pipWidth = (width - (self.count - 1) * self.spacing) / self.count
    for i = 1, self.count do
        local pip = self.pips[i]
        pip:ClearAllPoints()
        pip:SetPoint("TOPLEFT", (i - 1) * (pipWidth + self.spacing), 0)
        pip:SetSize(pipWidth, height)
    end
end

local function newPip(self, i)
    local pip = CreateFrame("StatusBar", nil, self)
    pip:SetMinMaxValues(i - 1, i)
    pip.background = pip:CreateTexture(nil, "BACKGROUND")
    pip.background:SetAllPoints()
    pip.border = CreateFrame("Frame", nil, pip, "BackdropTemplate")
    pip.border:SetAllPoints()
    if self.points ~= nil then pip:SetValue(self.points) end
    return pip
end

-- points may be secret.
function Pips:SetValue(points)
    self.points = points
    for _, pip in ipairs(self.pips) do pip:SetValue(points) end
end

function Pips:SetCount(count)
    for i = #self.pips + 1, count do self.pips[i] = newPip(self, i) end
    for i, pip in ipairs(self.pips) do pip:SetShown(i <= count) end
    self.count = count
    -- The skin reaches the new pips, and the layout follows it.
    Theme.Refresh(self)
end

-- opts.count is how many pips to show, 5 by default. Size the widget with SetSize; the pips share its width.
function ns.ui.Pips(parent, opts)
    local pips = Mixin(CreateFrame("Frame", nil, parent), Pips)
    pips.pips, pips.count, pips.spacing = {}, 0, 0
    pips:SetSize(100, 10)
    pips:SetScript("OnSizeChanged", layout)
    Theme.Track(pips, "Pips", nil, layout)
    pips:SetCount(opts.count or 5)
    return pips
end
