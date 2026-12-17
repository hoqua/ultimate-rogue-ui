-- Big crowd control icons under enemy nameplates and over the target portrait. The client picks and times the aura.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates
local spells = ns.data.spells
-- PLAYER includes pets and vehicles. Limit the "You" override to the rogue's own controls.
local PLAYER_CC = ns.data.Set(spells.sap, spells.blind, spells.gouge, spells.cheapShot, spells.kidneyShot)

-- How far under the centre of the target's health bar the body icon's centre sits before the offset. The client
-- tells an addon nothing about where a unit's model is on the screen: the nameplate, over the head, is the only point
-- that follows it. So this is an estimate, not a reading: a two-yard humanoid at melee range under a middle camera
-- zoom spans roughly 100 to 150 of the plate's pixels, and its middle lies about this far under the bar. A camera
-- zoomed far out makes the model smaller and puts the icon lower on it; the player fine-tunes with the offset. The
-- icon is the plate's child, so the client's distance scale of the plate shrinks the icon and this distance alike.
local BODY = 100

-- The settings of the body icons show while they are on.
local function onBody(db) return db.body end

local CcPortrait = platform.Feature("cc-portrait", {
    title = "CC on Target",
    icon = { spell = ns.data.spells.kidneyShot[1] },
    description = "See who is crowd controlled and for how long before you hit and break it. Follow your target"
        .. " or watch every enemy with a visible nameplate.",
    defaults = {
        enabled = true,
        onlyMine = false,
        body = true,
        everyPlate = true,
        caster = true,
        size = 56,
        offset = { x = 0, y = 0 },
        portrait = true,
    },
    options = {
        { key = "body", kind = "toggle", label = "On the enemy's body" },
        { key = "everyPlate", kind = "toggle", label = "On every enemy nameplate", shown = onBody },
        { key = "size", kind = "range", label = "Icon size", min = 32, max = 96, step = 1, shown = onBody },
        { key = "offset", kind = "offset", label = "Offset on the body", min = -150, max = 150, shown = onBody },
        { key = "portrait", kind = "toggle", label = "On the target's portrait" },
        { key = "caster", kind = "toggle", label = "Show caster name" },
        { key = "onlyMine", kind = "toggle", label = "Only my crowd control" },
    },
})

-- The target keeps its own slot, even when the plate token is new or unavailable.
-- Index visible plates both ways so changing target only touches the old and new plates.
local icons, visible, tokens = {}, {}, {}
local settings, events, plates, targetPlate
local warned = false

local MINE = { isFromPlayerOrPlayerPet = true }
local function candidate()
    if settings.onlyMine then return MINE end
end

local function resize(icon)
    -- The anchor stays in plate pixels. Scale the contents, including the countdown, inside it.
    icon:SetSize(settings.size, settings.size)
    icon.container:SetScale(settings.size / 56)
end

local function iconFor(place)
    if not icons[place] then
        local plate = place ~= "portrait" and place ~= "body"
        local icon = ui.AuraIcon(UIParent, { unit = plate and place or "target", filter = "HARMFUL|CROWD_CONTROL",
            size = "big", shape = place == "portrait" and "round" or "square", candidate = candidate(),
            liveSlot = plate, playerSpells = PLAYER_CC, showCaster = settings.caster })
        if place ~= "portrait" then resize(icon) end
        icons[place] = icon
    end
    return icons[place]
end

local function showPlate(unit)
    local plate = visible[unit]
    if not plate then return end
    if settings.body and settings.everyPlate and plate ~= targetPlate then
        local ok, enemy = pcall(UnitCanAttack, "player", unit)
        if ok and (platform.Secret.Is(enemy) or enemy) then
            local icon = iconFor(unit)
            icon:SetAlphaFromBoolean(enemy, 1, 0)
            -- The same token can now mean another enemy without a UNIT_AURA.
            icon.container:UpdateAllAuras()
            Nameplates.Attach(icon, unit, "CENTER", BODY, settings.offset)
            return
        end
    end
    if icons[unit] then icons[unit]:Hide() end
end

local function follow()
    local old = targetPlate
    targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    if settings.body then Nameplates.Attach(icons.body, "target", "CENTER", BODY, settings.offset) end
    if old ~= targetPlate then
        if tokens[old] then showPlate(tokens[old]) end
        if tokens[targetPlate] then showPlate(tokens[targetPlate]) end
    end
end

local function added(unit, plate)
    local previous = visible[unit]
    if previous then tokens[previous] = nil end
    visible[unit], tokens[plate] = plate, unit
    if (previous and previous == targetPlate) or plate == C_NamePlate.GetNamePlateForUnit("target") then follow() end
    showPlate(unit)
end

local function removed(unit)
    local plate = visible[unit]
    if not plate then return end
    visible[unit], tokens[plate] = nil, nil
    if icons[unit] then icons[unit]:Hide() end
    if plate == targetPlate then
        targetPlate = nil
        if icons.body then icons.body:Hide() end
    end
end

-- A unit frame addon can take the client's target frame away; the portrait icon then has nowhere to stand, said once.
local function placePortrait(title)
    local icon = iconFor("portrait")
    icon:Show()
    if ui.anchors.Portrait(icon) then return end
    icon:Hide()
    if not warned then
        warned = true
        print("|cffffd100RogueUI|r " .. title .. ": no target frame, so no icon on the portrait. The icon on the"
            .. " enemy's body shows while \"On the enemy's body\" is on.")
    end
end

function CcPortrait:OnEnable(db)
    self:OnSettings(db)
    events = platform.Events.Listen({ PLAYER_TARGET_CHANGED = follow, UNIT_FACTION = showPlate })
    plates = Nameplates.Watch({ added = added, removed = removed })
end

function CcPortrait:OnSettings(db)
    settings = db
    for place, icon in pairs(icons) do
        if icon.candidate ~= candidate() then icon:SetCandidate(candidate()) end
        icon:SetCasterShown(db.caster)
        if place ~= "portrait" then resize(icon) end
    end
    if db.body then
        iconFor("body")
        follow()
    elseif icons.body then
        icons.body:Hide()
    end
    if db.portrait then
        placePortrait(self.title)
    elseif icons.portrait then
        icons.portrait:Hide()
    end
    for unit in pairs(visible) do showPlate(unit) end
end

function CcPortrait:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    visible, tokens, targetPlate = {}, {}, nil
    for _, icon in pairs(icons) do icon:Hide() end
end
