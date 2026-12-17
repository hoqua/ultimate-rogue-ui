-- ActionButton: a secure button that casts, uses or runs a macro on click, in combat too. What it does is set by
-- attributes, which the client lets the addon change only out of combat. The button acts only while the feature that
-- made it is active: /click presses a hidden button too (Blizzard_ChatFrameBase/Shared/SlashCommands.lua:726-742), so
-- a stopped feature's button carries no attributes at all. The registry arms and disarms it through platform.Own.
-- Parts for skins: icon, count, cooldown, border, highlight.
local _, ns = ...

local Gate, Own = ns.platform.Gate, ns.platform.Own

-- By button: every attribute the feature set, with its last value, and whether the button carries them now.
-- Names are never dropped, so disarming clears every attribute the button was ever given.
local wanted, armed = {}, {}

local ActionButton = {}

-- attributes maps names to values, such as { type1 = "item", item1 = "item:8928", ["target-slot1"] = 16 }.
-- Applied now or after combat while the feature that made the button is active, and kept until it is otherwise.
-- false clears an attribute.
function ActionButton:SetAttributes(attributes)
    local own = wanted[self]
    for name, value in pairs(attributes) do own[name] = value end
    Gate.When("protected", function()
        if not armed[self] then return end
        for name in pairs(attributes) do self:SetAttribute(name, own[name]) end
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

-- Armed, the button carries every attribute the feature set; disarmed, none, so a click does nothing.
local function arm(button, on)
    Gate.When("protected", function()
        armed[button] = on
        for name, value in pairs(wanted[button]) do
            if on then button:SetAttribute(name, value) else button:SetAttribute(name, nil) end
        end
    end)
end

-- opts.name gives the button a global name starting with RogueUI, so a macro can /click it. 36 pixels square.
function ns.ui.ActionButton(parent, opts)
    assert(opts.name == nil or opts.name:find("^RogueUI"), "ActionButton name must start with RogueUI")
    local button = Mixin(CreateFrame("Button", opts.name, parent, "SecureActionButtonTemplate"), ActionButton)
    wanted[button], armed[button] = {}, false
    Own({
        Arm = function() arm(button, true) end,
        Disarm = function() arm(button, false) end,
    })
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
