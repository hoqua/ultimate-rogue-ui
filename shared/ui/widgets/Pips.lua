-- Pips: combo points as a row of round or square pips. Each pip holds a StatusBar that spans i-1 to i and fills from
-- the bottom, so a secret point count fills the right pips without Lua comparing it to anything. A flowing pip fills
-- and drains like poured paint, through the client's own easing; with a readable count an effect also plays on each
-- pip that just filled or emptied, one after another along the change, as the client's rogue bar does. The effect is
-- the skin's own, or one of the widget's (SetEffect), the same in every theme. A glow over the row while the count
-- stands at the last pip (SetFullGlow) works the same way as the fill: every pip holds a second StatusBar from
-- count-1 to count whose fill is the glow, so a secret count lights it too. A point lost to a full row flashes the
-- whole row in the theme's bad tone (Waste).
-- Parts for skins: pips (frames, each with background (texture), bar (vertical StatusBar) and border (BackdropTemplate
-- frame over the pip, a level above the bar)). Values a skin sets: spacing (pixels between pips), shape ("round" or "square"), inset (the part
-- of a pip's size between its edge and its fill, 0 to 0.5), flow (true to ease the fill), gain and spend (function(pips,
-- pip), the effect on a pip that just filled or emptied, or nil), cascade (seconds between the effects of neighbours),
-- tint ({ r, g, b }, the color of the widget's own effects and of the full glow).
-- A skin that draws effects puts their regions under the pip as Theme.Extra, so a theme switch hides them.
local _, ns = ...

local Secret = ns.platform.Secret
local Theme = ns.ui.Theme

-- A white disc on black in a square; as a mask it leaves the circle the square holds.
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local FLAT = "Interface\\Buttons\\WHITE8X8"
-- The client's art for the widget's effects: the soft round glow of the minimap's and the group finder's pulses, the
-- four-point star of a cooldown's flash, and the ring of the artifact perk's burst.
local GLOW = "GarrLanding-CircleGlow"
local STAR = "Interface\\Cooldown\\star4"
local RING = "ArtifactsFX-YellowRing"
local Interpolation = Enum.StatusBarInterpolation
-- Waste's flash: in over WASTE_IN seconds to WASTE_ALPHA, out over WASTE_OUT.
local WASTE_IN, WASTE_OUT, WASTE_ALPHA = 0.05, 0.35, 0.85
-- Seconds after the last eased count when every pip is snapped to it, as the client's ease may stop short.
local SETTLE = 0.6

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

-- The full glow shows while the player wants it, and breathes while the theme animates; with animation off it stays lit.
local function breathe(self)
    local ready = self.ready
    ready:SetShown(self.fullGlow)
    if self.fullGlow and Theme.Animated() then
        if not ready.pulse:IsPlaying() then ready.pulse:Play() end
    else
        ready.pulse:Stop()
    end
end

-- Places the pips after every skin and on every size change: squares as big as the height allows, the skin's spacing
-- apart, the row centred in the widget; the fill inset by the skin's part; a round pip masked to a circle; the full
-- glow around each pip in the skin's tint. With a pip size set, the widget takes the row's size instead. A frame
-- pinned to a nameplate can report secret geometry in dungeons; then the last layout stays. The pip's side stays in
-- side, a plain number, for the effects to size themselves by.
local function layout(self)
    if self.count == 0 then return end
    local count, spacing = self.count, self.spacing
    local width, height
    if self.pipSize then
        height = self.pipSize
        width = count * height + (count - 1) * spacing
        if self.span and count > 1 then
            width = self.span
            height = math.min(height, (width - (count - 1) * 2) / count)
            spacing = (width - count * height) / (count - 1)
        end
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
    local halo = math.floor(size * 0.45 + 0.5)
    local round = self.shape == "round"
    self.side = size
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
        pip.full:ClearAllPoints()
        pip.full:SetPoint("TOPLEFT", pip, "TOPLEFT", -halo, halo)
        pip.full:SetPoint("BOTTOMRIGHT", pip, "BOTTOMRIGHT", halo, -halo)
        pip.full:SetStatusBarColor(unpack(self.tint))
    end
    breathe(self)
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
    -- The full glow lives in the row's breathing frame, over the fill and under the skin's effects.
    pip.full = CreateFrame("StatusBar", nil, self.ready)
    pip.full:SetFrameLevel(pip.bar:GetFrameLevel() + 1)
    pip.full:SetStatusBarTexture(GLOW)
    pip.full:GetStatusBarTexture():SetBlendMode("ADD")
    if self.valued then
        pip.bar:SetValue(self.points)
        pip.full:SetValue(self.points)
    end
    return pip
end

-- The widget's own effects ----------------------------------------------------------------------------------------
-- Each draws in a layer of its own over the pip, above the skin's effects, built the first time it plays. The layers
-- belong to the widget, not to a theme, so a theme switch keeps them; each takes the skin's tint, shape and the pip's
-- side when it plays. Nothing here reads the pip's geometry, which may be secret on a nameplate.

local function animation(group, kind, target, seconds, delay, smoothing)
    local anim = group:CreateAnimation(kind)
    if target then anim:SetTarget(target) end
    anim:SetDuration(seconds)
    anim:SetStartDelay(delay or 0)
    anim:SetSmoothing(smoothing or "NONE")
    return anim
end
local function fade(group, target, from, to, seconds, delay, smoothing)
    local anim = animation(group, "Alpha", target, seconds, delay, smoothing)
    anim:SetFromAlpha(from)
    anim:SetToAlpha(to)
    return anim
end
local function grow(group, target, from, to, seconds, delay, smoothing)
    local anim = animation(group, "Scale", target, seconds, delay, smoothing)
    anim:SetScaleFrom(from, from)
    anim:SetScaleTo(to, to)
    return anim
end
local function newGroup(owner)
    local group = owner:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    return group
end

-- A clear frame over the pip, or over its fill, a level above the skin's effects.
local function layer(pip, over)
    local frame = CreateFrame("Frame", nil, pip)
    frame:SetAllPoints(over or pip)
    frame:SetFrameLevel(pip.bar:GetFrameLevel() + 3)
    frame:SetAlpha(0)
    return frame
end
-- The tint lifted toward white by share, so a burst reads as light over the pip's own color.
local function light(tint, share)
    return tint[1] + (1 - tint[1]) * share, tint[2] + (1 - tint[2]) * share, tint[3] + (1 - tint[3]) * share
end
local function shapeMask(mask, shape)
    mask:SetTexture(shape == "round" and ROUND or FLAT, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
end

-- name -> { build(pip) -> part with gain and spend animation groups, dress(part, pips, which) before each play }.
local EFFECTS = {}

-- Pop: the pip bounces up past its size when a point comes, and pinches in when one goes. The second step runs after
-- the first and scales what it left, back to 1.
EFFECTS.pop = {
    build = function(pip)
        local part = { gain = pip:CreateAnimationGroup(), spend = pip:CreateAnimationGroup() }
        grow(part.gain, nil, 1, 1.4, 0.08, 0, "OUT")
        grow(part.gain, nil, 1, 1 / 1.4, 0.22, 0, "IN_OUT"):SetOrder(2)
        grow(part.spend, nil, 1, 0.7, 0.07, 0, "OUT")
        grow(part.spend, nil, 1, 1 / 0.7, 0.2, 0, "IN_OUT"):SetOrder(2)
        return part
    end,
}

-- Flash: a burst of light in the pip's shape that swells and fades when a point comes, and collapses into the pip
-- when one goes.
EFFECTS.flash = {
    build = function(pip)
        local part = layer(pip)
        part.light = part:CreateTexture(nil, "ARTWORK")
        part.light:SetAllPoints()
        part.light:SetBlendMode("ADD")
        part.mask = part:CreateMaskTexture()
        part.mask:SetAllPoints()
        part.light:AddMaskTexture(part.mask)
        part.gain = newGroup(part)
        fade(part.gain, nil, 0, 1, 0.05)
        fade(part.gain, nil, 1, 0, 0.35, 0.05, "OUT")
        grow(part.gain, nil, 1, 1.6, 0.4, 0, "OUT")
        part.spend = newGroup(part)
        fade(part.spend, nil, 0.8, 0, 0.3, 0, "IN")
        grow(part.spend, nil, 1, 0.3, 0.3, 0, "IN")
        return part
    end,
    dress = function(part, pips)
        local r, g, b = light(pips.tint, 0.4)
        part.light:SetColorTexture(r, g, b, 1)
        shapeMask(part.mask, pips.shape)
    end,
}

-- Ring: a ring in the pip's shape that runs out like a shockwave when a point comes, and closes in on the pip when
-- one goes. A round pip takes the client's ring, a square one four edges.
EFFECTS.ring = {
    build = function(pip)
        local part = layer(pip)
        part.round = part:CreateTexture(nil, "ARTWORK")
        part.round:SetAtlas(RING)
        part.round:SetAllPoints()
        part.round:SetDesaturated(true)
        part.round:SetBlendMode("ADD")
        part.edges = {}
        for i, sides in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
            { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local edge = part:CreateTexture(nil, "ARTWORK")
            edge:SetPoint(sides[1])
            edge:SetPoint(sides[2])
            edge.across = i <= 2 and "SetHeight" or "SetWidth"
            part.edges[i] = edge
        end
        part.gain = newGroup(part)
        grow(part.gain, nil, 0.8, 2.2, 0.45, 0, "OUT")
        fade(part.gain, nil, 1, 0, 0.45, 0, "IN")
        part.spend = newGroup(part)
        grow(part.spend, nil, 2, 0.5, 0.35, 0, "IN")
        fade(part.spend, nil, 0, 0.9, 0.12)
        fade(part.spend, nil, 0.9, 0, 0.23, 0.12)
        return part
    end,
    dress = function(part, pips)
        local round = pips.shape == "round"
        local r, g, b = light(pips.tint, 0.3)
        part.round:SetShown(round)
        part.round:SetVertexColor(r, g, b)
        local thick = math.max(1, math.floor(pips.side / 8 + 0.5))
        for _, edge in ipairs(part.edges) do
            edge:SetShown(not round)
            edge:SetColorTexture(r, g, b, 1)
            edge[edge.across](edge, thick)
        end
    end,
}

-- Shine: a soft band of light glides across the fill, left to right when a point comes and back, dimmer, when one
-- goes. It moves under a still mask in the pip's shape, as the client's artifact perk shine does.
EFFECTS.shine = {
    build = function(pip)
        local part = layer(pip, pip.bar)
        part.mask = part:CreateMaskTexture()
        part.mask:SetAllPoints()
        local bands = {}
        for i = 1, 2 do
            bands[i] = part:CreateTexture(nil, "ARTWORK")
            bands[i]:SetTexture(FLAT)
            bands[i]:SetBlendMode("ADD")
            bands[i]:AddMaskTexture(part.mask)
        end
        part.rise, part.fall = bands[1], bands[2]
        part.gain, part.spend = newGroup(part), newGroup(part)
        part.moves = { gain = {}, spend = {} }
        for i, band in ipairs(bands) do
            part.moves.gain[i] = animation(part.gain, "Translation", band, 0.4, 0, "IN_OUT")
            part.moves.spend[i] = animation(part.spend, "Translation", band, 0.35, 0, "IN_OUT")
        end
        fade(part.gain, nil, 0, 1, 0.05)
        fade(part.gain, nil, 1, 0, 0.1, 0.3)
        fade(part.spend, nil, 0, 0.6, 0.05)
        fade(part.spend, nil, 0.6, 0, 0.1, 0.25)
        return part
    end,
    dress = function(part, pips, which)
        local half = math.max(2, math.floor(pips.side * 0.3 + 0.5))
        local r, g, b = light(pips.tint, 0.6)
        part.rise:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 0.9))
        part.fall:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.9), CreateColor(r, g, b, 0))
        shapeMask(part.mask, pips.shape)
        -- The band waits outside the side it comes from and travels the fill and its own width.
        local from = which == "gain" and "LEFT" or "RIGHT"
        local lead = which == "gain" and part.fall or part.rise
        local tail = which == "gain" and part.rise or part.fall
        local edge, back = which == "gain" and "RIGHT" or "LEFT", from
        for _, band in ipairs({ part.rise, part.fall }) do
            band:ClearAllPoints()
            band:SetWidth(half)
        end
        lead:SetPoint("TOP" .. edge, part, "TOP" .. from)
        lead:SetPoint("BOTTOM" .. edge, part, "BOTTOM" .. from)
        tail:SetPoint("TOP" .. edge, lead, "TOP" .. back)
        tail:SetPoint("BOTTOM" .. edge, lead, "BOTTOM" .. back)
        local travel = pips.side + 2 * half
        for _, move in ipairs(part.moves[which]) do move:SetOffset(which == "gain" and travel or -travel, 0) end
    end,
}

