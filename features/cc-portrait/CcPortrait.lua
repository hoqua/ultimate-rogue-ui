-- Big crowd control icons on the bodies of enemies, under their nameplates. The client picks and times the aura.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates
local Secret = platform.Secret

-- How far under the centre of the target's health bar the body icon's centre sits before the offset. The client
-- tells an addon nothing about where a unit's model is on the screen: the nameplate, over the head, is the only point
-- that follows it. So this is an estimate, not a reading: a two-yard humanoid at melee range under a middle camera
-- zoom spans roughly 100 to 150 of the plate's pixels, and its middle lies about this far under the bar. A camera
-- zoomed far out makes the model smaller and puts the icon lower on it; the player fine-tunes with the offset. The
-- icon is the plate's child, so its own scale and the plate's shrink the icon and this distance alike.
local BODY = 100

-- The icon shrinks with the enemy's distance, as his model does. The plate is no help there: Plater keeps every plate
-- at one size however far (nameplateMinScale 1, Plater.lua:11363). A model's size on the screen goes as one over the
-- camera's distance to it, the camera about CAMERA yards behind you: full size within NEAR yards, the least FAR.
-- The distance comes in the 5-yard steps of data.rangeItems, so every TICK seconds the icon may step to another size.
local CAMERA, NEAR, FAR, TICK = 10, 5, 0.35, 0.25

local CcPortrait = platform.Feature("cc-portrait", {
    title = "Crowd control on enemies",
    tab = "on-enemies",
    icon = { spell = ns.data.spells.kidneyShot[1] },
    description = "Shows crowd control on enemies' bodies, so you do not break it with a hit.",
    defaults = {
        enabled = true,
        onlyMine = false,
        everyPlate = true,
        caster = true,
        size = 56,
        offset = { x = 0, y = 0 },
    },
    options = {
        { key = "everyPlate", kind = "toggle", label = "On every enemy nameplate" },
        { key = "size", kind = "range", label = "Icon size", min = 32, max = 96, step = 1 },
        { key = "offset", kind = "offset", label = "Offset on the body", min = -150, max = 150 },
        { key = "caster", kind = "toggle", label = "Show caster name" },
        { key = "onlyMine", kind = "toggle", label = "Only my crowd control" },
    },
})

-- The target keeps its own slot, even when the plate token is new or unavailable.
-- Index visible plates both ways so changing target only touches the old and new plates.
local icons, visible, tokens = {}, {}, {}
local settings, events, plates, targetPlate, ticker

-- The filter word PLAYER keeps the auras you cast. The aura field isFromPlayerOrPlayerPet would not: it is true for any
-- player's aura, as TargetFrameAuraContainer.lua reads it to tell players' debuffs from creatures'.
local function filter()
    return settings.onlyMine and "HARMFUL|CROWD_CONTROL|PLAYER" or "HARMFUL|CROWD_CONTROL"
end

local function resize(icon)
    -- The anchor stays in plate pixels. Scale the contents, including the countdown, inside it.
    icon:SetSize(settings.size, settings.size)
    icon.container:SetScale(settings.size / 56)
end

-- The client gives an addon no distance to a unit outside its group (UnitDistanceSquared answers only for party and
-- raid), but tells whether a unit stands within an item's reach, carried or not: C_Item.IsItemInRange, not secret by
-- ItemDocumentation.lua. It answers only for an item it has loaded.
local loaded = false
local function load()
    loaded = true
    for _, step in ipairs(ns.data.rangeItems) do
        for _, item in ipairs(step.items) do C_Item.RequestLoadItemDataByID(item) end
    end
end

-- Whether unit stands within step's reach: the first answer of its items, true, false or secret; nil with none.
local function within(step, unit)
    for _, item in ipairs(step.items) do
        local ok, answer = pcall(C_Item.IsItemInRange, item, unit)
        if ok and (Secret.Is(answer) or answer ~= nil) then return answer end
    end
end

-- The yards of the nearest step unit stands within, math.huge past the farthest, nil with no answer. In combat the
-- client blocks the check on a unit you cannot attack (LibRangeCheck-3.0's InCombatLockdownRestriction), so a unit
-- not plainly hostile gets no answer then, and neither does a secret answer.
local function yardsTo(unit)
    if not loaded then load() end
    if InCombatLockdown() then
        local ok, enemy = pcall(UnitCanAttack, "player", unit)
        if not ok or Secret.Is(enemy) or enemy ~= true then return nil end
    end
    local answered = false
    for _, step in ipairs(ns.data.rangeItems) do
        local answer = within(step, unit)
        if Secret.Is(answer) then return nil end
        if answer then return step.yards end
        answered = answered or answer == false
    end
    return answered and math.huge or nil
end

-- The icon's own scale for how far its unit stands. With no answer it keeps the full size.
local function scaleFor(place)
    local yards = yardsTo(place == "body" and "target" or place)
    if not yards then return 1 end
    return math.max(FAR, math.min(1, (CAMERA + NEAR) / (CAMERA + yards)))
end

-- Only the icon's own frame scales, never its aura button, so it may in combat as Attach may move it.
local function measure()
    for place, icon in pairs(icons) do
        if icon:IsShown() then icon:SetScale(scaleFor(place)) end
    end
end

-- place is "body", the target's, or the token of another enemy's plate. Every slot is live, the target's too: it may
-- first be made in combat, after a /reload, while the slot on the target's plate stays hidden for it.
local function iconFor(place)
    if not icons[place] then
        local icon = ui.AuraIcon(UIParent, { unit = place == "body" and "target" or place, filter = filter(),
            size = "big", liveSlot = true, showCaster = settings.caster })
        resize(icon)
        icons[place] = icon
    end
    return icons[place]
end

local function showPlate(unit)
    local plate = visible[unit]
    if not plate then return end
    if settings.everyPlate and plate ~= targetPlate then
        local ok, enemy = pcall(UnitCanAttack, "player", unit)
        if ok and (platform.Secret.Is(enemy) or enemy) then
            local icon = iconFor(unit)
            icon:SetAlphaFromBoolean(enemy, 1, 0)
            -- The same token can now mean another enemy without a UNIT_AURA.
            icon.container:UpdateAllAuras()
            icon:SetScale(scaleFor(unit))
            Nameplates.Attach(icon, unit, "CENTER", BODY, settings.offset)
            return
        end
    end
    if icons[unit] then icons[unit]:Hide() end
end

local function follow()
    local old = targetPlate
    targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    icons.body:SetScale(scaleFor("body"))
    Nameplates.Attach(icons.body, "target", "CENTER", BODY, settings.offset)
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

function CcPortrait:OnEnable(db)
    self:OnSettings(db)
    events = platform.Events.Listen({ PLAYER_TARGET_CHANGED = follow, UNIT_FACTION = showPlate })
    plates = Nameplates.Watch({ added = added, removed = removed })
    ticker = C_Timer.NewTicker(TICK, measure)
end

function CcPortrait:OnSettings(db)
    settings = db
    for _, icon in pairs(icons) do
        if icon.filter ~= filter() then icon:SetFilter(filter()) end
        icon:SetCasterShown(db.caster)
        resize(icon)
    end
    iconFor("body")
    follow()
    for unit in pairs(visible) do showPlate(unit) end
end

function CcPortrait:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if ticker then ticker:Cancel() end
    visible, tokens, targetPlate = {}, {}, nil
    for _, icon in pairs(icons) do icon:Hide() end
end
