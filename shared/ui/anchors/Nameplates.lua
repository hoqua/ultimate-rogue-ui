-- Nameplates anchor: which nameplates are on screen, and the health bar and cast bar of each, so a frame can sit
-- beside the health bar, in the row of marks beside it, or in the stack under the cast bar. Plates are tracked once
-- here for every feature.
local _, ns = ...

local Secret = ns.platform.Secret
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
    if not Secret.Is(value) and type(value) == "table" then return value end
end
local function partsOf(plate)
    local plater = frameOr(plate.unitFrame)
    local health = plater and frameOr(plater.healthBar)
    if health then return health, frameOr(plater.castBar) end
    local blizzard = frameOr(plate.UnitFrame)
    if blizzard then
        local container = frameOr(blizzard.HealthBarsContainer)
        local bar = frameOr(blizzard.healthBar) or (container and frameOr(container.healthBar))
        return bar, frameOr(blizzard.CastBarsContainer)
    end
end

-- Preserve the row's first refusal, even if a later test frame attaches without it. A separate icon or
-- stack on the same plate may encounter a different restriction.
local failures = setmetatable({}, { __mode = "k" })
function Nameplates.RowFailure(unit)
    return failures[C_NamePlate.GetNamePlateForUnit(unit)]
end

local function report(plate, row, call, value)
    local reason = Secret.Is(value) and "secret" or type(value) == "string" and value or "unknown error"
    local line = call .. ": " .. reason:sub(1, 240)
    if row then failures[plate] = failures[plate] or line end
    EventRegistry:TriggerEvent("RogueUI.PlateFailure", line)
    return line
end

local function readParts(plate)
    local ok, bar, cast = pcall(partsOf, plate)
    if not ok then return nil, nil, report(plate, true, "partsOf", bar) end
    return bar or plate, cast
end

local function invoke(object, method, ...)
    return object[method](object, ...)
end

-- A higher draw level and clearance above the cast bar are optional. Only the anchor is essential. Protect the
-- lookup as well as the call, since forbidden objects can raise on indexing. Never inspect a secret result.
local function place(frame, plate, bar, cast, where, relative, x, y, previousLift)
    local first
    local function step(object, method, ...)
        local ok, value = pcall(invoke, object, method, ...)
        if not ok or Secret.Is(value) then
            if not first then
                local who = object == frame and "frame" or object == cast and "cast" or "bar"
                first = report(plate, previousLift ~= nil, who .. ":" .. method, value)
            end
            return false
        end
        return true, value
    end

    -- Leave room for a wide stack below the cast bar. If geometry is unavailable, centre the mark.
    local function lift()
        local _, height = step(frame, "GetHeight")
        local _, barHeight = step(bar, "GetHeight")
        if type(height) ~= "number" or type(barHeight) ~= "number" or height <= barHeight then return 0 end
        local room = CAST_RESERVE
        if cast then
            local _, bottom = step(bar, "GetBottom")
            local _, castBottom = step(cast, "GetBottom")
            if type(bottom) ~= "number" or type(castBottom) ~= "number" then return 0 end
            room = math.max(bottom - castBottom, 0)
        end
        return math.max((height - barHeight) / 2 - room, 0)
    end

    -- Never keep a recycled slot parented to the previous unit if this plate refuses children.
    if not step(frame, "SetParent", plate) and not step(frame, "SetParent", UIParent) then return false, 0, first end
    local _, level = step(bar, "GetFrameLevel")
    if type(level) == "number" then step(frame, "SetFrameLevel", level + 5) end
    if not step(frame, "ClearAllPoints") then return false, 0, first end
    local raised = where.beside and lift() or 0
    if step(frame, "SetPoint", where[1], relative, where[2], x, y + raised - (previousLift or 0)) then
        return true, raised, first
    end
    -- Only the first mark sits on the bar. The rest still follow one another, even on the fallback edge.
    if relative == bar and bar ~= plate and step(frame, "ClearAllPoints") then
        return step(frame, "SetPoint", where[1], plate, where[2], x, y), 0, first
    end
    return false, 0, first
end