-- Sparks: six stars fly out of the pip and spin away when a point comes; four embers drop from it when one goes.
local SPARKS, EMBERS = 6, 4
EFFECTS.sparks = {
    build = function(pip)
        local part = layer(pip)
        part:SetAlpha(1)
        part.stars, part.out, part.down = {}, {}, {}
        part.gain, part.spend = newGroup(part), newGroup(part)
        for i = 1, SPARKS do
            local star = part:CreateTexture(nil, "OVERLAY")
            star:SetTexture(STAR)
            star:SetBlendMode("ADD")
            star:SetPoint("CENTER")
            star:SetAlpha(0)
            part.stars[i] = star
            part.out[i] = animation(part.gain, "Translation", star, 0.45, 0, "OUT")
            fade(part.gain, star, 1, 0, 0.45, 0, "IN")
            animation(part.gain, "Rotation", star, 0.45):SetDegrees(90)
            if i <= EMBERS then
                part.down[i] = animation(part.spend, "Translation", star, 0.5, (i - 1) * 0.03, "IN")
                fade(part.spend, star, 0.8, 0, 0.5, (i - 1) * 0.03, "IN")
                grow(part.spend, star, 0.8, 0.4, 0.5, (i - 1) * 0.03)
            end
        end
        return part
    end,
    dress = function(part, pips)
        local side = pips.side
        local r, g, b = light(pips.tint, 0.5)
        local star = math.max(4, math.floor(side * 0.55 + 0.5))
        for i, texture in ipairs(part.stars) do
            texture:SetSize(star, star)
            texture:SetVertexColor(r, g, b)
            local angle = math.rad(30 + (i - 1) * 360 / SPARKS)
            part.out[i]:SetOffset(math.cos(angle) * side, math.sin(angle) * side)
            if part.down[i] then part.down[i]:SetOffset((i - (EMBERS + 1) / 2) * side * 0.25, -side) end
        end
    end,
}

