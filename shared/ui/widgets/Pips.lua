-- Pips: combo points as a row of round or square pips. Each pip holds a StatusBar that spans i-1 to i and fills from
-- the bottom, so a secret point count fills the right pips without Lua comparing it to anything. A flowing pip fills
-- and drains like poured paint, through the client's own easing; with a readable count the skin's effects also play
-- on each pip that just filled or emptied, one after another along the change, as the client's rogue bar does.
-- Parts for skins: pips (frames, each with background (texture), bar (vertical StatusBar) and border (BackdropTemplate
-- frame over the pip, a level above the bar)). Values a skin sets: spacing (pixels between pips), shape ("round" or "square"), inset (the part
-- of a pip's size between its edge and its fill, 0 to 0.5), flow (true to ease the fill), gain and spend (function(pips,
-- pip), the effect on a pip that just filled or emptied, or nil), cascade (seconds between the effects of neighbours).
-- A skin that draws effects puts their regions under the pip as Theme.Extra, so a theme switch hides them.
local _, ns = ...

local Secret = ns.platform.Secret
local Theme = ns.ui.Theme

-- A white disc on black in a square; as a mask it leaves the circle the square holds.
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local Interpolation = Enum.StatusBarInterpolation

local Pips = {}

-- Texture -> the mask it wears. The fill texture is the client's: a skin that sets another may hand back a new one.
local masked = setmetatable({}, { __mode = "k" })
local function wear(texture, mask, on)
    if not texture or (masked[texture] == mask) == on then return end
    if on then
        texture:AddMaskTexture(mask)
        masked[texture] = mask
    else
        texture:RemoveMaskTexture(mask)
        masked[texture] = nil
    end
end

-- Places the pips after every skin and on every size change: squares as big as the height allows, the skin's spacing
-- apart, the row centred in the widget; the fill inset by the skin's part; a round pip masked to a circle. With a pip
-- size set, the widget takes the row's size instead. A frame pinned to a nameplate can report secret geometry in
-- dungeons; then the last layout stays.
local function layout(self)
    if self.count == 0 then return end
    local count, spacing = self.count, self.spacing
    local width, height
    if self.pipSize then
        height = self.pipSize
        width = count * height + (count - 1) * spacing
        -- The new size runs this again, at once in some cases; that run only places the pips.
        if not self.sizing then
            self.sizing = true
            self:SetSize(width, height)
            self.sizing = false
        end
    else
        width, height = self:GetSize()
        if Secret.Is(width) or Secret.Is(height) then return end
    end
    local size = math.max(math.min((width - (count - 1) * spacing) / count, height), 1)
    local left = (width - count * size - (count - 1) * spacing) / 2
    local pad = math.floor(size * self.inset + 0.5)
    local round = self.shape == "round"
    for i = 1, count do
        local pip = self.pips[i]
        pip:ClearAllPoints()
        pip:SetPoint("TOPLEFT", left + (i - 1) * (size + spacing), -(height - size) / 2)
        pip:SetSize(size, size)
        pip.bar:ClearAllPoints()
        pip.bar:SetPoint("TOPLEFT", pad, -pad)
        pip.bar:SetPoint("BOTTOMRIGHT", -pad, pad)
        wear(pip.background, pip.backMask, round)
        wear(pip.bar:GetStatusBarTexture(), pip.fillMask, round)
    end
end

local function circle(owner, frame)
    local mask = owner:CreateMaskTexture()
    mask:SetAllPoints(frame)
    mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    return mask
end

local function newPip(self, i)
    local pip = CreateFrame("Frame", nil, self)
    pip.background = pip:CreateTexture(nil, "BACKGROUND")
    pip.background:SetAllPoints()
    pip.backMask = circle(pip, pip)
    pip.bar = CreateFrame("StatusBar", nil, pip)
    pip.bar:SetStatusBarTexture(FLAT)
    pip.bar:SetOrientation("VERTICAL")
    pip.bar:SetMinMaxValues(i - 1, i)
    pip.fillMask = circle(pip.bar, pip.bar)
    pip.border = CreateFrame("Frame", nil, pip, "BackdropTemplate")
    pip.border:SetAllPoints()
    pip.border:SetFrameLevel(pip.bar:GetFrameLevel() + 1)
    if self.valued then pip.bar:SetValue(self.points) end
    return pip
end

-- Plays the skin's effect on one pip after delay seconds, unless the pip changed again, the theme changed or stopped
-- animating meanwhile.
local function play(self, which, pip, delay)
    local effect = self[which]
    if not effect then return end
    pip.wave = (pip.wave or 0) + 1
    local wave = pip.wave
    local function go()
        if pip.wave == wave and self[which] == effect and Theme.Animated() then effect(self, pip) end
    end
    if delay > 0 then C_Timer.After(delay, go) else go() end
end

-- points may be secret. instant skips the easing and the effects, for a jump that is no gain or spend, such as a new
-- target. The effects play only while the theme animates and both counts are readable.
function Pips:SetValue(points, instant)
    local before, had = self.points, self.valued
    self.points, self.valued = points, true
    local animated = Theme.Animated()
    local eased = self.flow and animated and not instant
    for _, pip in ipairs(self.pips) do
        pip.bar:SetValue(points, eased and Interpolation.ExponentialEaseOut or Interpolation.Immediate)
    end
    if instant or not animated or not had or Secret.Is(points) or Secret.Is(before) or points == before then return end
    local step = self.cascade or 0
    if points > before then
        for i = before + 1, math.min(points, self.count) do play(self, "gain", self.pips[i], (i - before - 1) * step) end
    else
        for i = math.min(before, self.count), points + 1, -1 do
            play(self, "spend", self.pips[i], (math.min(before, self.count) - i) * step)
        end
    end
end

function Pips:SetCount(count)
    for i = #self.pips + 1, count do self.pips[i] = newPip(self, i) end
    for i, pip in ipairs(self.pips) do pip:SetShown(i <= count) end
    self.count = count
    -- The skin reaches the new pips, and the layout follows it.
    Theme.Refresh(self)
end

-- Sizes the widget to its pips: size pixels each, the theme's spacing apart, so the row is as wide as the theme makes it.
function Pips:SetPipSize(size)
    self.pipSize = size
    layout(self)
end

-- opts.count is how many pips to show, 5 by default. Size the widget with SetSize and the pips fit inside it, or give
-- the pips a size with SetPipSize and the widget fits them.
function ns.ui.Pips(parent, opts)
    local pips = Mixin(CreateFrame("Frame", nil, parent), Pips)
    pips.pips, pips.count, pips.spacing, pips.inset, pips.shape = {}, 0, 0, 0, "square"
    pips:SetSize(100, 10)
    pips:SetScript("OnSizeChanged", layout)
    Theme.Track(pips, "Pips", nil, layout)
    pips:SetCount(opts.count or 5)
    return pips
end
