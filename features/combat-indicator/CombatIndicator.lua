-- Sap Helper: marks on an enemy's nameplate that say whether Sap takes him. Sap, plain with a green edge: a Humanoid
-- out of combat, NPC or player, so Sap works now. Crossed-out Sap, in the same spot: the enemy is in combat, so Sap and
-- Distract fail now. Skull: no Humanoid, so never Sapped while it stays so, in combat or not: a creature of another
-- type, or a player in an animal form. An enemy whose type the client keeps secret, as a player or an NPC in a
-- battleground or a dungeon may be, gets no green mark, as Lua cannot tell and no mark is a guess; the skull the
-- client draws there itself, from the secret type, over the Sap slot. A rogue who has not learned Sap yet sees none.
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

-- By token: { slot, can, combat, skull, form, clientSkull, refusal }. The slot stands in the row and holds can, Sap
-- plain, and combat, Sap crossed out, over each other; the skull is made the first time a unit on that token needs it;
-- form is whether the player on it was last read in an animal form. clientSkull is the skull the client draws over
-- the slot from a secret type, made the first time a unit on the token has one; refusal is the client's error when
-- it did not take the last one.
local marks, onScreen = {}, {}
local settings, events, plates, gate, ticker

-- Whether Sap takes unit's creature type: by its ID, or by its name where the client gives a name alone. nil for a
-- secret, refused or empty answer, which says nothing to Lua; a secret ID comes second, for the client to draw from.
local function sapType(unit)
    local ok, name, id = pcall(UnitCreatureType, unit)
    if not ok then return nil end
    if Secret.Is(id) then return nil, id end
    if Secret.Is(name) then return nil end
    if type(id) == "number" and id > 0 then return id == data.sapCreatureType end
    if type(name) ~= "string" or name == "" then return nil end
    local info = C_CreatureInfo.GetCreatureTypeInfo(data.sapCreatureType)
    if not info then return nil end
    return info.name == name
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

-- What Sap makes of unit's type now: "never" for a type it does not take, a creature's or a player's animal form;
-- "takes" for a Humanoid in no form; nil for an unknown, secret or refused type, or a player whose form has not read
-- yet, which says nothing. The form last read stays on the pair while auras do not read. A secret type's ID comes
-- second.
local function verdict(unit, pair)
    local sappable, secretID = sapType(unit)
    if sappable == nil then return nil, secretID end
    if not sappable then return "never" end
    local form = animal(unit)
    if form ~= nil then pair.form = form end
    if pair.form == nil then return nil end
    return pair.form and "never" or "takes"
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
    drop(pair.slot)
    if pair.skull then drop(pair.skull) end
end

-- The skull for a type the client keeps secret, as an enemy's in a battleground. Lua cannot tell such a type from
-- Humanoid, so the client draws the skull from its ID, over the Sap slot and its slash: no Sap there, crossed out or
-- not, while the type is not Humanoid's. A player in an animal form gets it if the client types him by his form,
-- which no probe has read yet. With a type Lua reads, or an ID the client does not take, the client draws none.
local function drawClientSkull(pair, id)
    pair.refusal = nil
    if not Secret.Is(id) then
        if pair.clientSkull then pair.clientSkull:Hide() end
        return
    end
    if not pair.clientSkull then
        pair.clientSkull = ui.NumberMark(pair.slot, { icon = SKULL, except = data.sapCreatureType,
            level = pair.combat.cross:GetFrameLevel() + 1 })
        pair.clientSkull:SetAllPoints(pair.slot)
    end
    local ok, refusal = pcall(pair.clientSkull.SetNumber, pair.clientSkull, id)
    if not ok then pair.refusal = tostring(refusal) end
    pair.clientSkull:SetShown(ok)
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

-- A slot that is shown sits on its plate; a hidden one waits for show.
local function reread()
    for unit in pairs(onScreen) do
        local pair = marks[unit]
        if pair.slot:IsShown() then readCombat(unit, pair) end
    end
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

    local said, secretID = verdict(unit, pair)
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
    drawClientSkull(pair, secretID)
    if Nameplates.Beside(pair.slot, unit, side, SLOT_ORDER, GAP) then readCombat(unit, pair) end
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
    local said, secretID = verdict(token, pair)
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
        -- Whether the client was handed a secret type to draw the skull from, and whether it took it.
        "skull by the client " .. (not Secret.Is(secretID) and "not asked, the type's ID is no secret"
            or pair.refusal and "refused: " .. pair.refusal or "asked, " .. state(pair.clientSkull)),
        "can Sap " .. state(pair.can),
        "crossed Sap " .. state(pair.combat),
        "slot " .. state(pair.slot, plate),
        "combat " .. read(function() return UnitAffectingCombat(token) end),
    }
    return table.concat(parts, "; ")
end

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
            marks[unit].form = nil
            if not next(onScreen) then stopReading() end
        end,
    })
    -- A shapeshift puts the form's aura on the player and changes his model; a form reads again once the rogue's own
    -- combat ends. A shaman who took Ghost Wolf with his plate on screen kept no skull while only the model was heard
    -- (2026-12-20). Sap learned at the trainer shows the marks.
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed, UNIT_MODEL_CHANGED = changed,
        UNIT_AURA = changed, SPELLS_CHANGED = function() CombatIndicator:OnSettings(settings) end })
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
