-- Bar: a StatusBar with background, border and optional value text. Values go to the client untouched, so secret ones work.
local _, ns = ...

local Bar = {}

function Bar:SetRange(low, high)
    self.status:SetMinMaxValues(low, high)
end

function Bar:SetValue(value)
    self.status:SetValue(value)
    if self.text then self.text:SetText(value) end
end

-- opts.kind names the resource whose color the theme picks, such as "energy". opts.text shows the value as text.
function ns.ui.Bar(parent, opts)
    local bar = Mixin(CreateFrame("Frame", nil, parent), Bar)
    bar.kind = opts.kind
    bar.status = CreateFrame("StatusBar", nil, bar)
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints(bar.status)
    bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    bar.border:SetAllPoints()
    bar.border:SetFrameLevel(bar.status:GetFrameLevel() + 1)
    if opts.text then
        bar.text = bar.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER")
    end
    ns.ui.Theme.Track(bar, "Bar")
    return bar
end