-- name -> { gain = function(pips, pip), spend = function(pips, pip) }: one function per effect and direction, so a
-- queued effect can tell whether it is still the one asked for. "none" plays nothing.
local OWN = { none = {} }
for name, effect in pairs(EFFECTS) do
    local function run(which, other)
        return function(self, pip)
            pip.effects = pip.effects or {}
            local part = pip.effects[name] or effect.build(pip)
            pip.effects[name] = part
            if effect.dress then effect.dress(part, self, which) end
            part[other]:Stop()
            part[which]:Restart()
        end
    end
    OWN[name] = { gain = run("gain", "spend"), spend = run("spend", "gain") }
end
-- The choices in the order a settings list shows them: the skin's own first.
local CHOICES = { "theme", "pop", "flash", "ring", "shine", "sparks", "none" }

-- The effect that plays on a gain or a spend now: the skin's while the widget wears it, otherwise the widget's own.
local function effectOf(self, which)
    if self.effect == "theme" then return self[which] end
    return OWN[self.effect][which]
end

-- Plays the effect on one pip after delay seconds, unless the pip changed again, the effect changed or the theme
-- stopped animating meanwhile: a skin's effect waiting its turn does not play in another theme.
local function play(self, which, pip, delay)
    local effect = effectOf(self, which)
    if not effect then return end
    pip.wave = (pip.wave or 0) + 1
    local wave = pip.wave
    local function go()
        if pip.wave == wave and effectOf(self, which) == effect and Theme.Animated() then effect(self, pip) end
    end
    if delay > 0 then C_Timer.After(delay, go) else go() end
