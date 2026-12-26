-- AuraIcon: auras shown by the client's own AuraContainer. AuraCover, further down: a frame drawn only while such
-- an aura is there.
-- The container reads the aura, secret or not, and fills the parts this file gives each of its buttons: icon,
-- cooldown swipe, duration bar, countdown text and stack count. No aura value ever reaches Lua.
-- Parts for skins: size ("normal" or "big"), buttons; each button has icon, cooldown, bar, barBackground, border, text
-- and count.
-- The client locks an aura button against the addon while auras are secret: in combat, encounters, keys and PvP
-- matches (DenyTaintedAccessWhenAurasAreSecret, Blizzard_AuraContainerShared.lua:107). So the widget frame and its
-- container are made at once. Normally buttons wait for "auraFrames". A live single slot can instead finish
-- its basic layout in initializeFrame before the lock. Re-skinning always waits for the gate.
local _, ns = ...

local Gate = ns.platform.Gate

local SIZES = { normal = 32, big = 56 }
local GAP = 2
-- The container builds aura buttons ten at a time. Up to ten, every button exists before the first fight.
local MAX = 10
local KEY = "UltimateRogueUI"
-- Between the icon and the caster's name under it.
local CASTER_GAP = 10

-- The name of whoever put the aura on, under the icon and as wide as it: the client sets the text from the aura's
-- casterGUID, your own name on your own aura, and hides a name it does not know (ApplyCasterName in
-- Blizzard_CustomAuraButton.lua). Lua never reads it, so a secret name works too.
local function casterLabel(widget, button)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetWordWrap(false)
    label:SetSize(SIZES[widget.size], 16)
    label:SetPoint("TOP", widget, "BOTTOM", 0, -CASTER_GAP)
    label:SetAlpha(widget.showCaster and 1 or 0)
    button:SetCasterName(label, { showRealmName = false })
    widget.caster = label
end

-- How a row of icons grows: the flow layout's axis, the corner it starts from and its growth directions.
local GROW = {
    RIGHT = { axis = "Horizontal", point = "TOPLEFT", h = "Right", v = "Down" },
    LEFT = { axis = "Horizontal", point = "TOPRIGHT", h = "Left", v = "Down" },
    DOWN = { axis = "Vertical", point = "TOPLEFT", h = "Right", v = "Down" },
    UP = { axis = "Vertical", point = "BOTTOMLEFT", h = "Right", v = "Up" },
}

-- Hands the client fontString for the aura button's countdown with options, its color keyed on the seconds left
-- through the theme's countdown curve (textColor, CustomAuraButtonDurationTextOptions in
-- AuraContainerUtilDocumentation.lua), so the client turns the time warn, then bad, secret or not. A client without
-- curves, or one that refuses the color, gets the plain countdown. For shared/ui widgets with aura buttons.
function ns.ui.SetCountdownText(button, fontString, options)
    local curve = ns.ui.Theme.CountdownCurve()
    local property = Enum.DurationTextBindingProperty and Enum.DurationTextBindingProperty.RemainingDuration
    if curve and property then
        local colored = { textColor = { curve = curve, property = property } }
        for key, value in pairs(options) do colored[key] = value end
        if pcall(button.SetDurationText, button, fontString, colored) then return end
    end
    button:SetDurationText(fontString, options)
end

