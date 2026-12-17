-- Resources: health, energy and combo points, on the screen or on the target's nameplate.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

local ENERGY = Enum.PowerType.Energy
-- What the openers and finishers cost, in energy, for marks on the bar.
local COSTS = { 25, 35, 40, 60 }
local GAP = 2

-- Where the pips sit, by combo placement: in the energy's frame above or below the bar, on the screen in a frame of
-- their own, above the target's plate, or in the stack under its cast bar.
local PIPS = {
    ["with-energy"] = { "energy", "TOP" },
    ["below-energy"] = { "energy", "BOTTOM" },
    hidden = { "hidden" },
    separate = { "screen" },
    ["plate-top"] = { "plate", "TOP" },
    ["plate-bottom"] = { "below" },
}
-- Under the target's plate the pips come first, then the energy: health bar, cast bar, combo points, energy bar.
local PIPS_ORDER, ENERGY_ORDER = 1, 2
-- Where a frame's SetPoint point sits on it, as shares of its width and height from its bottom left corner.
local SHARES = {
    TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
local NO_OFFSET = { x = 0, y = 0 }

-- When the settings window shows a row: a part's settings while the part shows, an offset while its part stands on
-- the target's nameplate. On the screen the player drags the frame instead.
local function healthShown(db) return db.health ~= "hidden" end
local function energyShown(db) return db.energy ~= "hidden" end
local function energyOnPlate(db) return db.energy == "plate" end
local function comboShown(db) return db.combo ~= "hidden" end
local function comboOnPlate(db)
    local where = PIPS[db.combo][1]
    return where == "plate" or where == "below" or where == "energy" and db.energy == "plate"
end

local Resources = platform.Feature("resources", {
    title = "Resources",
    icon = { atlas = "uf-roguecp-icon-red" },
    description = "Keep health, energy and combo points under your character. Move energy or points to your target"
        .. " or hide any part. With energy hidden, points above or below it stay on screen.",
    defaults = {
        enabled = true,
        -- Right under the character, above the timer list; combo points on their own go left of the energy.
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, -80 } },
        comboLayout = { point = { "CENTER", "UIParent", "CENTER", -168, -88 } },
        health = "screen",
        healthHeight = 14,
        healthText = false,
        energy = "screen",
        combo = "with-energy",
        energyOffset = { x = 0, y = 0 },
        comboOffset = { x = 0, y = 0 },
        costMarks = false,
        text = true,
        width = 120,
        height = 16,
        comboSize = 14,
        comboEffect = "theme",
        comboFullGlow = true,
    },
    options = {
        { key = "width", kind = "range", label = "Shared width", min = 60, max = 400, step = 5 },
        { key = "health", kind = "select", label = "Health bar", values = {
            { value = "screen", label = "On screen" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "healthText", kind = "toggle", label = "Show health value", shown = healthShown },
        { key = "healthHeight", kind = "range", label = "Health bar height", min = 8, max = 40, step = 1, beside = "healthText", shortLabel = "Height" },
        { key = "energy", kind = "select", label = "Energy bar", values = {
            { value = "screen", label = "On screen" },
            { value = "plate", label = "Below target nameplate" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "text", kind = "toggle", label = "Show energy value", shown = energyShown },
        { key = "height", kind = "range", label = "Energy bar height", min = 6, max = 40, step = 1, beside = "text", shortLabel = "Height" },
        { key = "costMarks", kind = "toggle", label = "Energy cost marks", shown = energyShown },
        { key = "energyOffset", kind = "offset", label = "Energy bar offset", min = -100, max = 100, beside = "costMarks",
            shown = energyOnPlate },
        { key = "combo", kind = "select", label = "Combo points", values = {
            { value = "with-energy", label = "Above the energy bar" },
            { value = "below-energy", label = "Below the energy bar" },
            { value = "separate", label = "Separate on screen" },
            { value = "plate-top", label = "Above target nameplate" },
            { value = "plate-bottom", label = "Below target nameplate" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "comboFullGlow", kind = "toggle", label = "Glow at full combo points", shown = comboShown },
        { key = "comboSize", kind = "range", label = "Combo point size", min = 8, max = 32, step = 1, beside = "comboFullGlow", shortLabel = "Size" },
        { key = "comboOffset", kind = "offset", label = "Combo points offset", min = -100, max = 100,
            shown = comboOnPlate },
        { key = "comboEffect", kind = "select", label = "Combo animation", shown = comboShown, values = {
            { value = "theme", label = "Theme's own" },
            { value = "pop", label = "Pop" },
            { value = "flash", label = "Flash" },
            { value = "ring", label = "Shockwave ring" },
            { value = "shine", label = "Shine sweep" },
            { value = "sparks", label = "Spark burst" },
            { value = "none", label = "None" },
        } },
    },
})

-- Only the screen stack owns the saved mover. The plate gets its own holder so health never follows the target.
local screen, plate, health, bar, pips
local hpHeight, barHeight
local events, plates, where, side, onPlate, plateOffset, comboOffset

local function updateHealth()
    health:SetRange(0, UnitHealthMax("player"))
    health:SetValue(UnitHealth("player"))
end

-- Energy, its cap and the combo points may be secret, so they go into the widgets unread.
local function updateEnergy()
    bar:SetRange(0, UnitPowerMax("player", ENERGY))
    bar:SetValue(UnitPower("player", ENERGY))
end

-- instant for a count that changed without a point gained or spent, such as on a new target.
local function updateCombo(instant)
    pips:SetValue(GetComboPoints("player", "target"), instant)
end

local function updateAll()
    updateHealth()
    updateEnergy()
    updateCombo(true)
end

local function hide(frame)
    ui.anchors.Unpin(frame)
    frame:Hide()
end

-- Stack from the top down. Measure from the unshifted top so moving the points expands the mover without
-- moving the bars, even for layouts saved by a corner. Sizes come from options, never from a secret plate.
local function arrange(holder, db, point, offset, hasHealth, hasEnergy, held)
    local width, height = db.width, 0
    local top, bottom
    local pipShift = comboOffset
    if held and not hasHealth and not hasEnergy then
        offset, pipShift = comboOffset, NO_OFFSET
    end
    local rows = {}
    local function add(frame, size, by)
        if height > 0 then height = height + GAP end
        local y = by.y - height
        rows[#rows + 1] = { frame = frame, x = by.x, y = y }
        width = math.max(width, db.width + 2 * math.abs(by.x))
        top, bottom = math.max(top or y, y), math.min(bottom or y, y - size)
        height = height + size
    end
    if held and side == "TOP" then add(pips, pips.side, pipShift) end
    if hasEnergy then add(bar, barHeight, NO_OFFSET) end
    if held and side == "BOTTOM" then add(pips, pips.side, pipShift) end
    if hasHealth then add(health, hpHeight, NO_OFFSET) end
    if height == 0 then hide(holder); return end
    holder:SetSize(width, top - bottom)
    for _, row in ipairs(rows) do
        local frame = row.frame
        frame:SetParent(holder)
        frame:ClearAllPoints()
        frame:SetPoint("TOP", holder, "TOP", row.x, row.y - top)
        frame:Show()
    end
    local share = SHARES[point]
    return {
        x = offset.x + (share[1] - 0.5) * (width - db.width),
        y = offset.y + top - (1 - share[2]) * (top - bottom - height),
    }
end

-- Use only the last applied placements. Saved options can change during combat before the layout is rebuilt.
local function follow()
    if onPlate then Nameplates.Below(plate, "target", ENERGY_ORDER, GAP, plateOffset) end
    if where == "below" then Nameplates.Below(pips, "target", PIPS_ORDER, GAP, comboOffset) end
    if where == "plate" then Nameplates.Attach(pips, "target", side, GAP, comboOffset) end
end

function Resources:OnEnable(db)
    if not screen then
        screen = CreateFrame("Frame", nil, UIParent)
        plate = CreateFrame("Frame", nil, UIParent)
        health = ui.Bar(screen, { kind = "health", text = true, flow = true })
        bar = ui.Bar(screen, { kind = "energy", text = true, flow = true })
        pips = ui.Pips(screen, { count = 5 })
    end
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_HEALTH = updateHealth,
        UNIT_MAXHEALTH = updateHealth,
        UNIT_POWER_FREQUENT = function(_, power)
            if power == "COMBO_POINTS" then updateCombo() else updateEnergy() end
        end,
        UNIT_MAXPOWER = updateEnergy,
        PLAYER_ENTERING_WORLD = updateAll,
        COMBO_TARGET_CHANGED = function() updateCombo(true) end,
        PLAYER_TARGET_CHANGED = function()
            follow()
            updateCombo(true)
        end,
    }, "player")
    plates = Nameplates.Watch({ added = follow, removed = follow })
    updateAll()
end

function Resources:OnSettings(db)
    where, side = unpack(PIPS[db.combo])
    onPlate, comboOffset = db.energy == "plate", db.comboOffset
    -- Leave room for the value font even on the thinnest bars.
    hpHeight = db.healthText and math.max(db.healthHeight, 14) or db.healthHeight
    barHeight = db.text and math.max(db.height, 14) or db.height
    health:SetSize(db.width, hpHeight)
    health:SetTextShown(db.healthText)
    health:SetShown(db.health == "screen")
    bar:SetMarks(db.costMarks and COSTS or {})
    bar:SetTextShown(db.text)
    bar:SetSize(db.width, barHeight)
    bar:SetShown(db.energy ~= "hidden")
    pips:SetPipSize(db.comboSize, db.width)
    pips:SetEffect(db.comboEffect)
    pips:SetFullGlow(db.comboFullGlow)
    local held = where == "energy"
    if held then ui.anchors.Unpin(pips) end
    if where == "hidden" then hide(pips) end
    local energyHere = db.energy == "screen"
    local nudge = arrange(screen, db, db.layout.point[1], energyHere and db.energyOffset or NO_OFFSET,
        db.health == "screen", energyHere, held and not onPlate)
    if nudge then
        ui.anchors.Screen(screen, db.layout, self.title, nil, nudge)
        screen:Show()
    end
    if onPlate then
        plateOffset = arrange(plate, db, "TOP", db.energyOffset, false, true, held)
    else
        hide(plate)
    end
    if where == "screen" then
        ui.anchors.Screen(pips, db.comboLayout, "Combo Points", nil, comboOffset)
        pips:Show()
    end
    follow()
end

function Resources:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if screen then
        hide(screen)
        hide(plate)
        hide(pips)
    end
end
