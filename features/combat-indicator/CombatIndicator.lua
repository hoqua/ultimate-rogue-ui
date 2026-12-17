-- Sap Helper: two marks on an enemy's nameplate. Crossed-out Sap: the enemy is in combat, so Sap and Distract fail
-- now. Skull: a creature type or form that can never be Sapped, in combat or not.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret
local Nameplates = ui.anchors.Nameplates

local GAP = 2
-- INV_Misc_Bone_Skull_02 (Forever's AzerothGPS_WGIcons/IconNames.lua).
local SKULL = 237274

local CombatIndicator = platform.Feature("combat-indicator", {
    title = "Sap Helper",
    icon = { spell = data.spells.sap[1] },
    description = "Crossed-out Sap: the enemy is in combat, so Sap and Distract fail now. A skull: a creature type"
        .. " or form you can never Sap.",
    defaults = {
        enabled = true,
        side = "LEFT",
        attackableOnly = true,
        size = 16,
    },
    options = {
        { key = "side", kind = "select", label = "Nameplate side", values = {
            { value = "LEFT", label = "Left" },
            { value = "RIGHT", label = "Right" },
            { value = "TOP", label = "Top" },
        } },
        { key = "attackableOnly", kind = "toggle", label = "Only on units you can attack" },
        { key = "size", kind = "range", label = "Icon size", min = 10, max = 40, step = 1 },
    },
})

-- By token: { combat, skull }, the skull made the first time a unit on that token needs it.
local marks, onScreen = {}, {}
local settings, events, plates

-- A known type Sap does not work on. An unknown, secret or refused type says nothing.
local function never(unit)
    local ok, _, id = pcall(UnitCreatureType, unit)
    return ok and not Secret.Is(id) and type(id) == "number" and id > 0 and not data.sapCreatureTypes[id]
end

-- A unit whose attackability the client will not say gets the marks.
local function wanted(unit)
    if not settings.attackableOnly then return true end
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok or Secret.Is(attackable) then return true end
    return attackable
end

local function hide(pair)
    pair.combat:Hide()
    if pair.skull then pair.skull:Hide() end
end

local function newPair()
    return { combat = ui.Indicator(UIParent, { icon = C_Spell.GetSpellTexture(data.spells.sap[1]), crossed = true }) }
end

-- The skull sits next to the bar and the combat mark beyond it. Only the client knows whether the combat mark shows.
local function show(unit)
    local pair = marks[unit] or newPair()
    marks[unit] = pair
    local combat, size, side = pair.combat, settings.size, settings.side
    combat:SetSize(size, size)
    if not wanted(unit) then return hide(pair) end

    local offset = GAP
    if never(unit) then
        local skull = pair.skull or ui.Indicator(UIParent, { icon = SKULL })
        pair.skull = skull
        skull:SetSize(size, size)
        skull:SetActive(true)
        if Nameplates.Attach(skull, unit, side, GAP) then offset = size + 2 * GAP end
    elseif pair.skull then
        pair.skull:Hide()
    end
    if Nameplates.Attach(combat, unit, side, offset) then
        local ok, flag = pcall(UnitAffectingCombat, unit)
        combat:SetActive(ok and flag)
    end
end

local function changed(unit)
    if onScreen[unit] then show(unit) end
end

function CombatIndicator:OnEnable(db)
    self:OnSettings(db)
    plates = Nameplates.Watch({
        added = function(unit)
            onScreen[unit] = true
            show(unit)
        end,
        removed = function(unit)
            onScreen[unit] = nil
            hide(marks[unit])
        end,
    })
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed, UNIT_MODEL_CHANGED = changed })
end

function CombatIndicator:OnSettings(db)
    settings = db
    for unit in pairs(onScreen) do show(unit) end
end

function CombatIndicator:OnDisable()
    if plates then plates.Stop() end
    if events then events.Stop() end
    for _, pair in pairs(marks) do hide(pair) end
    onScreen = {}
end
