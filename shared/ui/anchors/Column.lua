-- Column anchor: the frames under the character stand in one column, on one mover titled "Column". The column has a
-- width of its own, which the parts in its middle take, and the screen's scale through its frame on the screen anchor.
-- A new width reaches the column and every part at once, when aura buttons are open to the addon: the timer rows take
-- it, and no part may draw at a width the rows do not have yet.
-- Each part has a slot. The middle stack hangs from the column's top edge, each part under the one above. The side
-- stacks hang beside a slot of the middle, outside the column's width: the left beside the timer list, so Death Mark
-- stays by the timers, the right beside the column's top.
-- Every part hangs from a foot, a 1x1 frame that never hides, and the foot of the next part in its stack hangs from
-- the part's bottom. A hidden part collapses (SetCollapsesLayout): the foot below takes the part's own anchor, and the
-- next part moves up into its place, in combat too, so a part that is off leaves no hole. Lua links the feet only out
-- of combat, from sizes the addon set itself; nothing hangs from the bottom of the timer list, whose rows come and go
-- as the client shows auras, and no part hangs from an aura button. The list keeps room for one row, so the column's
-- frame, which the client keeps on the screen, never grows with the rows the list may show.
local _, ns = ...

local Store, Gate = ns.platform.Store, ns.platform.Gate

local GAP = 8
-- The widths the column takes, in pixels at scale 1: the lowest, the highest and the step; Store holds the default.
local LOW, HIGH, STEP = 60, 400, 5
-- The slots, by name: the stack each stands in, in order.
local SLOTS = {
    resources = { stack = "middle", order = 1 },
    timers = { stack = "middle", order = 2 },
    deathMark = { stack = "left", order = 1 },
    weapons = { stack = "right", order = 1 },
    stealth = { stack = "right", order = 2 },
}
-- How each stack hangs: by which point of a part, from which side of the part above, and beside which middle slot.
local STACKS = {
    middle = { point = "TOP", below = "BOTTOM" },
    left = { point = "TOPRIGHT", below = "BOTTOMRIGHT", beside = "timers", side = -1 },
    right = { point = "TOPLEFT", below = "BOTTOMLEFT", beside = "resources", side = 1 },
}
-- The slots of each stack in order.
local ORDER = {}
for name, slot in pairs(SLOTS) do
    ORDER[slot.stack] = ORDER[slot.stack] or {}
    table.insert(ORDER[slot.stack], name)
end
for _, names in pairs(ORDER) do
    table.sort(names, function(a, b) return SLOTS[a].order < SLOTS[b].order end)
end

local Column = {}
ns.ui.anchors = ns.ui.anchors or {}
ns.ui.anchors.Column = Column

-- root: the column's frame on the screen; feet: slot -> its foot; parts: slot -> its frame; slotOf: frame -> its
-- slot; sized: the middle parts whose size changes relink the column; drawn: the width the column and its parts have
-- now, nil until the first read.
local root
local feet, parts, slotOf, sized = {}, {}, {}, {}
local waiting = false
local watchers = {}
local drawn

-- A saved width as the column takes it: a number on the step between LOW and HIGH, the default for anything else.
local function widthOf(value)
    if type(value) ~= "number" or value ~= value then return 120 end
    value = LOW + math.floor((value - LOW) / STEP + 0.5) * STEP
    return math.min(math.max(value, LOW), HIGH)
end

-- Hangs every foot and part, sizes the column's frame to its width and its middle stack, out of combat. Sizes come
-- from frames the addon sized itself, never from an aura button. A part wider than the column may stand out of the
-- frame: the frame's width is the column's alone, so its centre stays put whatever point it hangs by.
local function relink()
    waiting = false
    local width = Column.DrawnWidth()
    local bottom = 0
    local above = nil
    for _, name in ipairs(ORDER.middle) do
        local foot, part = feet[name], parts[name]
        foot:ClearAllPoints()
        if above then
            foot:SetPoint("TOP", above, "BOTTOM", 0, -GAP)
        else
            foot:SetPoint("TOP", root, "TOP", 0, 0)
        end
        if part then
            part:SetParent(root)
            part:ClearAllPoints()
            part:SetPoint("TOP", foot, "TOP")
            part:SetCollapsesLayout(true)
            bottom = (above and bottom - GAP or 0) - part:GetHeight()
            above = part
        end
    end
    for _, stack in ipairs({ "left", "right" }) do
        local how = STACKS[stack]
        local edge = width / 2
        local head = parts[how.beside]
        if stack == "right" and head then edge = math.max(edge, head:GetWidth() / 2) end
        above = nil
        for _, name in ipairs(ORDER[stack]) do
            local foot, part = feet[name], parts[name]
            foot:ClearAllPoints()
            if above then
                foot:SetPoint(how.point, above, how.below, 0, -GAP)
            else
                foot:SetPoint(how.point, feet[how.beside], "TOP", how.side * (edge + GAP), 0)
            end
            if part then
                part:SetParent(root)
                part:ClearAllPoints()
                part:SetPoint(how.point, foot, how.point)
                part:SetCollapsesLayout(true)
                above = part
            end
        end
    end
    root:SetSize(width, math.max(-bottom, 1))
    root:SetShown(next(parts) ~= nil)