-- Which edge of the health bar the frame sits on: the frame's point, the bar's point, and the offset direction. Below
-- the bar is the cast bar, and a frame goes under that through Below. Beside the bar a frame is centred on the bar's
-- middle, lifted only as far as lift says. CENTER is for a frame that shows on the unit itself rather than on its plate: its centre on the
-- bar's centre, offset pixels down, on the body under the plate, over the cast bar and the stack if offset is small.
local BELOW = { "TOP", "BOTTOM" }
local SIDES = {
    TOP = { "BOTTOM", "TOP", 0, 1, row = true },
    LEFT = { "RIGHT", "LEFT", -1, 0, beside = true, row = true },
    RIGHT = { "LEFT", "RIGHT", 1, 0, beside = true, row = true },
    CENTER = { "CENTER", "CENTER", 0, -1 },
}

-- Plater's icons beside its health bar (Plater.lua): the indicators, elite, rare, faction, pet, quest and the like, 10
-- to 12 pixels each in a line from the bar's edge outwards (Plater.AddIndicator), and the raid mark, 22 by 22, off the
-- edge of the unit frame around the bar (Plater.UpdatePlateRaidMarker). Plater's side 2 puts them on the left, 6 on the
-- right. Its default profile puts both on the left, level with the row's marks and drawn over them.
local PLATER_SIDE = { LEFT = 2, RIGHT = 6 }

-- How far out on side region's edge is, in screen pixels.
local function outward(region, side)
    local edge = side == "LEFT" and -region:GetLeft() or region:GetRight()
    return edge * region:GetEffectiveScale()
end

-- The outermost of Plater's icons shown on side of plate, for the row there to start past, or nil: the last indicator,
-- or the raid mark where it reaches farther. Where their geometry is secret the raid mark wins: Plater hangs it off the
-- unit frame, which by default is wider than the bar by more than its two or three indicators reach.
local function platerEnd(plate, side)
    local profile = PLATER_SIDE[side] and Plater and Plater.db.profile
    if not profile then return nil end
    local icons, raid = plate.IconIndicators, plate.unitFrame.PlaterRaidTargetFrame
    local last = profile.indicator_anchor.side == PLATER_SIDE[side] and icons.Next > 1 and icons[icons.Next - 1]
    if not (profile.indicator_raidmark_anchor.side == PLATER_SIDE[side] and raid.RaidTargetIcon:IsShown()) then
        return last or nil
    end
    if not last then return raid end
    local ok, nearer = pcall(function() return outward(raid, side) < outward(last, side) end)
    return ok and nearer and last or raid
end

-- The stack under the cast bars and the rows of marks beside the health bars: frame -> { plate, order, gap, x, y,
-- beside, side } for every frame in one, x and y its nudge. beside is true for a frame in a row, side the row it named
-- or nil for the row the plate's other marks stand in. rank keeps frames of equal order in the order they first joined.
local stacked = {}
local ranks = setmetatable({}, { __mode = "k" })
local joined = 0

-- Lays out the stack and the rows of one plate, by order. In the stack the first frame stands gap pixels under the
-- cast bar, each next gap pixels under the one before, each moved by its nudge. A frame nudged up or down takes the
-- frames under it along, so the gaps stay; one nudged sideways moves alone. Only anchors are set, so the stack reads
-- nothing of the plate's geometry, which may be secret; a row reads it only through lift, which takes a secret as
-- nothing. A frame the plate refuses leaves its stack or row hidden, and the next takes its place.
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
    local edge, cast = readParts(plate)
    -- shift: how far sideways the frame above was nudged, which a frame under it takes back.
    local above, reserve, shift = cast, 0, 0
    if not cast then above, reserve = edge, CAST_RESERVE end
    -- The rows beside the bar: side -> { frame, raised }, the last frame in the row and how far lift raised it. A frame
    -- that names no side joins the row of the first that names one, or the left one.
    local rows, follow = {}, nil
    for _, frame in ipairs(list) do
        follow = follow or stacked[frame].side
    end
    follow = follow or "LEFT"
    for _, frame in ipairs(list) do
        local entry = stacked[frame]
        local side = entry.side or follow
        local placed, raised
        if edge and entry.beside then
            local where, last = SIDES[side], rows[side]
            local function after(relative)
                return place(frame, plate, edge, cast, where, relative, where[3] * entry.gap, where[4] * entry.gap,
                    last and last.raised or 0)
            end
            -- The first mark stands past Plater's icons on its side, or next to the bar if it cannot.
            local ok, start = pcall(platerEnd, plate, side)
            start = not last and ok and not Secret.Is(start) and start or nil
            placed, raised = after(last and last.frame or start or edge)
            if not placed and start then placed, raised = after(edge) end
            if placed then rows[side] = { frame = frame, raised = raised } end
        elseif edge then
            placed = place(frame, plate, edge, cast, BELOW, above, entry.x - shift,
                entry.y - reserve - entry.gap)
        end
        if placed and not entry.beside then
            above, reserve, shift = frame, 0, entry.x
        elseif not placed then
            stacked[frame] = nil
            frame:Hide()
        end
    end
