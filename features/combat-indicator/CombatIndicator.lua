-- Sap Helper: marks on an enemy's nameplate that say whether Sap takes him. Sap, plain with a green edge: a Humanoid
-- out of combat, NPC or player, so Sap works now. Crossed-out Sap, in the same spot: the enemy is in combat, so Sap and
-- Distract fail now. Skull: no Humanoid, so never Sapped while it stays so, in combat or not: a creature of another
-- type, or a player in an animal form. An enemy whose type the client keeps secret, as an NPC in a battleground or a
-- dungeon may be, gets neither the green mark nor the skull: Lua cannot tell, and no mark is a guess. A rogue who has
-- not learned Sap yet sees none.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret
local Nameplates = ui.anchors.Nameplates

-- In the row of marks beside the health bar: Pick Pocket's mark (1) next to the bar, then the skull and the slot of
-- the green and the crossed-out Sap, one over the other, whose alphas the client sets, so a mark Lua knows is out
-- leaves the row and the slot, last, never leaves a gap. GAP pixels apart, as the marks' borders may touch.
local SKULL_ORDER, SLOT_ORDER, GAP = 2, 3, 2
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
    description = "Marks enemies you can Sap now, cannot now, or can never, so you do not open in vain.",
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

-- Each token owns one slot for the two Sap marks and a separate skull, created on first use.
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

-- Helpful spell-ID filters reject an enemy's buffs unless NeverSecret (Blizzard_AuraContainerUtil.lua:64-109).
-- Ask for the current display, not the native humanoid. Clear the shared model before each bind so a failed
-- or pending SetUnit cannot leave another plate's display behind.
local model
local function displayID(unit)
    local restricted = C_Secrets.ShouldUnitIdentityBeSecret(unit)
    if Secret.Is(restricted) or restricted then return "restricted" end
    if not model then
        model = CreateFrame("PlayerModel", nil, UIParent)
        model:Hide()
    end
    model:ClearModel()
    local bound = model:SetUnit(unit, false, false)
    if Secret.Is(bound) then return "secret" end
    if not bound then return "pending" end
    local id = model:GetDisplayInfo()
    if Secret.Is(id) then return "secret" end
    if not id or id == 0 then return "pending" end
    return id
end

local function nativeForm(unit)
    local ok, _, class = pcall(UnitClass, unit)
    if not ok or Secret.Is(class) then class = nil end
    if class and class ~= "SHAMAN" and class ~= "DRUID" then return false end
    local loaded, id = pcall(displayID, unit)
    if not loaded then id = "refused" end
    if data.animalDisplays[id] then return true, id end
    -- Cat and Bear change the druid's power even if the client refuses the model.
    if class == "DRUID" then
        local read, _, power = pcall(UnitPowerType, unit)
        if read and not Secret.Is(power) and (power == "ENERGY" or power == "RAGE") then
            return true, id, power
        end
    end
    if type(id) == "number" then return false, id end
    return nil, id
end

-- A readable form aura can still identify a disguised player. A missing aura never overrides the model.
local function hasFormAura(unit)
    if not platform.Gate.Allows("auraRead") then return false end
    for _, spellID in ipairs(data.animalForms) do
        local read, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
        if read and not Secret.Is(aura) and aura then return true end
    end
    return false
end

local function verdict(unit)
    local takes = sapType(unit)
    if takes == false then return "never" end
    local ok, player = pcall(UnitIsPlayer, unit)
    if not ok or Secret.Is(player) then return nil end
    if player then
        local form, display = nativeForm(unit)
        if form or (display and hasFormAura(unit)) then return "never" end
        if form == nil then return nil, display == "pending" end
    end
    if takes then return "takes" end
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
    pair.pending = nil
    drop(pair.slot)
    if pair.skull then drop(pair.skull) end
end

local function newPair()
    local slot = CreateFrame("Frame", nil, UIParent)
    local icon = C_Spell.GetSpellTexture(data.spells.sap[1])
    local pair = { slot = slot, can = ui.Indicator(slot, { icon = icon }),
        combat = ui.Indicator(slot, { icon = icon, crossed = true }) }
    pair.can.edge = ui.IconEdge(pair.can)
    pair.can.edge:SetTone("good")
    pair.can:SetAllPoints(slot)
    pair.combat:SetAllPoints(slot)
    return pair
end

-- The client applies the flag to both marks, so a secret one needs no test: Sap crossed out while it is true, the
-- green Sap while it is false. A refused read lights neither.
local function readCombat(unit, pair)
    local ok, flag = pcall(UnitAffectingCombat, unit)
    pair.combat:SetActive(ok and flag)
    if ok then pair.can:SetActiveUnless(flag) else pair.can:SetActive(false) end
