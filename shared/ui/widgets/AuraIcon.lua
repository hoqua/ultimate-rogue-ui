-- AuraIcon and EnchantIcon: auras and weapon enchantments shown by the client's own AuraContainer.
-- The container reads the aura, secret or not, and fills the parts this file gives each of its buttons: icon,
-- cooldown swipe, duration bar, countdown text and stack count. No aura value ever reaches Lua.
-- Parts for skins: size ("normal" or "big"), buttons; each button has icon, cooldown, bar, barBackground,
-- border, text and count. The client locks aura buttons in combat, so these widgets restyle out of combat.
local _, ns = ...

local Combat = ns.platform.Combat

local SIZES = { normal = 32, big = 56 }
local GAP = 2
-- The container builds aura buttons ten at a time. Up to ten, every button exists before the first fight.
local MAX = 10
local KEY = "RogueUI"

-- How a row of icons grows: the flow layout's axis, the corner it starts from and its growth directions.
local GROW = {
    RIGHT = { axis = "Horizontal", point = "TOPLEFT", h = "Right", v = "Down" },
    LEFT = { axis = "Horizontal", point = "TOPRIGHT", h = "Left", v = "Down" },
    DOWN = { axis = "Vertical", point = "TOPLEFT", h = "Right", v = "Down" },
    UP = { axis = "Vertical", point = "BOTTOMLEFT", h = "Right", v = "Up" },
}

-- Runs inside the container for each new button, while the button is still open to the addon.
local function build(widget, button)
    local px = SIZES[widget.size]
    button:SetSize(px, px)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.bar = CreateFrame("StatusBar", nil, button)
    button.barBackground = button.bar:CreateTexture(nil, "BACKGROUND")
    button.barBackground:SetAllPoints()
    -- Above the swipe, so the text stays readable.
    button.border = CreateFrame("Frame", nil, button, "BackdropTemplate")
    button.border:SetFrameLevel(button:GetFrameLevel() + 3)
    button.text = button.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.count = button.border:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button:SetIcon(button.icon)
    button:SetDurationCooldown(button.cooldown)
    button:SetDurationBar(button.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    button:SetDurationText(button.text, {})
    button:SetApplicationCount(button.count, {})
    widget.buttons[#widget.buttons + 1] = button
end

local function newWidget(parent, size)
    local widget = CreateFrame("Frame", nil, parent)
    widget.size = size or "normal"
    assert(SIZES[widget.size], "size must be normal or big")
    widget.buttons = {}
    widget.container = CreateFrame("AuraContainer", nil, widget, "CustomAuraContainerTemplate")
    return widget, SIZES[widget.size]
end

-- includeSpellIDs only admits helpful auras on friendly units and harmful auras on enemies; the client drops the rest.
local function candidateFilters(candidate, spellIDs)
    local filters = {}
    for key, value in pairs(candidate or {}) do filters[key] = value end
    if spellIDs then filters.includeSpellIDs = ns.data.Set(spellIDs) end
    return filters
end

local AuraIcon = {}

function AuraIcon:SetUnit(unit)
    Combat.Run(function() self.container:SetUnit(unit) end)
end

-- Replaces the candidate filters; the spellIDs given at creation stay.
function AuraIcon:SetCandidate(candidate)
    Combat.Run(function()
        local filters = candidateFilters(candidate, self.spellIDs)
        if self.max == 1 then
            self.container:SetAuraSlotCandidateFilters(KEY, filters)
        else
            self.container:SetAuraGroupCandidateFilters(KEY, filters)
        end
    end)
end

-- opts: unit, filter (such as "HARMFUL|PLAYER"), spellIDs (list or nil), candidate (candidateFilters or nil),
-- size ("normal" or "big"), max (1 for one aura, up to 10 for a row), grow (RIGHT, LEFT, UP or DOWN for a row).
-- The widget is the size of max icons; anchor it like any frame. Build it out of combat, as OnEnable runs.
function ns.ui.AuraIcon(parent, opts)
    local widget, px = newWidget(parent, opts.size)
    Mixin(widget, AuraIcon)
    widget.max = opts.max or 1
    assert(widget.max >= 1 and widget.max <= MAX, "max must be 1 to " .. MAX)
    widget.spellIDs = opts.spellIDs
    local container = widget.container
    container:SetUnit(opts.unit)
    local options = {
        candidateFilters = candidateFilters(opts.candidate, opts.spellIDs),
        initializeFrame = function(button) build(widget, button) end,
    }
    if widget.max == 1 then
        widget:SetSize(px, px)
        container:SetAllPoints()
        container:AddAuraSlot(KEY, opts.filter, options):SetAllPoints(widget)
    else
        local grow = assert(GROW[opts.grow or "RIGHT"], "grow must be RIGHT, LEFT, UP or DOWN")
        local length = widget.max * px + (widget.max - 1) * GAP
        if grow.axis == "Horizontal" then widget:SetSize(length, px) else widget:SetSize(px, length) end
        container:SetPoint(grow.point)
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis[grow.axis])
        container:SetFlowLayoutAnchorPoint(grow.point)
        container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[grow.h], AnchorUtil.FlowDirection[grow.v])
        options.maxFrameCount = widget.max
        options.layout = { elementSpacing = GAP }
        container:AddAuraGroup(KEY, opts.filter, options)
    end
    ns.ui.Theme.Track(widget, "AuraIcon", true)
    return widget
end

-- The temporary enchantment on a weapon, such as a poison: its icon, time left and charges, in combat too.
-- opts.slot is "MainHand" or "OffHand"; opts.size as for AuraIcon.
function ns.ui.EnchantIcon(parent, opts)
    local widget, px = newWidget(parent, opts.size)
    local slot = assert(AuraContainerItemEnchantmentSlot[opts.slot], "slot must be MainHand or OffHand")
    widget:SetSize(px, px)
    widget.container:SetUnit("player")
    widget.container:SetPoint("TOPLEFT")
    widget.container:AddItemEnchantment(slot, {
        initializeFrame = function(button) build(widget, button) end,
    })
    ns.ui.Theme.Track(widget, "AuraIcon", true)
    return widget
end
