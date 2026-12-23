-- Bar: a StatusBar with background, border, optional value text and marks. A flowing bar also eases to each new value
-- and carries a sheen that glides inside its fill. Values go to the client untouched, so secret ones work. A bar may
-- also light its fill from a threshold on (SetReady), and color its fill and write its text by its share of the range,
-- with a pulse under a share (SetShare, SetLow): the client works each of them out, so they work on secret values too.
-- Parts for skins: status, background, border, text (or nil), marks (notches, one per SetMarks value), kind (one of
-- Theme.Kinds(), whose color the skin takes from its theme), flow (true for a flowing bar). A skin also sets glint,
-- the look of the sheen: { r, g, b, a, width = pixels, seconds = one pass, pause = seconds between passes }, or nil
-- for none. The bar builds the sheen from it after every skin and on every resize; the light of SetReady takes its
-- color too. The share's colors come from the theme: its bad and warn tones, then the bar's kind. A thin line along
-- the bottom may drain over a duration the client runs, such as the global cooldown (SetSweep).
local _, ns = ...

local Secret = ns.platform.Secret
local Theme = ns.ui.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local Interpolation = Enum.StatusBarInterpolation
-- How strongly SetReady lights the fill, in the glint's color; a skin without a glint lights it white.
local READY_ALPHA, WHITE = 0.3, { 1, 1, 1 }
-- The share's color: the bad tone up to a quarter, warn at a half, the bar's kind from three quarters up.
local BAD_UNTIL, WARN_AT, KIND_FROM = 0.25, 0.5, 0.75
-- The pulse under SetLow's share: its alpha swings between these, one way in PULSE seconds; steady at the middle
-- while the theme does not animate.
local PULSE_LOW, PULSE_HIGH, PULSE = 0.1, 0.45, 0.9
-- The sweep: SWEEP pixels tall along the bottom edge, in the theme's normal tone at SWEEP_ALPHA.
local SWEEP, SWEEP_ALPHA = 2, 0.8

local Bar = {}

-- low and high may be secret. The marks share the range, so they sit on the same scale as the fill.
function Bar:SetRange(low, high)
    self.range = { low, high }
    self.status:SetMinMaxValues(low, high)
    for _, track in ipairs(self.tracks) do track:SetMinMaxValues(low, high) end
end

-- The fill's color, the text and the pulse from the share, each the client's value of a curve at the share.
local function paint(bar)
    local read = bar.share
    if not read then return end
    if bar.text then bar.text:SetFormattedText("%.0f%%", read(bar.curves.hundred)) end
    -- A color object the client may hand back secret as a whole; its parts, secret or not, go to the texture.
    local color = read(bar.curves.tint)
    if not Secret.Is(color) then bar.status:GetStatusBarTexture():SetVertexColor(color:GetRGB()) end
    if bar.low then bar.low:SetAlpha(read(bar.curves.low)) end
end

-- value may be secret. A flowing bar eases to it while the theme animates; the client draws the easing.
function Bar:SetValue(value)
    local eased = self.flow and Theme.Animated()
    -- last may be secret: Lua never compares it, hasValue says whether there is one.
    self.last, self.hasValue = value, true
    self.status:SetValue(value, eased and Interpolation.ExponentialEaseOut or Interpolation.Immediate)
    if self.ready then self.ready.meter:SetValue(value) end
    if self.share then
        paint(self)
    elseif self.text then
        self.text:SetText(value)
    end
end

-- Shows or hides the value text of a bar made with opts.text.
function Bar:SetTextShown(shown)
    if self.text then self.text:SetShown(shown) end
end

