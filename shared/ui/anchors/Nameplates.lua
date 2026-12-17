-- Nameplates anchor: which nameplates are on screen, and the health bar and cast bar of each, so a frame can sit
-- beside the health bar or in the stack under the cast bar. Plates are tracked once here for every feature.
local _, ns = ...

local Nameplates = {}
ns.ui.anchors.Nameplates = Nameplates

-- The room the stack leaves for a cast bar the anchor cannot find: the client's default castBarHeight
-- (Blizzard_NamePlates/Blizzard_NamePlateFrameOptions.lua).
local CAST_RESERVE = 16

local visible = {}
local watchers = {}

-- The plate's health bar and the bottom-most part of its cast bar, either nil if not found. Plater keeps its unit
-- frame in plate.unitFrame, the cast bar under the health bar as unitFrame.castBar. The client's own plates use
-- plate.UnitFrame: CastBarsContainer under the health bar holds the cast bar and, under it, the spell's icon and name
-- (Blizzard_NamePlates.xml, Blizzard_NamePlateCastingBar.lua ApplyStyleAndAnchoring). Both keep their place while
-- hidden, so a frame under them keeps its own while the enemy is not casting. Only a frame counts as found.
local function frameOr(value)
    if type(value) == "table" then return value end
end
local function partsOf(plate)
    local plater = plate.unitFrame
    if plater and plater.healthBar then return plater.healthBar, frameOr(plater.castBar) end
    local blizzard = plate.UnitFrame
    if blizzard then
        local bar = blizzard.healthBar or (blizzard.HealthBarsContainer and blizzard.HealthBarsContainer.healthBar)
        return bar, frameOr(blizzard.CastBarsContainer)
    end
end

-- The stack under the cast bars: frame -> { plate, order, gap, x, y } for every frame in it, x and y its nudge. rank
-- keeps frames of equal order in the order they first joined.
local stacked = {}
local ranks = setmetatable({}, { __mode = "k" })
local joined = 0