end

local function stopReading()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- The skull sits before the slot in the row. The green Sap waits in the slot only on a Humanoid; only the client knows
-- which of the slot's two marks shows.
local function show(unit)
    local pair = marks[unit] or newPair()
    marks[unit] = pair
    local size, side = settings.size, settings.side
    for _, frame in ipairs({ pair.slot, pair.can, pair.combat }) do frame:SetSize(size, size) end
    if not wanted(unit) then return hide(pair) end

    local said, pending = verdict(unit)
    pair.pending = pending
    if said == "never" then
        local skull = pair.skull or ui.Indicator(UIParent, { icon = SKULL })
        pair.skull = skull
        skull:SetSize(size, size)
        skull:SetActive(true)
        Nameplates.Beside(skull, unit, side, SKULL_ORDER, GAP)
    elseif pair.skull then
        drop(pair.skull)
    end
    pair.can:SetShown(said == "takes")
    if Nameplates.Beside(pair.slot, unit, side, SLOT_ORDER, GAP) then readCombat(unit, pair) end
end

-- Retry a model that was still loading when the plate appeared, on the existing combat tick.
local function reread()
    for unit in pairs(onScreen) do
        local pair = marks[unit]
        if pair.pending then show(unit)
        elseif pair.slot:IsShown() then readCombat(unit, pair) end
    end
end

local function changed(unit)
    if onScreen[unit] then show(unit) end
end

-- What a probe reads -------------------------------------------------------------------------------------------

-- value as text, "secret" for a secret one, "error" for a call the client refused.
local function read(fn)
    local ok, value = pcall(fn)
    if not ok then return "error" end
    return Secret.Is(value) and "secret" or tostring(value)
end

-- Whether mark is shown, its alpha and whether it shows on the screen, and with plate whether it hangs from it.
local function state(mark, plate)
    if not mark then return "none" end
    local shown = read(function() return mark:IsShown() end)
    if shown == "false" then return "shown false" end
    local text = "shown " .. shown .. ", alpha " .. read(function() return mark:GetAlpha() end)
    if plate then
        text = text .. ", on the plate " .. read(function()
            local parent = mark:GetParent()
            if Secret.Is(parent) then return parent end
            return parent == plate
        end)
    end
    return text .. ", visible " .. read(function() return mark:IsVisible() end)
end

local function formState(unit)
    local form, display, power = nativeForm(unit)
    if not display then return "not a druid or shaman" end
    return "display " .. tostring(display) .. (power and ", power " .. power or "")
        .. ", animal " .. (form == nil and "unknown" or tostring(form))
end

-- One line for /rui probe: every step from Sap learned to the marks on unit's plate, so a probe in the game shows where
-- a mark is lost. Asked through EventRegistry, as dev/ reaches a feature; report.text gets the line.
local function explain(unit)
    if not settings or not settings.enabled then return "off" end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local token
    for each in pairs(onScreen) do
        if plate and C_NamePlate.GetNamePlateForUnit(each) == plate then token = each end
    end
    if not token then return "no plate of the unit on screen" end
    local pair = marks[token]
    local ok, name, id = pcall(UnitCreatureType, token)
    local takes = sapType(token)
    local said = verdict(token)
    local parts = {
        token,
        "knows Sap " .. tostring(knowsSap()),
        "can attack " .. read(function() return UnitCanAttack("player", token) end),
        "wanted " .. tostring(wanted(token)),
        "creature type " .. (ok and (Secret.Is(name) and "secret" or tostring(name)) .. ", "
            .. (Secret.Is(id) and "secret" or tostring(id)) or "error"),
        "Sap takes the type " .. (takes == nil and "unknown" or tostring(takes)),
        "verdict " .. (said or "unknown"),
        "skull " .. state(pair.skull, plate),
        "can Sap " .. state(pair.can),
        "crossed Sap " .. state(pair.combat),
        "slot " .. state(pair.slot, plate),
        "combat " .. read(function() return UnitAffectingCombat(token) end),
        "native form " .. (read(function() return UnitIsPlayer(token) end) == "true" and formState(token) or "n/a"),
    }
    return table.concat(parts, "; ")
end

EventRegistry:RegisterCallback("RogueUI.ExplainForm", function(_, unit, report) report.text = formState(unit) end)
EventRegistry:RegisterCallback("RogueUI.ExplainSap", function(_, unit, report) report.text = explain(unit) end)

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
            if not next(onScreen) then stopReading() end
        end,
    })
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed, UNIT_MODEL_CHANGED = changed,
        UNIT_FORM_CHANGED = changed, UNIT_DISPLAYPOWER = changed, UNIT_AURA = changed,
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