end

-- Takes a frame out of the stack or row it is in; the frames under it move up, those past it close up.
local function leave(frame)
    local entry = stacked[frame]
    if not entry then return end
    stacked[frame] = nil
    layout(entry.plate)
end
ns.ui.anchors.Hold(leave)

-- Plater shows, hides and moves its icons beside the bar when it updates a plate: the rows of that plate follow.
-- Hooked with the first plate, by which time Plater, if it runs, has loaded.
local hooked
local function followPlater()
    if hooked or not Plater then return end
    hooked = true
    local function follow(plate)
        for _, entry in pairs(stacked) do
            if entry.plate == plate then return layout(plate) end
        end
    end
    hooksecurefunc(Plater, "UpdateIndicators", follow)
    hooksecurefunc(Plater, "UpdatePlateRaidMarker", follow)
end

ns.platform.Events.Listen({
    NAME_PLATE_UNIT_ADDED = function(unit)
        followPlater()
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
        failures[plate] = nil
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

-- Puts frame on the plate of unit, offset pixels from the health bar's side: centred above it, centred beside it, or with CENTER centred under the bar's centre, on the unit's body. nudge, { x, y } in pixels or nil, moves it
-- from there, as an offset option the player sets. The frame becomes the plate's child, so it hides and scales with
-- the plate. Only the frame itself is called on, so it may hold an aura container whose buttons the client locks
-- while auras are secret: the buttons hang from the frame and never the other way round. For frames that are not
-- secure only: a secure one cannot follow a plate in combat.
-- Returns false, with the frame hidden, when the unit has no plate or the plate refuses the anchor, as plates with
-- secret geometry in dungeons may. The second result names the first failed step, even on success via a fallback.
function Nameplates.Attach(frame, unit, side, offset, nudge)
    local where = assert(SIDES[side], "side must be TOP, LEFT, RIGHT or CENTER; under the plate use Nameplates.Below")
    offset = offset or 0
    local x, y = where[3] * offset, where[4] * offset
    if nudge then x, y = x + nudge.x, y + nudge.y end
    ns.ui.anchors.Unpin(frame)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then
        frame:Hide()
        return false
    end
    local edge, cast, failure = readParts(plate)
    if not edge then
        frame:Hide()
        return false, failure
    end
    local ok, _, first = place(frame, plate, edge, cast, where, edge, x, y)
    frame:SetShown(ok)
    return ok, first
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

-- Puts frame in the row of marks beside the health bar of unit's plate, on side, LEFT, RIGHT or TOP, or with side nil
-- in the row where the plate's other marks stand: that of the first frame by order that names a side, or the left
-- one. Frames of one row stand by order, lowest next to the bar: each gap pixels past the one before it, the first gap
-- pixels off the bar. Beside the bar each is centred on the bar's middle, lifted as Attach lifts a frame, so it stays
-- above the stack under the cast bar. The frame becomes the plate's child, as with Attach. It leaves the row when
-- another anchor places it, Unpin included, or when its plate goes away, and the frames past it close up: a feature
-- unpins a mark it stops showing, as a hidden frame keeps its place. Returns false, with the frame hidden, when the
-- unit has no plate or the plate refuses it.
function Nameplates.Beside(frame, unit, side, order, gap)
    assert(side == nil or SIDES[side] and SIDES[side].row, "side must be LEFT, RIGHT, TOP or nil")
    assert(type(order) == "number", "order must be a number")
    ns.ui.anchors.Unpin(frame)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if plate then
        if not ranks[frame] then
            joined = joined + 1
            ranks[frame] = joined
        end
        stacked[frame] = { plate = plate, order = order, gap = gap or 0, x = 0, y = 0, beside = true, side = side }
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