-- Runs inside the container for each new button, before the client locks it
-- (Blizzard_AuraContainerFrameProviders.lua:76-86), so a slot's button is anchored here too.
local function build(widget, button)
    local px = SIZES[widget.size]
    button:SetSize(px, px)
    if widget.max == 1 then button:SetAllPoints(widget) end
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
    -- A plate can first appear mid-fight. Give its slot a usable layout inside initializeFrame, before
    -- the client locks the button. Theme.Track will apply the full skin when the gate opens.
    if widget.liveSlot and not Gate.Allows("auraFrames") then
        button.icon:SetAllPoints(button)
        button.cooldown:SetAllPoints(button)
        button.cooldown:SetHideCountdownNumbers(true)
        button.border:SetAllPoints(button)
        button.text:SetFontObject("NumberFontNormalLarge")
        button.text:SetPoint("CENTER", button, "CENTER")
        button.bar:SetAlpha(0)
    end
    if widget.hasCaster then casterLabel(widget, button) end
    button:SetIcon(button.icon)
    button:SetDurationCooldown(button.cooldown)
    button:SetDurationBar(button.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    ns.ui.SetCountdownText(button, button.text, {})
    button:SetApplicationCount(button.count, {})
    widget.buttons[#widget.buttons + 1] = button
end

-- A container refreshes on UNIT_AURA of its unit only, so on "target" or "focus" it keeps the old unit's auras after
-- the player picks another unit or none. Blizzard leaves the refresh to the addon (Blizzard_AuraContainer.lua:50-54).
-- Every container on those units is watched here; UpdateAllAuras only marks it dirty, so it is allowed in combat.
local REFRESH_ON = { PLAYER_TARGET_CHANGED = "target", PLAYER_FOCUS_CHANGED = "focus" }
local watched = setmetatable({}, { __mode = "k" })
local refresher = CreateFrame("Frame")
for event in pairs(REFRESH_ON) do refresher:RegisterEvent(event) end
refresher:SetScript("OnEvent", function(_, event)
    local unit = REFRESH_ON[event]
    for container in pairs(watched) do
        if container:GetUnit() == unit then container:UpdateAllAuras() end
    end
end)

-- For shared/ui widgets that make an AuraContainer: its unit may change under it.
function ns.ui.WatchAuraContainer(container)
    watched[container] = true
end

-- Whether frame holds aura buttons: a container from WatchAuraContainer stands in it, at any depth. What changes the
-- frame's scale reaches those buttons.
function ns.ui.HoldsAuras(frame)
    for container in pairs(watched) do
        local up = container
        while up do
            if up == frame then return true end
            up = up:GetParent()
        end
    end
    return false
end

local function newWidget(parent, size)
    local widget = CreateFrame("Frame", nil, parent)
    widget.size = size or "normal"
    assert(SIZES[widget.size], "size must be normal or big")
    widget.buttons = {}
    widget.container = CreateFrame("AuraContainer", nil, widget, "CustomAuraContainerTemplate")
    ns.ui.WatchAuraContainer(widget.container)
    return widget, SIZES[widget.size]
end

-- includeSpellIDs only admits helpful auras on friendly units and harmful auras on enemies; the client drops the rest
-- (AuraContainerUtil.CanApplyIdentityCandidateFilters, Blizzard_AuraContainerUtil.lua:52-111). So no container shows
-- an enemy's buff, such as a shapeshift form, by its spell.
local function candidateFilters(candidate, spellIDs)
    local filters = {}
    for key, value in pairs(candidate or {}) do filters[key] = value end
    if spellIDs then filters.includeSpellIDs = ns.data.Set(spellIDs) end
    return filters
end

-- The slot or row of buttons, made from the unit and candidate wished last.
local function addAuras(widget)
    local container = widget.container
    container:SetUnit(widget.unit)
    local options = {
        candidateFilters = candidateFilters(widget.candidate, widget.spellIDs),
        initializeFrame = function(button) build(widget, button) end,
    }
    if widget.max == 1 then
        container:AddAuraSlot(KEY, widget.filter, options)
    else
        options.maxFrameCount = widget.max
        options.layout = { elementSpacing = GAP }
        container:AddAuraGroup(KEY, widget.filter, options)
    end
    widget.built = true
end

-- Hands the wished unit, filter and candidate to the container. Before the buttons exist addAuras reads them instead.
local function sync(widget)
    if not widget.built then return end
    local container = widget.container
    container:SetUnit(widget.unit)
    local filters = candidateFilters(widget.candidate, widget.spellIDs)
    if widget.max == 1 then
        container:SetAuraSlotFilterString(KEY, widget.filter)
        container:SetAuraSlotCandidateFilters(KEY, filters)
    else
        container:SetAuraGroupCandidateFilters(KEY, filters)
    end
end

local AuraIcon = {}

-- After every skin: a live slot shows the bar its early layout hid, and a slot with a caster label keeps the time on
-- the middle, clear of the name under it.
local function finish(widget)
    if widget.liveSlot then widget.buttons[1].bar:SetAlpha(1) end
    if widget.hasCaster then
        local button = widget.buttons[1]
        button.text:ClearAllPoints()
        button.text:SetPoint("CENTER", button, "CENTER")
    end
end

-- The client owns the label's text and visibility. Change only its alpha while access is allowed.
function AuraIcon:SetCasterShown(shown)
    if self.showCaster == shown then return end
    self.showCaster = shown
    if not self.built then return end
    Gate.When("auraFrames", function()
        self.caster:SetAlpha(self.showCaster and 1 or 0)
    end)
end

-- Applied now, or after combat.
function AuraIcon:SetUnit(unit)
    self.unit = unit
    Gate.When("protected", function() sync(self) end)
end

-- Replaces a single slot's filter string, such as "HARMFUL|CROWD_CONTROL|PLAYER", now or after combat.
function AuraIcon:SetFilter(filter)
    assert(self.max == 1, "SetFilter: a single slot")
    self.filter = filter
    Gate.When("protected", function() sync(self) end)
end

-- Replaces the candidate filters, now or after combat; the spellIDs given at creation stay.
function AuraIcon:SetCandidate(candidate)
    self.candidate = candidate
    Gate.When("protected", function() sync(self) end)
end

-- How far the cover's clip reaches past the frame it covers on every side, so rounding never trims its edge.
local COVER_MARGIN = 2

-- AuraCover: a frame over another frame, drawn only while the client shows the unit an aura that the filter and the
-- candidate admit. Lua never learns whether one is there. The cover's AuraContainer clips its children and holds one
-- button with nothing on it. While an aura passes, the client lays the button out at the covered frame's size and
-- sizes the container to it. While none does, the container is one point at the centre (OnLayoutComplete in
-- Blizzard_CustomAuraContainer.lua, FlowLayoutMixin in AnchorUtil.lua). Put what shows on the returned frame. Its Show
-- and Hide stay Lua's in combat too: the client restricts only the aura buttons, not the container or its other
-- children. opts: unit, filter, candidate (candidateFilters or nil). Make it after the covered frame has its size.
function ns.ui.AuraCover(over, opts)
    local container = CreateFrame("AuraContainer", nil, over, "CustomAuraContainerTemplate")
    ns.ui.WatchAuraContainer(container)
    container:SetPoint("CENTER")
    container:SetClipsChildren(true)
    local width, height = over:GetSize()
    Gate.When("auraFrames", function()
        container:SetUnit(opts.unit)
        container:AddAuraGroup(KEY, opts.filter, {
            maxFrameCount = 1,
            candidateFilters = candidateFilters(opts.candidate),
            layout = { elementWidth = width + 2 * COVER_MARGIN, elementHeight = height + 2 * COVER_MARGIN },
            -- No tooltip of the aura over the covered frame.
            initializeFrame = function(button) button:EnableMouse(false) end,
        })
    end)
    local cover = CreateFrame("Frame", nil, container)
    cover:SetAllPoints(over)
    return cover
end

-- opts: unit, filter (such as "HARMFUL|PLAYER"), spellIDs (list or nil), candidate (candidateFilters or nil),
-- size ("normal" or "big"), max (1 for one aura, up to 10 for a row), grow (RIGHT, LEFT, UP or DOWN for a row).
-- Single slots: liveSlot for nameplates first seen while locked, and showCaster (boolean) for the client's caster name
-- under the icon, shown or not. Anchor the widget, never its buttons.
function ns.ui.AuraIcon(parent, opts)
    local widget, px = newWidget(parent, opts.size)
    Mixin(widget, AuraIcon)
    widget.max = opts.max or 1
    assert(widget.max >= 1 and widget.max <= MAX, "max must be 1 to " .. MAX)
    widget.unit, widget.filter, widget.spellIDs, widget.candidate = opts.unit, opts.filter, opts.spellIDs, opts.candidate
    local container = widget.container
    if widget.max == 1 then
        widget:SetSize(px, px)
        container:SetAllPoints()
    else
        local grow = assert(GROW[opts.grow or "RIGHT"], "grow must be RIGHT, LEFT, UP or DOWN")
        local length = widget.max * px + (widget.max - 1) * GAP
        if grow.axis == "Horizontal" then widget:SetSize(length, px) else widget:SetSize(px, length) end
        container:SetPoint(grow.point)
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis[grow.axis])
        container:SetFlowLayoutAnchorPoint(grow.point)
        container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[grow.h], AnchorUtil.FlowDirection[grow.v])
    end
    widget.hasCaster, widget.showCaster = opts.showCaster ~= nil and widget.max == 1, opts.showCaster
    widget.liveSlot = opts.liveSlot and widget.max == 1
    if widget.liveSlot then
        addAuras(widget)
    else
        Gate.When("auraFrames", function() addAuras(widget) end)
    end
    ns.ui.Theme.Track(widget, "AuraIcon", "auraFrames", finish)
    return widget
end