-- Short notches hanging from the top edge at each of values, such as the energy an ability costs. values are plain
-- numbers on the bar's own range, which may be secret: each notch rides the fill edge of its own invisible StatusBar
-- with the bar's range, so the client places it and Lua does no arithmetic. The skin sets each notch's size and color.
function Bar:SetMarks(values)
    for i = #self.marks + 1, #values do
        local track = CreateFrame("StatusBar", nil, self.status)
        track:SetAllPoints(self.status)
        track:SetStatusBarTexture(FLAT)
        if self.range then track:SetMinMaxValues(self.range[1], self.range[2]) end
        local edge = track:GetStatusBarTexture()
        edge:SetAlpha(0)
        local mark = self.border:CreateTexture(nil, "OVERLAY")
        mark:SetPoint("TOP", edge, "TOPRIGHT")
        self.tracks[i], self.marks[i] = track, mark
    end
    for i, mark in ipairs(self.marks) do
        local value = values[i]
        mark:SetShown(value ~= nil)
        if value then self.tracks[i]:SetValue(value) end
    end
    Theme.Refresh(self)
end

-- A frame that spans the status bar from its left edge to the fill's right edge, so what it holds shows only over the
-- filled part. The fill is the client's texture; a skin that set another may have handed back a new one.
local function clipToFill(bar, clip)
    clip:ClearAllPoints()
    clip:SetPoint("TOPLEFT", bar.status, "TOPLEFT")
    clip:SetPoint("BOTTOMRIGHT", bar.status:GetStatusBarTexture(), "BOTTOMRIGHT")
end

-- Lights the fill while the value is at least at, a plain number on the bar's range, or with nil never. One more
-- StatusBar over the bar takes every value with the range at-1..at: its fill covers the whole bar from at on and none
-- of it below, so Lua compares nothing and a secret value works. It stands in a frame clipped to the bar's fill, so
-- only the filled part lights, in the skin's glint color, added.
function Bar:SetReady(at)
    if at ~= nil and not self.ready then
        local clip = CreateFrame("Frame", nil, self.status)
        clip:SetClipsChildren(true)
        local meter = CreateFrame("StatusBar", nil, clip)
        meter:SetAllPoints(self.status)
        meter:SetStatusBarTexture(FLAT)
        meter:GetStatusBarTexture():SetBlendMode("ADD")
        meter:SetMinMaxValues(at - 1, at)
        if self.hasValue then meter:SetValue(self.last) end
        self.ready = { clip = clip, meter = meter }
        Theme.Refresh(self)
    end
    if not self.ready then return end
    self.ready.clip:SetShown(at ~= nil)
    if at ~= nil then self.ready.meter:SetMinMaxValues(at - 1, at) end
end

-- A line along the bottom edge that drains from full to empty over duration, a LuaDurationObject such as
-- C_Spell.GetSpellCooldownDuration's, or with nil none. The client runs the timer, so Lua reads no time and a secret
-- duration works; run out, the line is empty and unseen until the next one.
function Bar:SetSweep(duration)
    if duration ~= nil and not self.sweep then
        local sweep = CreateFrame("StatusBar", nil, self.status)
        sweep:SetPoint("BOTTOMLEFT", self.status, "BOTTOMLEFT")
        sweep:SetPoint("BOTTOMRIGHT", self.status, "BOTTOMRIGHT")
        sweep:SetHeight(SWEEP)
        sweep:SetStatusBarTexture(FLAT)
        sweep:SetFrameLevel(self.status:GetFrameLevel() + 1)
        self.sweep = sweep
        Theme.Refresh(self)
    end
    if not self.sweep then return end
    self.sweep:SetShown(duration ~= nil)
    if duration ~= nil then
        self.sweep:SetTimerDuration(duration, Interpolation.Immediate, Enum.StatusBarTimerDirection.RemainingTime)
    end
end

-- The curves the client evaluates at the share: 0 to 100 for the text, the colors for the fill, and the pulse's gate.
-- nil on a client without curves: the bar then shows its value as before, and no pulse.
local function newCurves()
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and C_CurveUtil.CreateColorCurve) then return end
    local hundred = C_CurveUtil.CreateCurve()
    hundred:SetType(Enum.LuaCurveType.Linear)
    hundred:AddPoint(0, 0)
    hundred:AddPoint(1, 100)
    local tint = C_CurveUtil.CreateColorCurve()
    tint:SetType(Enum.LuaCurveType.Linear)
    local low = C_CurveUtil.CreateCurve()
    low:SetType(Enum.LuaCurveType.Step)
    return { hundred = hundred, tint = tint, low = low }
