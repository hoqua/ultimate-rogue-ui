-- Indicator: an icon shown or hidden by a boolean that may be secret, or by its opposite. The client applies it through
-- SetAlphaFromBoolean, so Lua never tests a secret value. A crossed indicator wears a slash over its icon, corner to
-- corner, the sign for "not possible". Icon is the same themed icon with ordinary Show/Hide, for states that are
-- never secret.
-- NumberMark, at the end: content the client shows while a number that may be secret is any but one.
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

-- How far from except the bar that fills under it holds its value and the top of its range. The bar then stands
-- 0.998 full one under except, which no eye tells from full, and both ends stay apart in a 32-bit float.
local NEAR = 0.001
local FLAT = "Interface\\Buttons\\WHITE8X8"

local NumberMark = {}

-- number may be secret; Lua compares it to nothing. A number the client does not take for over throws. A range the
-- client refuses for under, as an upside-down one above except may be, leaves under empty, so over still draws.
function NumberMark:SetNumber(number)
    self.over:SetValue(number)
    local under, except = self.under, self.except
    if not pcall(under.SetMinMaxValues, under, number, except + NEAR) then
        under:SetMinMaxValues(except, except + 1)
        under:SetValue(except)
        return
    end
    under:SetValue(except - NEAR)
end

-- NumberMark: content the client shows while a whole number, which may be secret, is any but opts.except, such as a
-- creature type's ID that is not Humanoid's. Two StatusBars over each other, each the size of the frame, with a fill
-- no eye sees, and the client fills each (value - low) / (high - low) of the way. The bar named over spans except to
-- except+1 and takes the number as its value: full from except+1 on, empty at except and under it. The bar named under
-- takes the number as the low end of its range, with its value just under except and its top just above: full while
-- the number is under except, and empty at except, where the value falls under the range. Above except the range of
-- under stands upside down and what it fills is not known, but there over is full already. Each bar holds a frame that
-- clips its children to the bar's fill, as Blizzard anchors a spark and a mask to a fill's edge
-- (Blizzard_UIWidgets/Blizzard_UIWidgetTemplateFillUpFrames.lua:205-206), and in it a copy of the content over the
-- whole mark: the client shows the content where a bar is filled. opts.build(holder) makes the content in holder and
-- returns it, shown; opts.level, if given, is the frame level the mark is made at, to stand over a neighbour. Until
-- SetNumber it shows nothing.
function ns.ui.NumberMark(parent, opts)
    local mark = Mixin(CreateFrame("Frame", nil, parent), NumberMark)
    mark.except = opts.except
    if opts.level then mark:SetFrameLevel(opts.level) end
    for _, key in ipairs({ "over", "under" }) do
        local bar = CreateFrame("StatusBar", nil, mark)
        bar:SetAllPoints()
        bar:SetStatusBarTexture(FLAT)
        bar:SetStatusBarColor(1, 1, 1, 0)
        bar:SetMinMaxValues(opts.except, opts.except + 1)
        bar:SetValue(opts.except)
        local clip = CreateFrame("Frame", nil, bar)
        clip:SetClipsChildren(true)
        clip:SetAllPoints(bar:GetStatusBarTexture())
        opts.build(clip):SetAllPoints(mark)
        mark[key] = bar
    end
    return mark
end
