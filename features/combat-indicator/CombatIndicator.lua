-- Sap Helper: combat blocks Sap and Distract. A separate mark warns about Sap alone, even during combat.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish
local Nameplates = ui.anchors.Nameplates

local GAP = 2
local CATEGORY = Diminish.Category(data.spells.sap[1])
-- While a DR window is open, how often the plates are checked for a window that closed.
local TICK = 1

-- Ability_DualWield, INV_Misc_Bone_Skull_02 and INV_Misc_PocketWatch_01 (Forever's AzerothGPS_WGIcons/IconNames.lua).
local SWORDS, SKULL, WATCH = 132147, 237274, 134376

local CombatIndicator = platform.Feature("combat-indicator", {
    title = "Sap Helper",
    icon = { spell = data.spells.sap[1] },
    description = "Crossed-out Sap or swords mean combat blocks Sap and Distract. A skull marks a creature type"
        .. " or form you can never Sap. A watch shows estimated immunity from your Saps and Gouges.",
    defaults = {
        enabled = true,
        mark = "sap",
        side = "LEFT",
        attackableOnly = true,
        size = 16,
    },
    options = {
        { key = "mark", kind = "select", label = "Combat icon", values = {
            { value = "sap", label = "Crossed-out Sap" },
            { value = "swords", label = "Crossed swords" },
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

-- One combat indicator per token, with a second icon only when a Sap-specific warning is needed.
local indicators, onScreen = {}, {}
local settings, events, casts, plates, tracker, ticker

-- A known incompatible form takes precedence over DR. Unknown types say nothing about eligibility.
local function sapWarning(unit)
    local ok, _, id = pcall(UnitCreatureType, unit)
    if ok and not Secret.Is(id) and type(id) == "number" and id > 0 and not data.sapCreatureTypes[id] then
        return SKULL
    end
    if ticker then
        local key = Diminish.Key(unit, false)
        if key and tracker:Share(key, CATEGORY, GetTime()) == 0 then return WATCH end
    end
end

-- A unit whose attackability the client will not say gets the indicator.
local function wanted(unit)
    if not settings.attackableOnly then return true end
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok or Secret.Is(attackable) then return true end
    return attackable
end

local function hide(pair)
    pair.combat:Hide()
    if pair.warning then pair.warning:Hide() end
end

local function show(unit)
    local pair = indicators[unit] or { combat = ui.Indicator(UIParent, {}) }
    indicators[unit] = pair
    local combat, size, side = pair.combat, settings.size, settings.side
    local crossed = settings.mark == "sap"
    combat:SetIcon(crossed and C_Spell.GetSpellTexture(data.spells.sap[1]) or SWORDS)
    combat:SetCrossed(crossed)
    combat:SetSize(size, size)
    if not wanted(unit) then return hide(pair) end

    -- Keep the warning next to the bar. Only the client knows whether the outer combat icon is visible.
    local offset = GAP
    local texture = sapWarning(unit)
    if texture then
        local warning = pair.warning or ui.Indicator(UIParent, {})
        pair.warning = warning
        warning:SetIcon(texture)
        warning:SetSize(size, size)
        warning:SetActive(true)
        if Nameplates.Attach(warning, unit, side, GAP) then offset = size + 2 * GAP end
    elseif pair.warning then
        pair.warning:Hide()
    end
    if Nameplates.Attach(combat, unit, side, offset) then
        local ok, flag = pcall(UnitAffectingCombat, unit)
        combat:SetActive(ok and flag)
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
            hide(indicators[unit])
        end,
    })
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed, UNIT_MODEL_CHANGED = changed })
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
    for _, pair in pairs(indicators) do hide(pair) end
    onScreen = {}
end