end

-- points may be secret. instant skips the easing and the effects, for a jump that is no gain or spend, such as a new
-- target: every pip lands on the count at once, and an effect still waiting its turn does not play. The effects play
-- only while the theme animates and both counts are readable; the full glow follows any.
function Pips:SetValue(points, instant)
    local before, had = self.points, self.valued
    self.points, self.valued = points, true
    local animated = Theme.Animated()
    local eased = self.flow and animated and not instant
    for _, pip in ipairs(self.pips) do
        pip.bar:SetValue(points, eased and Interpolation.ExponentialEaseOut or Interpolation.Immediate)
        -- An Immediate value alone may not end an ease: after a spend and a lost target the owner's pips stayed three
        -- quarters full (inferred: an Immediate value the bar already heads for stops its ease where it stands).
        if not eased then pip.bar:SetToTargetValue() end
        pip.full:SetValue(points, Interpolation.Immediate)
        if instant then pip.wave = (pip.wave or 0) + 1 end
    end
    -- The same count again stops an ease where it stands: four pips stayed seven tenths full (2026-12-20). The fill
    -- that is still the latest lands on its count once the ease had time to end.
    if eased then
        local settle = (self.settle or 0) + 1
        self.settle = settle
        C_Timer.After(SETTLE, function()
            if self.settle ~= settle then return end
            for _, pip in ipairs(self.pips) do pip.bar:SetToTargetValue() end
        end)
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
    for i, pip in ipairs(self.pips) do
        pip:SetShown(i <= count)
        pip.full:SetShown(i <= count)
        pip.full:SetMinMaxValues(count - 1, count)
    end
    self.count = count
    -- The skin reaches the new pips, and the layout follows it.
    Theme.Refresh(self)