end

local function schedule()
    if waiting or not root then return end
    waiting = true
    Gate.When("protected", relink)
end

local function newRoot()
    root = CreateFrame("Frame", nil, UIParent)
    root:Hide()
    for name in pairs(SLOTS) do
        local foot = CreateFrame("Frame", nil, root)
        foot:SetSize(1, 1)
        feet[name] = foot
    end
    ns.ui.anchors.Screen(root, Store.Get("column"), "Column")
end

-- A frame leaving the column, for Screen, Unpin and the other anchors.
ns.ui.anchors.Hold(function(frame)
    local name = slotOf[frame]
    if not name then return end
    slotOf[frame] = nil
    if parts[name] == frame then parts[name] = nil end
    schedule()
end)

-- Puts frame in the column's slot, a name from SLOTS, now or after combat; the frame takes the column's place and
-- scale and leaves every other anchor. A frame the feature hides stays in its slot, and the parts below close up.
-- Unpin takes it out. The frame's size is what the feature set; a part of the middle stack that changes size moves
-- the parts under it after combat.
function Column.Dock(frame, slot)
    if not SLOTS[slot] then
        local names = {}
        for name in pairs(SLOTS) do names[#names + 1] = name end
        table.sort(names)
        error(("Column.Dock: unknown slot %s; the slots are %s"):format(tostring(slot), table.concat(names, ", ")), 2)
    end
    if not root then newRoot() end
    ns.ui.anchors.Unpin(frame)
    local held = parts[slot]
    if held and held ~= frame then slotOf[held] = nil end
    parts[slot] = frame
    slotOf[frame] = slot
    if SLOTS[slot].stack == "middle" and not sized[frame] then
        sized[frame] = true
        frame:HookScript("OnSizeChanged", schedule)
    end
    schedule()
end

-- The frames in the column now, by slot: for checks and the probe. Features keep their own frames.
function Column.Parts()
    local out = {}
    for name, part in pairs(parts) do out[name] = part end
    return out
end

-- The column's width the player chose, in pixels at scale 1, and the widths it takes: the lowest, the highest and the
-- step. The settings window shows it.
function Column.Width()
    return widthOf(Store.Get("columnWidth"))
end

-- The width the column and its parts have now, in pixels at scale 1: the parts draw at it. It is the chosen width,
-- or the one before while a new one waits for aura buttons to open.
function Column.DrawnWidth()
    drawn = drawn or Column.Width()
    return drawn
end

function Column.Widths()
    return LOW, HIGH, STEP
end

-- Saves width, on the step and in range. The column and every watcher take it together, now or once aura buttons
-- are open to the addon.
function Column.SetWidth(width)
    Store.Set("columnWidth", widthOf(width))
    Gate.When("auraFrames", function()
        drawn = Column.Width()
        for _, fn in pairs(watchers) do fn(drawn) end
        schedule()
    end)
end

-- fn(width) runs after every SetWidth and Reset, out of combat with aura buttons open to the addon: for the parts that
-- draw at the column's width, the resources and the timer list. Returns an object with Stop().
function Column.OnWidthChange(fn)
    local handle = {}
    watchers[handle] = fn
    function handle.Stop() watchers[handle] = nil end
    return handle
end

-- Back to the default place on the screen and the default width.
function Column.Reset()
    ns.ui.anchors.Reset(Store.Get("column"))
    Column.SetWidth(Store.Reset("columnWidth"))
end
