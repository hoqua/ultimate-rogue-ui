-- Label: one line of text whose font comes from the theme and whose color comes from its tone.
-- Parts for skins: text. A skin sets the font and label.palette = { normal, good, warn, bad }, each { r, g, b }.
local _, ns = ...

local Label = {}

function Label:SetText(text)
    self.text:SetText(text)
end

-- tone is "normal", "good", "warn" or "bad".
function Label:SetTone(tone)
    self.tone = tone
    self.text:SetTextColor(unpack(self.palette[tone]))
end

-- opts.size is "normal" or "big". The frame is a 1x1 point and the text is centred on it.
function ns.ui.Label(parent, opts)
    local label = Mixin(CreateFrame("Frame", nil, parent), Label)
    label.size = opts.size or "normal"
    label.tone = "normal"
    label.text = label:CreateFontString(nil, "OVERLAY")
    label.text:SetPoint("CENTER")
    label:SetSize(1, 1)
    ns.ui.Theme.Track(label, "Label")
    return label
end
