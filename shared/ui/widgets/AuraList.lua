-- AuraList: a row of aura icons that Lua fills with AuraData read out of combat, for picks the client's AuraContainer
-- refuses, such as chosen debuffs on the player (it never matches harmful auras on a friendly unit by spellID).
-- Its values must be plain: Lua counts the time left itself. It looks like AuraIcon, so every theme skins it as one.
-- Parts for skins: size ("normal" or "big"), buttons; each button has icon, cooldown, bar, barBackground,
-- border, text and count.
local _, ns = ...

local SIZES = { normal = 32, big = 56 }
local GAP = 2
local STEP = 0.1

-- The corner a row starts from and the direction button i moves in.
local GROW = {
    RIGHT = { point = "TOPLEFT", x = 1, y = 0 },
    LEFT = { point = "TOPRIGHT", x = -1, y = 0 },
    DOWN = { point = "TOPLEFT", x = 0, y = -1 },
    UP = { point = "BOTTOMLEFT", x = 0, y = 1 },
}

local function clock(left)
    if left >= 60 then return string.format("%dm", math.ceil(left / 60)) end
    return string.format("%d", math.ceil(left))
end

local function newButton(list, px)
    local button = CreateFrame("Frame", nil, list)
    button:SetSize(px, px)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.bar = CreateFrame("StatusBar", nil, button)
    button.barBackground = button.bar:CreateTexture(nil, "BACKGROUND")
    button.barBackground:SetAllPoints()
    button.border = CreateFrame("Frame", nil, button, "BackdropTemplate")
    button.border:SetFrameLevel(button:GetFrameLevel() + 3)
    button.text = button.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.count = button.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button:Hide()
    return button
end

local function tick(list, elapsed)
    list.wait = list.wait - elapsed
    if list.wait > 0 then return end
    list.wait = STEP
    local now = GetTime()
    for _, button in ipairs(list.buttons) do
        if button.expires then
            local left = math.max(button.expires - now, 0)
            button.bar:SetValue(left)
            button.text:SetText(clock(left))
        end
    end
end

local AuraList = {}

-- auras is a list of AuraData with plain values; the first max of them show. A permanent aura shows no timer.
function AuraList:SetAuras(auras)
    local timed = false
    for i, button in ipairs(self.buttons) do
        local aura = auras[i]
        button:SetShown(aura ~= nil)
        button.expires = aura and aura.expirationTime > 0 and aura.expirationTime or nil
        if aura then
            button.icon:SetTexture(aura.icon)
            button.count:SetText(aura.applications > 1 and aura.applications or "")
            button.text:SetText("")
            button.bar:SetShown(button.expires ~= nil)
            if button.expires then
                button.cooldown:SetCooldown(aura.expirationTime - aura.duration, aura.duration)
                button.bar:SetMinMaxValues(0, aura.duration)
                timed = true
            else
                button.cooldown:Clear()
            end
        end
    end
    self.wait = 0
    self:SetScript("OnUpdate", timed and tick or nil)
end

-- opts: size ("normal" or "big"), max (up to 10 icons), grow (RIGHT, LEFT, UP or DOWN). The widget is the size
-- of max icons, like AuraIcon's row.
function ns.ui.AuraList(parent, opts)
    local list = Mixin(CreateFrame("Frame", nil, parent), AuraList)
    list.size = opts.size or "normal"
    local px = assert(SIZES[list.size], "size must be normal or big")
    local max = opts.max or 1
    assert(max >= 1 and max <= 10, "max must be 1 to 10")
    local grow = assert(GROW[opts.grow or "RIGHT"], "grow must be RIGHT, LEFT, UP or DOWN")
    local length = max * px + (max - 1) * GAP
    if grow.x ~= 0 then list:SetSize(length, px) else list:SetSize(px, length) end
    list.buttons = {}
    for i = 1, max do
        local offset = (i - 1) * (px + GAP)
        list.buttons[i] = newButton(list, px)
        list.buttons[i]:SetPoint(grow.point, grow.x * offset, grow.y * offset)
    end
    ns.ui.Theme.Track(list, "AuraList")
    return list
end

for _, name in ipairs({ "blizzard", "minimal", "tech" }) do
    local theme = ns.ui.Theme.themes[name]
    theme.AuraList = function(list) theme.AuraIcon(list) end
end
