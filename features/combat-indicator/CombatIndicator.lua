-- Sap Helper: two marks on an enemy's nameplate. Crossed-out Sap: the enemy is in combat, so Sap and Distract fail
-- now. Skull: no Humanoid, so never Sapped while it stays so, in combat or not: a creature of another type, or a player
-- in an animal form. A rogue who has not learned Sap yet sees neither.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret
local Nameplates = ui.anchors.Nameplates

-- In the row of marks beside the health bar: Pick Pocket's mark (1) next to the bar, then the skull and the combat mark,
-- whose alpha the client sets, so a mark Lua knows is out leaves the row and the combat mark, last, never leaves a gap.
-- GAP pixels apart, as the marks' borders may touch.
local SKULL_ORDER, COMBAT_ORDER, GAP = 2, 3, 2
-- INV_Misc_Bone_Skull_02 (Forever's AzerothGPS_WGIcons/IconNames.lua).
local SKULL = 237274
-- How often the combat flag of every shown mark is read again while plates are on screen. A guard, not a proven fix:
-- neither the client's source nor its API documentation says UNIT_FLAGS comes when another unit's combat flag turns.
-- The mark used to change only on it, on a new plate or on the rogue's own combat, so in a battleground, where the
-- rogue waits out of combat while enemies fight his allies, it could keep the flag read when the plate appeared.
-- Plater reads the flag on its own tick as well (Plater.NameplateTick in Plater.lua).
local REREAD = 0.25

local CombatIndicator = platform.Feature("combat-indicator", {
    title = "Sap Helper",
    tab = "on-enemies",
    icon = { file = "Interface\\Icons\\INV_Misc_Bone_Skull_02" },
    description = "Marks enemies you cannot Sap now or ever, so you do not open on them in vain.",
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

-- By token: { combat, skull, form }, the skull made the first time a unit on that token needs it; form is whether the
-- player on it was last read in an animal form.
local marks, onScreen = {}, {}
local settings, events, plates, gate, ticker

-- Whether Sap takes unit's creature type: by its ID, or by its name where the client gives a name alone. nil for a
-- secret, refused or empty answer, which says nothing.
local function sapType(unit)
    local ok, name, id = pcall(UnitCreatureType, unit)
    if not ok or Secret.Is(name) or Secret.Is(id) then return nil end
    if type(id) == "number" and id > 0 then return data.sapCreatureTypes[id] == true end
    if type(name) ~= "string" or name == "" then return nil end
    for typeID in pairs(data.sapCreatureTypes) do
        local info = C_CreatureInfo.GetCreatureTypeInfo(typeID)
        if not info then return nil end
        if info.name == name then return true end
    end
    return false
end

-- Whether a player is in an animal form, by the form's aura: the client may name him Humanoid still. False for any
-- other unit, nil while Lua may not read auras, as in the player's combat.
local function animal(unit)
    local ok, player = pcall(UnitIsPlayer, unit)
    if not ok or Secret.Is(player) or not player then return false end
    if not platform.Gate.Allows("auraRead") then return nil end
    for _, spellID in ipairs(data.animalForms) do
        local read, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
        if not read or Secret.Is(aura) then return nil end
        if aura ~= nil then return true end
    end
    return false
end

-- A type Sap does not work on now: a creature's, or a player's form. An unknown, secret or refused type says nothing.
-- The form last read stays on the pair while auras do not read.
local function never(unit, pair)
    local sappable = sapType(unit)
    if sappable == nil then return false end
    if not sappable then return true end
    local form = animal(unit)
    if form ~= nil then pair.form = form end
    return pair.form == true
end

-- Whether the player knows Sap at any rank.
local function knowsSap()
    for _, id in ipairs(data.spells.sap) do
        if C_SpellBook.IsSpellKnown(id) then return true end
    end
    return false
end

-- A unit whose attackability the client will not say gets the marks.
local function wanted(unit)
    if not knowsSap() then return false end
    if not settings.attackableOnly then return true end
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok or Secret.Is(attackable) then return true end
    return attackable
end

-- Out of the row, so the marks past it close up.
local function drop(mark)
    ui.anchors.Unpin(mark)
    mark:Hide()
end

local function hide(pair)
    drop(pair.combat)
    if pair.skull then drop(pair.skull) end
end

local function newPair()
    return { combat = ui.Indicator(UIParent, { icon = C_Spell.GetSpellTexture(data.spells.sap[1]), crossed = true }) }
end

-- The client applies the flag, so a secret one needs no test; a refused read clears the mark.
local function readCombat(unit, combat)
    local ok, flag = pcall(UnitAffectingCombat, unit)
    combat:SetActive(ok and flag)
end

-- A combat mark that is shown sits on its plate; a hidden one waits for show.
local function reread()
    for unit in pairs(onScreen) do
        local combat = marks[unit].combat
        if combat:IsShown() then readCombat(unit, combat) end
    end
end

local function stopReading()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- The skull sits before the combat mark in the row. Only the client knows whether the combat mark shows.
local function show(unit)
    local pair = marks[unit] or newPair()
    marks[unit] = pair
    local combat, size, side = pair.combat, settings.size, settings.side
    combat:SetSize(size, size)
    if not wanted(unit) then return hide(pair) end

    if never(unit, pair) then
        local skull = pair.skull or ui.Indicator(UIParent, { icon = SKULL })
        pair.skull = skull
        skull:SetSize(size, size)
        skull:SetActive(true)
        Nameplates.Beside(skull, unit, side, SKULL_ORDER, GAP)
    elseif pair.skull then
        drop(pair.skull)
    end
    if Nameplates.Beside(combat, unit, side, COMBAT_ORDER, GAP) then readCombat(unit, combat) end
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
            ticker = ticker or C_Timer.NewTicker(REREAD, reread)
        end,
        removed = function(unit)
            onScreen[unit] = nil
            hide(marks[unit])
            marks[unit].form = nil
            if not next(onScreen) then stopReading() end
        end,
    })
    -- A shapeshift changes the model; a form's aura reads again once the player's own combat ends.
    -- Sap learned at the trainer shows the marks.
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed, UNIT_MODEL_CHANGED = changed,
        SPELLS_CHANGED = function() CombatIndicator:OnSettings(settings) end })
    gate = platform.Gate.OnChange(function() CombatIndicator:OnSettings(settings) end)
end

function CombatIndicator:OnSettings(db)
    settings = db
    for unit in pairs(onScreen) do show(unit) end
end

function CombatIndicator:OnDisable()
    if plates then plates.Stop() end
    if events then events.Stop() end
    if gate then gate.Stop() end
    stopReading()
    for _, pair in pairs(marks) do hide(pair) end
    onScreen = {}
end
