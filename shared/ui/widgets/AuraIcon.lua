-- AuraIcon and EnchantIcon: auras and weapon enchantments shown by the client's own AuraContainer.
-- The container reads the aura, secret or not, and fills the parts this file gives each of its buttons: icon,
-- cooldown swipe, duration bar, countdown text and stack count. No aura value ever reaches Lua.
-- Parts for skins: size ("normal" or "big"), shape ("square" or "round"), buttons; each button has icon, cooldown,
-- bar, barBackground, border, text and count. A round widget is shaped by the widget itself after every skin, the same
-- in every theme: a skin draws no square frame or glow around a round one.
-- The client locks an aura button against the addon while auras are secret: in combat, encounters, keys and PvP
-- matches (DenyTaintedAccessWhenAurasAreSecret, Blizzard_AuraContainerShared.lua:107). So the widget frame and its
-- container are made at once. Normally buttons wait for "auraFrames". A live single slot can instead finish
-- its basic layout in initializeFrame before the lock. Re-skinning always waits for the gate.
local _, ns = ...

local Gate = ns.platform.Gate

local SIZES = { normal = 32, big = 56 }
local SHAPES = { square = true, round = true }
-- A white disc on black in a square; as a mask it leaves the circle the square holds, as a swipe it sweeps round.
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GAP = 2
-- The container builds aura buttons ten at a time. Up to ten, every button exists before the first fight.
local MAX = 10
local KEY = "RogueUI"
local OWN = "RogueUIPlayerCaster"

-- DefaultAuraCompare puts the player's auras first. A second, text-only slot for the player's
-- spells can therefore replace the native caster name with "You" exactly while that CC is present.
-- Neither label is ever read by Lua. No cast estimate survives a miss, break or change of unit.
local function casterLabel(widget, button, own)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local gap = widget.shape == "round" and 4 or 10
    label:SetWordWrap(false)
    if own then
        button:SetSize(88, 16)
        button:SetPoint("TOP", widget, "BOTTOM", 0, -gap)
        label:SetAllPoints(button)
        button:SetFrameLevel(widget.container:GetFrameLevel() + 2)
        local back = button:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(button)
        back:SetColorTexture(0.04, 0.04, 0.04, 1)
        label:SetText("You")
    else
        label:SetSize(88, 16)
        label:SetPoint("TOP", widget, "BOTTOM", 0, -gap)
        label:SetAlpha(widget.showCaster and 1 or 0)
        button:SetCasterName(label, { showRealmName = false })
        widget.caster = label
    end
end

-- How a row of icons grows: the flow layout's axis, the corner it starts from and its growth directions.
local GROW = {
    RIGHT = { axis = "Horizontal", point = "TOPLEFT", h = "Right", v = "Down" },
    LEFT = { axis = "Horizontal", point = "TOPRIGHT", h = "Left", v = "Down" },
    DOWN = { axis = "Vertical", point = "TOPLEFT", h = "Right", v = "Down" },
    UP = { axis = "Vertical", point = "BOTTOMLEFT", h = "Right", v = "Up" },
}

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
    -- The icon has no secret aspect but its file (Blizzard_CustomAuraButton.lua:243-249), so a mask added before the
    -- client locks the button stays.
    if widget.shape == "round" then
        local mask = button:CreateMaskTexture()
        mask:SetAllPoints()
        mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        button.icon:AddMaskTexture(mask)
    end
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
    if widget.playerSpells then casterLabel(widget, button, false) end
    button:SetIcon(button.icon)
    button:SetDurationCooldown(button.cooldown)
    button:SetDurationBar(button.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    button:SetDurationText(button.text, {})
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

local function newWidget(parent, size)
    local widget = CreateFrame("Frame", nil, parent)
    widget.size = size or "normal"
    assert(SIZES[widget.size], "size must be normal or big")
    widget.buttons = {}
    widget.container = CreateFrame("AuraContainer", nil, widget, "CustomAuraContainerTemplate")
    ns.ui.WatchAuraContainer(widget.container)
    return widget, SIZES[widget.size]
end

-- includeSpellIDs only admits helpful auras on friendly units and harmful auras on enemies; the client drops the rest.
local function candidateFilters(candidate, spellIDs)
    local filters = {}
    for key, value in pairs(candidate or {}) do filters[key] = value end
    if spellIDs then filters.includeSpellIDs = ns.data.Set(spellIDs) end
    return filters
end

-- The slot or row of buttons, made from the unit and candidate wished last.
local function addAuras(widget, filter)
    local container = widget.container
    container:SetUnit(widget.unit)
    local options = {
        candidateFilters = candidateFilters(widget.candidate, widget.spellIDs),
        initializeFrame = function(button) build(widget, button) end,
    }
    if widget.max == 1 then
        container:AddAuraSlot(KEY, filter, options)
        if widget.playerSpells then
            container:AddAuraSlot(OWN, filter, {
                candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = widget.playerSpells },
                initializeFrame = function(button) casterLabel(widget, button, true) end,
            })
            container:SetAuraSlotEnabled(OWN, widget.showCaster)
        end
    else
        options.maxFrameCount = widget.max
        options.layout = { elementSpacing = GAP }
        container:AddAuraGroup(KEY, filter, options)
    end
    widget.built = true
