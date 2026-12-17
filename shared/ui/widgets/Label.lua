-- Label: one line of text whose font comes from the theme and whose color comes from its tone.
-- Parts for skins: text, size. A skin sets the font; the label paints its tone in the theme's tone colors itself,
-- after every skin, so no skin keeps another theme's color.
local _, ns = ...

local Theme = ns.ui.Theme

local Label = {}

-- The tone's color in the theme the label wears; nothing before its first skin.
local function paint(label)
    if label.palette then label.text:SetTextColor(unpack(label.palette[label.tone])) end
end

-- After every skin: the tone colors of the theme that skinned it.
local function derive(label, theme)
    label.palette = theme.tones
    paint(label)
end

function Label:SetText(text)
    self.text:SetText(text)
end

-- tone is one of Theme.Tones(): normal, good, warn or bad. An unknown tone errors here, at the caller.
function Label:SetTone(tone)
    self.tone = Theme.Check("tone", tone, "Label:SetTone")
    paint(self)
end

-- opts.size is "normal" or "big". The frame is a 1x1 point and the text is centred on it.
function ns.ui.Label(parent, opts)
    local label = Mixin(CreateFrame("Frame", nil, parent), Label)
    label.size = opts.size or "normal"
    label.tone = "normal"
    label.text = label:CreateFontString(nil, "OVERLAY")
    label.text:SetPoint("CENTER")
    label:SetSize(1, 1)
    Theme.Track(label, "Label", nil, derive)
    return label
end