end

-- Colors the fill by the bar's share of its range and writes the share as a percent, through read(curve): the client's
-- value of curve at the share, such as UnitHealthPercent("player", true, curve). Lua never reads the share, so a
-- secret one works. The color runs from the theme's bad tone through warn to the bar's kind. With nil the text shows
-- the value again, and the theme's color comes back with the next restyle.
function Bar:SetShare(read)
    if read and not self.curves then self.curves = newCurves() end
    self.share = self.curves and read or nil
    Theme.Refresh(self)
end

-- A soft pulse over the bar in the theme's bad tone while its share (SetShare) is under below, a plain share from 0 to
-- 1, or with nil never. The client works out the gate's alpha from a step curve at the share, 1 under below and 0 from
-- it on, so the pulse needs no comparison in Lua; the pulse itself is the gate's texture breathing.
function Bar:SetLow(below)
    if below ~= nil and not self.curves then self.curves = newCurves() end
    if not self.curves then below = nil end
    if below ~= nil and not self.low then
        local gate = CreateFrame("Frame", nil, self.status)
        gate:SetAllPoints(self.status)
        gate:SetAlpha(0)
        gate.glow = gate:CreateTexture(nil, "OVERLAY")
        gate.glow:SetAllPoints()
        gate.glow:SetTexture(FLAT)
        gate.glow:SetBlendMode("ADD")
        -- The group is the glow's own: an alpha animation on the gate would play over the alpha the client gave it.
        gate.loop = gate.glow:CreateAnimationGroup()
        gate.loop:SetLooping("BOUNCE")
        local fade = gate.loop:CreateAnimation("Alpha")
        fade:SetFromAlpha(PULSE_LOW)
        fade:SetToAlpha(PULSE_HIGH)
        fade:SetDuration(PULSE)
        fade:SetSmoothing("IN_OUT")
        gate.loop:SetToFinalAlpha(false)
        self.low = gate
    end
    if not self.low then return end
    self.low:SetShown(below ~= nil)
    if below ~= nil then
        local curve = self.curves.low
        curve:ClearPoints()
        curve:AddPoint(0, 1)
        curve:AddPoint(below, 0)
    end
    Theme.Refresh(self)
end