end

-- Hands the wished unit and candidate to the container. Before the buttons exist addAuras reads them instead.
local function sync(widget)
    if not widget.built then return end
    local container = widget.container
    container:SetUnit(widget.unit)
    local filters = candidateFilters(widget.candidate, widget.spellIDs)
    if widget.max == 1 then
        container:SetAuraSlotCandidateFilters(KEY, filters)
    else
        container:SetAuraGroupCandidateFilters(KEY, filters)
    end
end

local AuraIcon = {}

-- After every skin, a round widget's buttons: the icon, cropped as the theme crops it, fills the circle the button
-- holds; the swipe sweeps round over it; no square border and no bar under it; the time on the middle.
local function shape(widget)
    if widget.liveSlot then widget.buttons[1].bar:SetAlpha(1) end
    if widget.playerSpells and widget.shape ~= "round" then
        local button = widget.buttons[1]
        button.text:ClearAllPoints()
        button.text:SetPoint("CENTER", button, "CENTER")
    end
    if widget.shape ~= "round" then return end
    for _, button in ipairs(widget.buttons) do
        button.icon:ClearAllPoints()
        button.icon:SetAllPoints(button)
        button.cooldown:ClearAllPoints()
        button.cooldown:SetAllPoints(button)
        button.cooldown:SetSwipeTexture(ROUND)
        button.cooldown:SetUseCircularEdge(true)
        button.cooldown:SetDrawSwipe(true)
        button.cooldown:SetDrawEdge(false)
        ns.ui.Theme.Backdrop(button.border, nil)
        button.border:ClearAllPoints()
        button.border:SetAllPoints(button)
        button.bar:SetAlpha(0)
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
        self.container:SetAuraSlotEnabled(OWN, self.showCaster)
    end)
end

-- Applied now, or after combat.
function AuraIcon:SetUnit(unit)
    self.unit = unit
    Gate.When("protected", function() sync(self) end)
end

-- Replaces the candidate filters, now or after combat; the spellIDs given at creation stay.
function AuraIcon:SetCandidate(candidate)
    self.candidate = candidate
    Gate.When("protected", function() sync(self) end)
end

-- opts: unit, filter (such as "HARMFUL|PLAYER"), spellIDs (list or nil), candidate (candidateFilters or nil),
-- size ("normal" or "big"), shape ("square", the default, or "round", for one aura over a round portrait), max (1
-- for one aura, up to 10 for a row), grow (RIGHT, LEFT, UP or DOWN for a row).
-- Single slots: liveSlot for nameplates first seen while locked, playerSpells (set) and showCaster (boolean)
-- for a native caster label with "You" on the player's spells. Anchor the widget, never its buttons.
function ns.ui.AuraIcon(parent, opts)
    local widget, px = newWidget(parent, opts.size)
    Mixin(widget, AuraIcon)
    widget.max = opts.max or 1
    assert(widget.max >= 1 and widget.max <= MAX, "max must be 1 to " .. MAX)
    widget.unit, widget.spellIDs, widget.candidate = opts.unit, opts.spellIDs, opts.candidate
    widget.shape = opts.shape or "square"
    assert(SHAPES[widget.shape], "shape must be square or round")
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
    widget.playerSpells, widget.showCaster = opts.playerSpells, opts.showCaster
    widget.liveSlot = opts.liveSlot and widget.max == 1
    if widget.liveSlot then
        addAuras(widget, opts.filter)
    else
        Gate.When("auraFrames", function() addAuras(widget, opts.filter) end)
    end
    ns.ui.Theme.Track(widget, "AuraIcon", "auraFrames", shape)
    return widget
end

-- The temporary enchantment on a weapon, such as a poison: its icon, time left and charges, in combat too.
-- opts.slot is "MainHand" or "OffHand"; opts.size as for AuraIcon. Its button comes like AuraIcon's.
function ns.ui.EnchantIcon(parent, opts)
    local widget, px = newWidget(parent, opts.size)
    local slot = assert(AuraContainerItemEnchantmentSlot[opts.slot], "slot must be MainHand or OffHand")
    widget:SetSize(px, px)
    widget.container:SetUnit("player")
    widget.container:SetPoint("TOPLEFT")
    Gate.When("auraFrames", function()
        widget.container:AddItemEnchantment(slot, {
            initializeFrame = function(button) build(widget, button) end,
        })
    end)
    ns.ui.Theme.Track(widget, "AuraIcon", "auraFrames")
    return widget
end
