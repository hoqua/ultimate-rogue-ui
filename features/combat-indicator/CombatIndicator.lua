-- Sap Check: a mark beside each enemy nameplate whenever Sap cannot land on that unit. By default the mark is Sap's
-- icon crossed out, and it shows for every reason the client tells plainly; the crossed swords of the older combat
-- indicator show for combat alone, as they always did.
-- Each reason reads only where the client answers plainly and counts as false otherwise, so a secret never errors
-- here. The combat flag alone may stay secret: the indicator takes it as it is, so it is the last word.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish
local Nameplates = ui.anchors.Nameplates

local GAP = 2
local CATEGORY = Diminish.Category(data.spells.sap[1])
-- While a DR window is open, how often the plates are checked for a window that closed.
local TICK = 1

-- The marks a plate can wear: its icon, asked when the mark shows, whether a slash crosses it, and the reasons besides
-- combat that show it.
local MARKS = {
    sap = { icon = function() return C_Spell.GetSpellTexture(data.spells.sap[1]) end, crossed = true,
        reasons = { "creature", "immune" } },
    -- Interface\Icons\Ability_DualWield.
    swords = { icon = function() return 132147 end, crossed = false, reasons = {} },
}

local CombatIndicator = platform.Feature("combat-indicator", {
    title = "Sap Check",
    icon = { spell = data.spells.sap[1] },
    description = "Sap fails on an enemy in combat, on a player your Saps and Gouges left immune, and on anything but a"
        .. " Humanoid, a druid in animal form too; Distract does not turn an enemy in combat. A crossed-out Sap beside"
        .. " the nameplate marks every enemy you cannot Sap now, so you pick one that will sleep. Crossed swords mark"
        .. " combat alone: no Sap, no Distract.",
    defaults = {
        enabled = true,
        mark = "sap",
        side = "LEFT",
        attackableOnly = true,
        size = 16,
    },
    options = {
        { key = "mark", kind = "select", label = "Icon", values = {
            { value = "sap", label = "Crossed-out Sap: can't Sap" },
            { value = "swords", label = "Crossed swords: in combat only" },
        } },
        { key = "side", kind = "select", label = "Nameplate side", values = {
            { value = "LEFT", label = "Left" },
            { value = "RIGHT", label = "Right" },
            { value = "TOP", label = "Top" },
        } },
        { key = "attackableOnly", kind = "toggle", label = "Only on units you can attack" },
        { key = "size", kind = "range", label = "Icon size", min = 10, max = 40, step = 1 },
    },
})

-- One indicator per nameplate unit token, reused as plates come and go; onScreen holds the tokens with a plate now.
local indicators, onScreen = {}, {}
local settings, events, casts, plates, tracker, ticker

-- Why Sap cannot land on a unit, besides combat: true only when the client says so plainly.
local REASONS = {
    -- Sap works on Humanoids alone (ns.data.sapCreatureTypes). A type the client keeps secret or does not give says
    -- nothing.
    creature = function(unit)
        local ok, _, id = pcall(UnitCreatureType, unit)
        if not ok or Secret.Is(id) or type(id) ~= "number" then return false end
        return not data.sapCreatureTypes[id]
    end,
    -- Your own Saps and Gouges on this player left it immune: the next Sap lands nothing. Mobs have no DR.
    immune = function(unit)
        local key = Diminish.Key(unit, false)
        return key ~= nil and tracker:Share(key, CATEGORY, GetTime()) == 0
    end,
}

-- Whether the mark shows on unit: a reason that reads true, or else the combat flag, plain or secret. A flag the
-- client refuses says nothing.
local function blocked(unit, mark)
    for _, reason in ipairs(mark.reasons) do
        if REASONS[reason](unit) then return true end
    end
    local ok, flag = pcall(UnitAffectingCombat, unit)
    return ok and flag
end

-- A unit whose attackability the client will not say gets the indicator.
local function wanted(unit)
    if not settings.attackableOnly then return true end
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok or Secret.Is(attackable) then return true end
    return attackable
end

local function show(unit)
    local mark = MARKS[settings.mark]
    local indicator = indicators[unit] or ui.Indicator(UIParent, {})
    indicators[unit] = indicator
    indicator:SetIcon(mark.icon())
    indicator:SetCrossed(mark.crossed)
    indicator:SetSize(settings.size, settings.size)
    if wanted(unit) and Nameplates.Attach(indicator, unit, settings.side, GAP) then
        indicator:SetActive(blocked(unit, mark))
    else
        indicator:Hide()
    end
end

local function changed(unit)
    if onScreen[unit] then show(unit) end
end

local function showAll()
    for unit in pairs(onScreen) do show(unit) end
end

-- Until every DR window has closed, the plates are checked again each TICK, so a player leaves immunity on time.
local function tick()
    if tracker:Expire(GetTime()) then return showAll() end
    ticker:Cancel()
    ticker = nil
    showAll()
end

-- Every Sap and Gouge of yours on the target counts towards its DR. A secret spell ID cannot be told from any other.
local function onCast(_, _, spellID)
    if Secret.Is(spellID) or Diminish.Category(spellID) ~= CATEGORY then return end
    local key = Diminish.Key("target", false)
    if not key then return end
    tracker:Apply(key, spellID, GetTime())
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    showAll()
end

function CombatIndicator:OnEnable(db)
    tracker = Diminish.Tracker()
    self:OnSettings(db)
    plates = Nameplates.Watch({
        added = function(unit)
            onScreen[unit] = true
            show(unit)
        end,
        removed = function(unit)
            onScreen[unit] = nil
            indicators[unit]:Hide()
        end,
    })
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed })
    casts = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast }, "player")
end

function CombatIndicator:OnSettings(db)
    settings = db
    showAll()
end

function CombatIndicator:OnDisable()
    if plates then plates.Stop() end
    if events then events.Stop() end
    if casts then casts.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    for _, indicator in pairs(indicators) do indicator:Hide() end
    onScreen = {}
end
