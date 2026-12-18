-- Column anchor: the frames under the character stand in one column, on one mover titled "Column". The column takes
-- the screen's scale through its frame on the screen anchor. Each part in its middle has a width of its own, a
-- feature's option: the resources theirs, the timer list the timers'. Every middle part hangs from the column's
-- centre line, so parts of different widths stay centred on one axis.
-- Each part has a slot. The middle stack hangs from the column's top edge, each part under the one above. The side
-- stack hangs right of the column's top, outside the widest middle part.
-- Every part hangs from a foot, a 1x1 frame that never hides, and the foot of the next part in its stack hangs from
-- the part's bottom. A hidden part collapses (SetCollapsesLayout): the foot below takes the part's own anchor, and the
-- next part moves up into its place, in combat too, so a part that is off leaves no hole. Lua links the feet only out
-- of combat, from sizes the addon set itself; nothing hangs from the bottom of the timer list, whose rows come and go
-- as the client shows auras, and no part hangs from an aura button. The list keeps room for one row, so the column's
-- frame, which the client keeps on the screen, never grows with the rows the list may show.
local _, ns = ...

local Store, Gate = ns.platform.Store, ns.platform.Gate

local GAP = 8
-- The widths a middle part may take, in pixels at scale 1: the lowest, the highest, the step and the default.
local LOW, HIGH, STEP, WIDTH = 60, 400, 5, 120
-- The slots, by name: the stack each stands in, in order.
local SLOTS = {
    resources = { stack = "middle", order = 1 },
    timers = { stack = "middle", order = 2 },
    weapons = { stack = "side", order = 1 },
    stealth = { stack = "side", order = 2 },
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
-- slot; sized: the middle parts whose size changes relink the column.
local root
local feet, parts, slotOf, sized = {}, {}, {}, {}
local waiting = false

-- Hangs every foot and part, sizes the column's frame to its widest middle part and its middle stack, out of combat.
-- Sizes come from frames the addon sized itself, never from an aura button. The frame hangs by its top edge's centre,
-- so its centre stays put whatever width it takes.
local function relink()
    waiting = false
    local width = 1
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
            width = math.max(width, part:GetWidth())
            above = part
        end
    end
    local edge = width / 2
    above = nil
    for _, name in ipairs(ORDER.side) do
        local foot, part = feet[name], parts[name]
        foot:ClearAllPoints()
        if above then
            foot:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -GAP)
        else
            foot:SetPoint("TOPLEFT", feet.resources, "TOP", edge + GAP, 0)
        end
        if part then
            part:SetParent(root)
            part:ClearAllPoints()
            part:SetPoint("TOPLEFT", foot, "TOPLEFT")
            part:SetCollapsesLayout(true)
            above = part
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

-- The widths a middle part may take, in pixels at scale 1: the lowest, the highest, the step and the default. For the
-- features whose parts stand in the middle, which offer their width as an option.
function Column.Widths()
    return LOW, HIGH, STEP, WIDTH
end

-- Back to the default place on the screen. The widths are the features' options.
function Column.Reset()
    ns.ui.anchors.Reset(Store.Get("column"))
end
