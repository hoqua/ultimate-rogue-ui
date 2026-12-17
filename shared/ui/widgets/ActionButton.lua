-- ActionButton: a secure button that casts, uses or runs a macro on click, in combat too. What it does is set by
-- attributes, which the client lets the addon change only out of combat.
-- Parts for skins: icon, count, cooldown, border, highlight.
local _, ns = ...

local Gate = ns.platform.Gate

local ActionButton = {}

-- attributes maps names to values, such as { type1 = "item", item1 = "item:8928", ["target-slot1"] = 16 }.
-- Applied now, or after combat. false clears an attribute.
function ActionButton:SetAttributes(attributes)
    Gate.When("protected", function()
        for name, value in pairs(attributes) do self:SetAttribute(name, value) end
    end)
end

function ActionButton:SetIcon(texture)
    self.icon:SetTexture(texture)
end

-- count may be secret; nil clears it.
function ActionButton:SetCount(count)
    self.count:SetText(count)
end

function ActionButton:SetCooldown(start, duration)
    self.cooldown:SetCooldown(start, duration)
end

-- opts.name gives the button a global name starting with RogueUI, so a macro can /click it. 36 pixels square.
function ns.ui.ActionButton(parent, opts)
    assert(opts.name == nil or opts.name:find("^RogueUI"), "ActionButton name must start with RogueUI")
    local button = Mixin(CreateFrame("Button", opts.name, parent, "SecureActionButtonTemplate"), ActionButton)
    -- With both, the template acts once, on press or release, as the ActionButtonUseKeyDown setting says.
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetSize(36, 36)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.border = CreateFrame("Frame", nil, button, "BackdropTemplate")
    button.border:SetFrameLevel(button.cooldown:GetFrameLevel() + 1)
    button.count = button.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
    ns.ui.Theme.Track(button, "ActionButton", "protected")
    return button
end
