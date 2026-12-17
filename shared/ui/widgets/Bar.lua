-- Bar: a StatusBar with background, border, optional value text and marks. A flowing bar also eases to each new value
-- and carries a sheen that glides inside its fill. Values go to the client untouched, so secret ones work.
-- Parts for skins: status, background, border, text (or nil), marks (notches, one per SetMarks value), kind (one of
-- Theme.Kinds(), whose color the skin takes from its theme), flow (true for a flowing bar). A skin also sets glint,
-- the look of the sheen: { r, g, b, a, width = pixels, seconds = one pass, pause = seconds between passes }, or nil
-- for none. The bar builds the sheen from it after every skin and on every resize.
local _, ns = ...

local Secret = ns.platform.Secret
local Theme = ns.ui.Theme

local FLAT = "Interface\\Buttons\\WHITE8X8"
local Interpolation = Enum.StatusBarInterpolation

local Bar = {}

-- low and high may be secret. The marks share the range, so they sit on the same scale as the fill.
function Bar:SetRange(low, high)
    self.range = { low, high }
    self.status:SetMinMaxValues(low, high)
    for _, track in ipairs(self.tracks) do track:SetMinMaxValues(low, high) end
end

-- value may be secret. A flowing bar eases to it while the theme animates; the client draws the easing.
function Bar:SetValue(value)
    local eased = self.flow and Theme.Animated()
    self.status:SetValue(value, eased and Interpolation.ExponentialEaseOut or Interpolation.Immediate)
    if self.text then self.text:SetText(value) end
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

-- The sheen of a flowing bar, from the glint its skin set: a band soft at both sides that glides from the left edge
-- across the bar's width and starts again. It lives in a frame clipped to the filled part, so it shows only over the
-- fill whatever the value, and nothing reads the value. Off while the theme does not animate.
local function glide(bar)
    local clip, glint = bar.clip, bar.glint
    if not clip then return end
    -- The fill is the client's texture; a skin that set another may have handed back a new one.
    clip:ClearAllPoints()
    clip:SetPoint("TOPLEFT", bar.status, "TOPLEFT")
    clip:SetPoint("BOTTOMRIGHT", bar.status:GetStatusBarTexture(), "BOTTOMRIGHT")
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
    Theme.Track(bar, "Bar", nil, glide)
    return bar
end