-- Lays out the stack of one plate, by order: the first frame gap pixels under the cast bar, each next gap pixels
-- under the one before, each moved by its nudge. A frame nudged up or down takes the frames under it along, so the
-- gaps stay; one nudged sideways moves alone. Only anchors are set, so nothing reads the plate's geometry, which may
-- be secret. A frame the plate refuses leaves the stack hidden, and the next takes its place.
local function layout(plate)
    local list = {}
    for frame, entry in pairs(stacked) do
        if entry.plate == plate then list[#list + 1] = frame end
    end
    table.sort(list, function(a, b)
        local x, y = stacked[a], stacked[b]
        if x.order ~= y.order then return x.order < y.order end
        return ranks[a] < ranks[b]
    end)
    local readable, bar, cast = pcall(partsOf, plate)
    if not readable then bar, cast = nil, nil end
    -- shift: how far sideways the frame above was nudged, which a frame under it takes back.
    local above, reserve, shift = cast, 0, 0
    if not cast then above, reserve = bar or plate, CAST_RESERVE end
    for _, frame in ipairs(list) do
        local entry = stacked[frame]
        local placed = readable and pcall(function()
            frame:SetParent(plate)
            frame:SetFrameLevel((bar or plate):GetFrameLevel() + 5)
            frame:ClearAllPoints()
            frame:SetPoint("TOP", above, "BOTTOM", entry.x - shift, entry.y - reserve - entry.gap)
        end)
        if placed then
            above, reserve, shift = frame, 0, entry.x
        else
            stacked[frame] = nil
            frame:Hide()
        end
    end
end

-- Takes a frame out of the stack it is in; the frames under it move up.
local function leave(frame)
    local entry = stacked[frame]
    if not entry then return end
    stacked[frame] = nil
    layout(entry.plate)
end
ns.ui.anchors.Hold(leave)

ns.platform.Events.Listen({
    NAME_PLATE_UNIT_ADDED = function(unit)
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if not plate then return end
        visible[unit] = plate
        for _, watcher in pairs(watchers) do
            if watcher.added then watcher.added(unit, plate) end
        end
    end,
    -- The plate goes to another unit next: its stack hides and is let go before any watcher hears of it.
    NAME_PLATE_UNIT_REMOVED = function(unit)
        local plate = visible[unit]
        if not plate then return end
        visible[unit] = nil
        for frame, entry in pairs(stacked) do
            if entry.plate == plate then
                stacked[frame] = nil
                frame:Hide()
            end
        end
        for _, watcher in pairs(watchers) do
            if watcher.removed then watcher.removed(unit) end
        end
    end,
})

-- The plate's health bar; the plate itself if the bar is not found or the plate refuses to be read; nil with no plate.
function Nameplates.HealthBar(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then return nil end
    local ok, bar = pcall(partsOf, plate)
    return ok and bar or plate
end

-- How far up a frame beside the health bar must sit from the bar's middle so its bottom stays above the stack under
-- the cast bar, which can be wider than the bar: nothing while the frame's half below the bar fits in the cast bar's
-- room. Beside the bar the cast bar itself is out of the way. With any size or edge secret or unknown, as on a plate
-- in a dungeon, the frame's bottom stays on the bar's bottom edge, which is always clear.
local function lift(frame, plate, bar)
    local function number(value)
        if value == nil or ns.platform.Secret.Is(value) then return nil end
        return value
    end
    local height, barHeight = number(frame:GetHeight()), number(bar:GetHeight())
    if not height or not barHeight then return 0 end
    local overhang = math.max(height - barHeight, 0) / 2
    local _, cast = partsOf(plate)
    local room = CAST_RESERVE
    if cast then
        local barBottom, castBottom = number(bar:GetBottom()), number(cast:GetBottom())
        room = barBottom and castBottom and barBottom - castBottom or 0
    end
    return math.max(overhang - math.max(room, 0), 0)
end

-- Which edge of the health bar the frame sits on: the frame's point, the bar's point, and the offset direction. Below
-- the bar is the cast bar, and a frame goes under that through Below. Beside the bar a frame is centred on the bar's
-- middle, lifted only as far as lift says. CENTER is for a frame that shows on the unit itself rather than on its plate: its centre on the
-- bar's centre, offset pixels down, on the body under the plate, over the cast bar and the stack if offset is small.
local SIDES = {
    TOP = { "BOTTOM", "TOP", 0, 1 },
    LEFT = { "RIGHT", "LEFT", -1, 0, beside = true },
    RIGHT = { "LEFT", "RIGHT", 1, 0, beside = true },
    CENTER = { "CENTER", "CENTER", 0, -1 },
}

-- Puts frame on the plate of unit, offset pixels from the health bar's side: centred above it, centred beside it, or with CENTER centred under the bar's centre, on the unit's body. nudge, { x, y } in pixels or nil, moves it
-- from there, as an offset option the player sets. The frame becomes the plate's child, so it hides and scales with
-- the plate. Only the frame itself is called on, so it may hold an aura container whose buttons the client locks
-- while auras are secret: the buttons hang from the frame and never the other way round. For frames that are not
-- secure only: a secure one cannot follow a plate in combat.
-- Returns false, with the frame hidden, when the unit has no plate or the plate refuses the anchor, as plates with
-- secret geometry in dungeons may.
function Nameplates.Attach(frame, unit, side, offset, nudge)
    local where = assert(SIDES[side], "side must be TOP, LEFT, RIGHT or CENTER; under the plate use Nameplates.Below")
    offset = offset or 0
    local x, y = where[3] * offset, where[4] * offset
    if nudge then x, y = x + nudge.x, y + nudge.y end
    ns.ui.anchors.Unpin(frame)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local bar = Nameplates.HealthBar(unit)
    local ok = bar ~= nil and pcall(function()
        if where.beside then y = y + lift(frame, plate, bar) end
        frame:SetParent(plate)
        frame:SetFrameLevel(bar:GetFrameLevel() + 5)
        frame:ClearAllPoints()
        frame:SetPoint(where[1], bar, where[2], x, y)
    end)
    frame:SetShown(ok)
    return ok
end

-- Puts frame in the stack under the cast bar of unit's plate: its top centred under the cast bar. The cast bar's
-- room is kept even while the enemy is not casting, and a plate whose cast bar is not found keeps CAST_RESERVE pixels
-- for it. Frames of one plate stack by order, lowest first: each gap pixels under the one above it. nudge, { x, y } in
-- pixels or nil, moves the frame from its place in the stack, and the frames under it up or down with it. The frame
-- becomes the plate's child, as with Attach. It leaves the stack when another anchor places it, Unpin included, or
-- when its plate goes away, and the frames under it move up. Returns false, with the frame hidden, when the unit has
-- no plate or the plate refuses it.
function Nameplates.Below(frame, unit, order, gap, nudge)
    assert(type(order) == "number", "order must be a number")
    ns.ui.anchors.Unpin(frame)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if plate then
        if not ranks[frame] then
            joined = joined + 1
            ranks[frame] = joined
        end
        stacked[frame] = { plate = plate, order = order, gap = gap or 0, x = nudge and nudge.x or 0,
            y = nudge and nudge.y or 0 }
        layout(plate)
    end
    local ok = stacked[frame] ~= nil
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