end

-- Sizes the widget to its pips: size pixels each, the theme's spacing apart, so the row is as wide as the theme makes it.
-- With a span, spread them edge to edge, shrinking only if needed to leave two pixels between neighbours.
function Pips:SetPipSize(size, span)
    self.pipSize, self.span = size, span
    layout(self)
end

-- name is "theme" for the skin's own effects, "none" for no effect, or one the widget draws the same in every theme:
-- "pop", "flash", "ring", "shine" or "sparks". Another name errors at the caller.
function Pips:SetEffect(name)
    if name ~= "theme" and not OWN[name] then
        error(("Pips:SetEffect: unknown effect %s; the effects are %s"):format(tostring(name),
            table.concat(CHOICES, ", ")), 2)
    end
    self.effect = name
end

-- on lights every pip while the count stands at the last one, a secret count too.
function Pips:SetFullGlow(on)
    self.fullGlow = on == true
    breathe(self)
end

-- A point lost to a full row, such as a builder that landed on the last pip: every pip flashes once in the theme's bad
-- tone, painted over its fill in the pip's shape, so it reads on any combo color. It plays in every theme, animated or
-- not, since it warns rather than adorns. Nothing here reads the count or the geometry.
function Pips:Waste()
    local bad = self.bad
    for i = 1, self.count do
        local pip = self.pips[i]
        local part = pip.waste
        if not part then
            part = layer(pip)
            part.paint = part:CreateTexture(nil, "ARTWORK")
            part.paint:SetAllPoints()
            part.mask = part:CreateMaskTexture()
            part.mask:SetAllPoints()
            part.paint:AddMaskTexture(part.mask)
            part.play = newGroup(part)
            fade(part.play, nil, 0, WASTE_ALPHA, WASTE_IN)
            fade(part.play, nil, WASTE_ALPHA, 0, WASTE_OUT, WASTE_IN, "IN")
            pip.waste = part
        end
        part.paint:SetColorTexture(bad[1], bad[2], bad[3], 1)
        shapeMask(part.mask, self.shape)
        part.play:Restart()
    end
end

-- opts.count is how many pips to show, 5 by default. Size the widget with SetSize and the pips fit inside it, or give
-- the pips a size with SetPipSize and the widget fits them. The skin's effects play until SetEffect picks another.
function ns.ui.Pips(parent, opts)
    local pips = Mixin(CreateFrame("Frame", nil, parent), Pips)
    pips.pips, pips.count, pips.spacing, pips.inset, pips.shape = {}, 0, 0, 0, "square"
    pips.tint, pips.side, pips.effect, pips.fullGlow = { 1, 1, 1 }, 10, "theme", false
    pips.bad = { 1, 0, 0 }
    pips.ready = CreateFrame("Frame", nil, pips)
    pips.ready:SetAllPoints()
    pips.ready.pulse = pips.ready:CreateAnimationGroup()
    pips.ready.pulse:SetLooping("BOUNCE")
    fade(pips.ready.pulse, nil, 1, 0.35, 0.7, 0, "IN_OUT")
    pips.ready:SetScript("OnShow", function() breathe(pips) end)
    pips.ready:Hide()
    pips:SetSize(100, 10)
    pips:SetScript("OnSizeChanged", layout)
    -- Waste takes the theme's bad tone; the skin's values take the layout.
    Theme.Track(pips, "Pips", nil, function(self, theme)
        self.bad = theme.tones.bad
        layout(self)
    end)
    pips:SetCount(opts.count or 5)
    return pips
end
