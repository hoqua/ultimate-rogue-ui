-- Bar: a StatusBar with background, border, optional value text and marks. Values go to the client untouched,
-- so secret ones work.
-- Parts for skins: status, background, border, text (or nil), marks (lines, one per SetMarks value), kind (one of
-- Theme.Kinds(), whose color the skin takes from its theme).
local _, ns = ...

local Theme = ns.ui.Theme

local Bar = {}

function Bar:SetRange(low, high)
    self.status:SetMinMaxValues(low, high)
end

function Bar:SetValue(value)
    self.status:SetValue(value)
    if self.text then self.text:SetText(value) end
end

-- Thin vertical lines at value/max along the bar, such as the energy an ability costs. values and max are plain numbers.
-- Each line rides the fill edge of its own invisible StatusBar, so the client places it and Lua does no arithmetic.
function Bar:SetMarks(values, max)
    for i = #self.marks + 1, #values do
        local track = CreateFrame("StatusBar", nil, self.status)
        track:SetAllPoints(self.status)
        track:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        local edge = track:GetStatusBarTexture()
        edge:SetAlpha(0)
        local line = self.border:CreateTexture(nil, "OVERLAY")
        line:SetPoint("TOP", edge, "TOPRIGHT")
        line:SetPoint("BOTTOM", edge, "BOTTOMRIGHT")
        self.tracks[i], self.marks[i] = track, line
    end
    for i, line in ipairs(self.marks) do
        local value = values[i]
        line:SetShown(value ~= nil)
        if value then
            self.tracks[i]:SetMinMaxValues(0, max)
            self.tracks[i]:SetValue(value)
        end
    end
    Theme.Refresh(self)
end

-- opts.kind is the color the theme paints the fill in, one of Theme.Kinds(): energy, combo or duration. An unknown
-- kind errors here, at the caller. opts.text shows the value as text.
function ns.ui.Bar(parent, opts)
    local kind = Theme.Check("kind", opts.kind, "Bar")
    local bar = Mixin(CreateFrame("Frame", nil, parent), Bar)
    bar.kind = kind
    bar.marks, bar.tracks = {}, {}
    bar.status = CreateFrame("StatusBar", nil, bar)
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints(bar.status)
    bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    bar.border:SetAllPoints()
    bar.border:SetFrameLevel(bar.status:GetFrameLevel() + 2)
    if opts.text then
        bar.text = bar.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER")
    end
    Theme.Track(bar, "Bar")
    return bar
end
