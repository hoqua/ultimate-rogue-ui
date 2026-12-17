-- Nameplates anchor: which nameplates are on screen, and the health bar of each, so a frame can sit beside it.
-- Plates are tracked once here for every feature.
local _, ns = ...

local Nameplates = {}
ns.ui.anchors.Nameplates = Nameplates

local visible = {}
local watchers = {}

-- Plater keeps its unit frame in plate.unitFrame; the client's own plates use plate.UnitFrame.
local function healthBarOf(plate)
    local plater = plate.unitFrame
    if plater and plater.healthBar then return plater.healthBar end
    local blizzard = plate.UnitFrame
    if blizzard then
        return blizzard.healthBar or (blizzard.HealthBarsContainer and blizzard.HealthBarsContainer.healthBar)
    end
end

ns.platform.Events.Listen({
    NAME_PLATE_UNIT_ADDED = function(unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if not plate then return end
        visible[unit] = plate
        for _, watcher in pairs(watchers) do
            if watcher.added then watcher.added(unit, plate) end
        end
    end,
    NAME_PLATE_UNIT_REMOVED = function(unit)
        if not visible[unit] then return end
        visible[unit] = nil
        for _, watcher in pairs(watchers) do
            if watcher.removed then watcher.removed(unit) end
        end
    end,
})

-- The plate's health bar; the plate itself if the bar is not found or the plate refuses to be read; nil with no plate.
function Nameplates.HealthBar(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then return nil end
    local ok, bar = pcall(healthBarOf, plate)
    return ok and bar or plate
end

-- Which edge of the health bar the frame sits on: the frame's point, the bar's point, and the offset direction.
local SIDES = {
    TOP = { "BOTTOM", "TOP", 0, 1 },
    BOTTOM = { "TOP", "BOTTOM", 0, -1 },
    LEFT = { "RIGHT", "LEFT", -1, 0 },
    RIGHT = { "LEFT", "RIGHT", 1, 0 },
}

-- Puts frame on the plate of unit, outside the health bar's side, offset pixels away. The frame becomes the plate's
-- child, so it hides and scales with the plate. For plain frames only: secure ones cannot follow a plate in combat.
-- Returns false, with the frame hidden, when the unit has no plate or the plate refuses the anchor, as plates with
-- secret geometry in dungeons may.
function Nameplates.Attach(frame, unit, side, offset)
    local where = assert(SIDES[side], "side must be TOP, BOTTOM, LEFT or RIGHT")
    offset = offset or 0
    ns.ui.anchors.Unpin(frame)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local bar = Nameplates.HealthBar(unit)
    local ok = bar ~= nil and pcall(function()
        frame:SetParent(plate)
        frame:SetFrameLevel(bar:GetFrameLevel() + 5)
        frame:ClearAllPoints()
        frame:SetPoint(where[1], bar, where[2], where[3] * offset, where[4] * offset)
    end)
    frame:SetShown(ok)
    return ok
end

-- handlers is { added = function(unit, plate) or nil, removed = function(unit) or nil }. Plates already on screen
-- are reported to added at once. Stop ends this watch only.
function Nameplates.Watch(handlers)
    local key = {}
    watchers[key] = handlers
    if handlers.added then
        for unit, plate in pairs(visible) do handlers.added(unit, plate) end
    end
    return {
        Stop = function() watchers[key] = nil end,
    }
end