-- The sheen of a flowing bar, from the glint its skin set: a band soft at both sides that glides from the left edge
-- across the bar's width and starts again. It lives in a frame clipped to the filled part, so it shows only over the
-- fill whatever the value, and nothing reads the value. Off while the theme does not animate.
local function glide(bar)
    local clip, glint = bar.clip, bar.glint
    if not clip then return end
    clipToFill(bar, clip)
    local on = glint ~= nil and Theme.Animated()
    clip:SetShown(on)
    local sheen = bar.sheen
    if not on then
        sheen.loop:Stop()
        return
    end
    -- A bar pinned to a nameplate can report secret geometry in dungeons; then the last pass length stays.
    local width = bar:GetWidth()
    if Secret.Is(width) then return end
    local r, g, b, a = glint[1], glint[2], glint[3], glint[4]
    sheen:SetWidth(glint.width)
    sheen.rise:SetWidth(glint.width / 2)
    sheen.rise:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, a))
    sheen.fall:SetGradient("HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0))
    sheen.move:SetOffset(width + glint.width, 0)
    sheen.move:SetDuration(glint.seconds)
    sheen.move:SetEndDelay(glint.pause or 0)
    if not sheen.loop:IsPlaying() then sheen.loop:Play() end
end

-- The clip frame spans the status bar from its left edge to the fill's right edge, anchored by glide; the sheen waits
-- left of it.
local function newSheen(bar)
    local clip = CreateFrame("Frame", nil, bar.status)
    clip:SetClipsChildren(true)
    local sheen = CreateFrame("Frame", nil, clip)
    sheen:SetPoint("TOPRIGHT", clip, "TOPLEFT")
    sheen:SetPoint("BOTTOMRIGHT", clip, "BOTTOMLEFT")
    sheen.rise = sheen:CreateTexture(nil, "OVERLAY")
    sheen.rise:SetTexture(FLAT)
    sheen.rise:SetBlendMode("ADD")
    sheen.rise:SetPoint("TOPLEFT")
    sheen.rise:SetPoint("BOTTOMLEFT")
    sheen.fall = sheen:CreateTexture(nil, "OVERLAY")
    sheen.fall:SetTexture(FLAT)
    sheen.fall:SetBlendMode("ADD")
    sheen.fall:SetPoint("TOPLEFT", sheen.rise, "TOPRIGHT")
    sheen.fall:SetPoint("BOTTOMRIGHT")
    sheen.loop = sheen:CreateAnimationGroup()
    sheen.loop:SetLooping("REPEAT")
    sheen.move = sheen.loop:CreateAnimation("Translation")
    sheen.move:SetSmoothing("IN_OUT")
    clip:Hide()
    bar.clip, bar.sheen = clip, sheen
end

-- What the bar makes of its skin and theme after every restyle: the sheen, the ready light in the glint's color, the
-- share's colors from the theme's tones and the kind, the pulse in the bad tone, and the fill painted again over the
-- color the skin just set.
local function derive(bar, theme)
    glide(bar)
    local ready = bar.ready
    if ready then
        clipToFill(bar, ready.clip)
        local g = bar.glint or WHITE
        ready.meter:SetStatusBarColor(g[1], g[2], g[3], READY_ALPHA)
    end
    if bar.curves then
        local bad, warn, kind = theme.tones.bad, theme.tones.warn, theme.colors[bar.kind]
        local tint = bar.curves.tint
        tint:ClearPoints()
        for _, point in ipairs({ { 0, bad }, { BAD_UNTIL, bad }, { WARN_AT, warn }, { KIND_FROM, kind }, { 1, kind } }) do
            local c = point[2]
            tint:AddPoint(point[1], CreateColor(c[1], c[2], c[3], 1))
        end
    end
    if bar.sweep then
        local c = theme.tones.normal
        bar.sweep:SetStatusBarColor(c[1], c[2], c[3], SWEEP_ALPHA)
    end
    local low = bar.low
    if low then
        local bad = theme.tones.bad
        low.glow:SetVertexColor(bad[1], bad[2], bad[3])
        if Theme.Animated() then
            if not low.loop:IsPlaying() then low.loop:Play() end
        else
            low.loop:Stop()
            low.glow:SetAlpha((PULSE_LOW + PULSE_HIGH) / 2)
        end
    end
    paint(bar)
end

-- opts.kind is the color the theme paints the fill in, one of Theme.Kinds(): for example health or energy. An unknown
-- kind errors here, at the caller. opts.text shows the value as text, centred on the bar in the theme's font.
-- opts.flow makes the bar flow: it eases to each value and carries the theme's sheen, while the theme animates.
function ns.ui.Bar(parent, opts)
    local kind = Theme.Check("kind", opts.kind, "Bar")
    local bar = Mixin(CreateFrame("Frame", nil, parent), Bar)
    bar.kind = kind
    bar.flow = opts.flow == true
    bar.marks, bar.tracks = {}, {}
    bar.status = CreateFrame("StatusBar", nil, bar)
    -- The client makes the fill texture with the first texture set; every skin sets its own after this one.
    bar.status:SetStatusBarTexture(FLAT)
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints(bar.status)
    bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    bar.border:SetAllPoints()
    bar.border:SetFrameLevel(bar.status:GetFrameLevel() + 2)
    if opts.text then
        -- On the bar's own centre: a font string pinned to a tiny frame lands between pixels and looks crooked.
        bar.text = bar.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER", bar, "CENTER")
        bar.text:SetJustifyH("CENTER")
        bar.text:SetWordWrap(false)
    end
    if bar.flow then newSheen(bar) end
    bar:SetScript("OnSizeChanged", glide)
    Theme.Track(bar, "Bar", nil, derive)
    return bar
end
