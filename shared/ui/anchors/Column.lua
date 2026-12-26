-- Column anchor: the frames under the character, its parts, stand in one column by default, and each moves on its own
-- once the player drags it. Each part has a slot and a box: a frame on the screen anchor, the size of the part, with
-- the part's own mover titled after the slot. A box shows nothing itself and never hides, so a part that is off or
-- hidden keeps a mover the player can place.
-- Two layouts, in UltimateRogueUIDB.column. Column, the default: the boxes stand where the column puts them. Free, once
-- column.free holds a layout for every slot: each box stands at its own saved point. The first drop of any box turns
-- Column into Free, every other box saved where it stands, so nothing moves but the dragged one. A right click puts a
-- box where the column would put it, and so does ResetSlot, a feature's reset; once every box stands where the column
-- puts it, the layout is Column again. The reset in General's header goes back to Column.
-- The column: the middle stack hangs from the column's top edge, each part under the one above, every part hanging
-- from the centre line, so parts of different widths stay centred on one axis; each part in the middle has a width of
-- its own, a feature's option. The side stack hangs right of the column's top, outside the widest middle part. The
-- column's frame stands at column.point on the screen anchor, with no mover, and carries the screen's scale.
-- Every slot hangs from a foot, a 1x1 frame in the column that never hides. Locked in Column, the parts stand in the
-- column on their feet, the foot of the next part in a stack hanging from the part's bottom, and a hidden part
-- collapses (SetCollapsesLayout): the foot below takes the part's own anchor, and the next part moves up into its
-- place, in combat too, so a part that is off leaves no hole. Otherwise, unlocked or Free, each part stands in its box,
-- and the feet keep room for every slot at the size its part last had, so the boxes of Column never overlap, and a
-- foot is where the column puts its slot. Lua links the feet from sizes the addon set itself, out of combat, or in
-- combat while no secure frame stands in the column, as after a /reload mid-fight, before the secure parts came;
-- nothing hangs from the bottom of the timer list, whose rows come and go as the client shows auras, and no part hangs
-- from an aura button. The list keeps room for one row, so the column's frame, which the client keeps on the screen,
-- never grows with the rows the list may show; only its samples in test mode, out of combat, make it taller.
-- Opacity: the column's frame and every box take one alpha, so every part fades in either layout, and an alpha a
-- feature sets on its own part, such as the range dim, multiplies with it. Out of combat the column stands at the
-- player's opacity, at full while he is stealthed or has a living target he can attack; in a vehicle, on a flight
-- path or in a pet battle it is unseen, if he chose so. Unlocked, it stands at full, movers and all. Only alpha
-- changes, which the client allows in combat, so a secure part never hides or moves for it.
local _, ns = ...

local Store, Gate, Secret = ns.platform.Store, ns.platform.Gate, ns.platform.Secret

local GAP = 8
-- The widths a middle part may take, in pixels at scale 1: the lowest, the highest, the step and the default.
local LOW, HIGH, STEP, WIDTH = 60, 400, 5, 160
-- The size of a slot whose part has shown none yet, such as one whose feature was off since login: one timer row.
local FALLBACK = { WIDTH, 24 }
-- Room for the title tab of a mover, in UIParent units: the screen anchor's tab is 16 high on a lift of up to 3, the
-- column's gap gives at least 4 more at the lowest scale, and a title may be wider than its box. While the movers show,
-- each box under another in its stack stands this much lower than its part would in the column, and the side stack
-- this much further right, so no title covers a box or a title. A box's tab hangs from the point its part hangs by:
-- centred over a middle part, from the left edge of a side part, so a side title wider than its box grows away from
-- the middle.
local TITLE_ROOM = 16
-- The slots, by name: the stack each stands in, in order, and the title on its mover.
local SLOTS = {
    resources = { stack = "middle", order = 1, title = "Resources" },
    timers = { stack = "middle", order = 2, title = "Timers" },
    stealth = { stack = "side", order = 1, title = "Stealth Blockers" },
    weapons = { stack = "side", order = 2, title = "Poisons & Buffs" },
}
-- The point a part of each stack hangs by, and the point of the part above it its foot hangs from.
local HANG = { middle = "TOP", side = "TOPLEFT" }
local UNDER = { middle = "BOTTOM", side = "BOTTOMLEFT" }
-- Where those points sit on a frame, as shares of its width and height from its bottom left corner.
local SHARES = { TOP = { 0.5, 1 }, TOPLEFT = { 0, 1 } }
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

-- root: the column's frame on the screen; feet: slot -> its foot; boxes: slot -> its box; placed: slot -> the layout
-- its box stands on now; spots: slot -> the layout of its box in Column, its foot's point; parts: slot -> its frame;
-- slotOf: frame -> its slot; sized: the parts whose size changes relink the column; seen: slot -> { width, height },
-- the last size its part had.
local root
local feet, boxes, placed, spots, parts, slotOf, sized, seen = {}, {}, {}, {}, {}, {}, {}, {}
local waiting = false
-- fighting: in combat, by PLAYER_REGEN_*, which come before InCombatLockdown turns; petBattle: in a pet battle, by
-- PET_BATTLE_OPENING_START and PET_BATTLE_CLOSE, the client's only word on it in its API documentation.
local fighting, petBattle = InCombatLockdown(), false

-- Whether the player is at grips with something: in combat, stealthed, or with a living target he can attack. A
-- target whose attackability the client will not say counts.
local function engaged()
    if fighting or IsStealthed() then return true end
    if not UnitExists("target") or UnitIsDeadOrGhost("target") then return false end
    local ok, enemy = pcall(UnitCanAttack, "player", "target")
    return not ok or Secret.Is(enemy) or enemy == true
end

-- Whether something else drives the character: a vehicle with its own bar, a flight path, a pet battle.
local function away()
    return petBattle or UnitHasVehicleUI("player") or UnitOnTaxi("player")
end

local function opacity()
    if not Store.Get("locked") then return 1 end
    if Store.Get("hideAway") and away() then return 0 end
    return engaged() and 1 or Store.Get("fade") / 100
end

local function fade()
    if not root then return end
    local alpha = opacity()
    root:SetAlpha(alpha)
    for _, box in pairs(boxes) do box:SetAlpha(alpha) end
end

local function hangOf(name) return HANG[SLOTS[name].stack] end
-- How far right of and under its foot a slot's box stands, in UIParent units: a title's room right of the middle for
-- the side stack, and a title's room for every box above it in its stack.
local function shiftOf(name)
    local slot = SLOTS[name]
    return slot.stack == "side" and TITLE_ROOM or 0, -(slot.order - 1) * TITLE_ROOM
end

-- The size a slot takes: its part's, read from a frame the addon sized itself, never from an aura button, or the last
-- one its part had.
local function sizeOf(name)
    local part = parts[name]
    if part then
        local width, height = part:GetSize()
        if width >= 1 and height >= 1 then seen[name] = { width, height } end
    end
    return seen[name] or FALLBACK
end

-- Where frame's point stands on the screen, as a layout point on UIParent's centre in UIParent units, so a box pinned
-- there stays where it is.
local function pointOf(frame, point)
    local x, y = frame:GetCenter()
    local width, height = frame:GetSize()
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local share = SHARES[point]
    local screenWidth, screenHeight = UIParent:GetSize()
    return { point, "UIParent", "CENTER", (x + (share[1] - 0.5) * width) * ratio - screenWidth / 2,
        (y + (share[2] - 0.5) * height) * ratio - screenHeight / 2 }
end

-- Where the column puts a slot's box while the movers show, as a layout on UIParent: for a right click in Free.
local function homeOf(name)
    local point = pointOf(feet[name], hangOf(name))
    local dx, dy = shiftOf(name)
    point[4], point[5] = point[4] + dx, point[5] + dy
    return { point = point }
end

-- The saved Free layout, or nil in Column. A slot with no valid layout there takes its place in the column.
local function freeLayout()
    local free = Store.Get("column").free
    if type(free) ~= "table" then return nil end
    for name in pairs(SLOTS) do
        local layout = free[name]
        if not (type(layout) == "table" and type(layout.point) == "table") then free[name] = homeOf(name) end
    end
    return free
end

-- Whether every box of the Free layout stands where the column puts it while the movers show, to half a pixel.
local function everyHome(free)
    for name in pairs(SLOTS) do
        local saved, home = free[name].point, homeOf(name).point
        if saved[1] ~= home[1] or saved[2] ~= home[2] or saved[3] ~= home[3]
            or math.abs(saved[4] - home[4]) > 0.5 or math.abs(saved[5] - home[5]) > 0.5 then
            return false
        end
    end
    return true
end

local schedule

-- A box dropped somewhere new. In Column the layout turns Free with the dropped box where it landed; freeLayout saves
-- every other box at its place in the column, where it stands now. The dropped box's Column layout, which holds the
-- drop now, is made again.
local function moved(box)
    local column = Store.Get("column")
    if type(column.free) == "table" then return end
    for name in pairs(SLOTS) do
        if boxes[name] == box then
            column.free = { [name] = { point = pointOf(box, hangOf(name)) } }
            spots[name] = nil
        end
    end
    schedule()
end

-- Hangs every foot, part and box, out of combat, and sizes the column's frame to its widest middle part and its
-- middle stack. The column's frame hangs by its top edge's centre, so its centre stays put whatever width it takes.
-- It draws nothing and stays shown, so its feet always have a place to read.
local function relink()
    waiting = false
    local loose = type(Store.Get("column").free) == "table" or not Store.Get("locked")
    local sizes, width, height = {}, 1, 0
    for name in pairs(SLOTS) do sizes[name] = sizeOf(name) end
    for _, name in ipairs(ORDER.middle) do
        if loose or parts[name] then
            width = math.max(width, sizes[name][1])
            height = height + (height > 0 and GAP or 0) + sizes[name][2]
        end
    end
    local tops = { middle = { "TOP", root, "TOP", 0, 0 }, side = { "TOPLEFT", root, "TOP", width / 2 + GAP, 0 } }
    for stack, names in pairs(ORDER) do
        local hang, at = HANG[stack], tops[stack]
        for _, name in ipairs(names) do
            local foot, part, box = feet[name], parts[name], boxes[name]
            foot:ClearAllPoints()
            foot:SetPoint(unpack(at))
            box:SetSize(unpack(sizes[name]))
            if part then
                part:SetParent(loose and box or root)
                part:ClearAllPoints()
                part:SetPoint(hang, loose and box or foot, hang)
                part:SetCollapsesLayout(true)
            end
            if loose then
                at = { hang, foot, hang, 0, -(sizes[name][2] + GAP) }
            elseif part then
                at = { hang, part, UNDER[stack], 0, -GAP }
            end
        end
    end
    root:SetSize(width, math.max(height, 1))
    root:Show()
    local free = freeLayout()
    if free and everyHome(free) then
        Store.Get("column").free = nil
        free = nil
    end
    for name, slot in pairs(SLOTS) do
        spots[name] = spots[name] or { point = { hangOf(name), feet[name], hangOf(name), shiftOf(name) } }
        local layout = free and free[name] or spots[name]
        if placed[name] ~= layout then
            placed[name] = layout
            local home = free and function() return homeOf(name) end or nil
            ns.ui.anchors.Screen(boxes[name], layout, slot.title, home, moved, hangOf(name))
        end
    end
end

-- Whether Lua may link the column now: every frame relink moves may move now. A part leaves its old parent as it is,
-- so the column's frame and the boxes are asked too.
local function linkable()
    local movable = ns.ui.anchors.Movable
    if not movable(root) then return false end
    for name in pairs(SLOTS) do
        if not movable(boxes[name]) or parts[name] and not movable(parts[name]) then return false end
    end
    return true
end

schedule = function()
    if waiting or not root then return end
    if linkable() then return relink() end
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
        boxes[name] = CreateFrame("Frame", nil, UIParent)
    end
    ns.ui.anchors.Screen(root, Store.Get("column"))
    fade()
end

-- The flight path's flag may turn a moment after control goes, so it is read again then.
local TAXI_LAG = 0.5
ns.platform.Events.Listen({
    PLAYER_REGEN_DISABLED = function()
        fighting = true
        fade()
    end,
    PLAYER_REGEN_ENABLED = function()
        fighting = false
        fade()
    end,
    PET_BATTLE_OPENING_START = function()
        petBattle = true
        fade()
    end,
    PET_BATTLE_CLOSE = function()
        petBattle = false
        fade()
    end,
    PLAYER_CONTROL_LOST = function()
        fade()
        C_Timer.After(TAXI_LAG, fade)
    end,
    PLAYER_CONTROL_GAINED = fade,
    PLAYER_TARGET_CHANGED = fade,
    UPDATE_STEALTH = fade,
    UNIT_ENTERED_VEHICLE = fade,
    UNIT_EXITED_VEHICLE = fade,
    PLAYER_ENTERING_WORLD = fade,
}, "player")

-- A frame leaving the column, for Screen, Unpin and the other anchors.
ns.ui.anchors.Hold(function(frame)
    local name = slotOf[frame]
    if not name then return end
    slotOf[frame] = nil
    if parts[name] == frame then parts[name] = nil end
    schedule()
end)

-- Unlocked, every part stands in its box at full opacity; locked in Column, the parts stand in the column again.
ns.ui.anchors.OnLock(function()
    fade()
    schedule()
end)

-- Puts frame in the column's slot, a name from SLOTS, now or after combat; the frame takes its box's or the column's
-- place and scale and leaves every other anchor. A frame the feature hides stays in its slot; in Column the parts below
-- close up. Unpin takes it out. The frame's size is what the feature set; a part that changes size moves the parts
-- around it after combat.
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
    if not sized[frame] then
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

-- The column's own frame and each slot's box, by slot, or nil before the first part came: for checks.
function Column.Frames()
    local out = {}
    for name, box in pairs(boxes) do out[name] = box end
    return root, out
end

-- The widths a middle part may take, in pixels at scale 1: the lowest, the highest, the step and the default. For the
-- features whose parts stand in the middle, which offer their width as an option.
function Column.Widths()
    return LOW, HIGH, STEP, WIDTH
end

-- A cue is an icon CUE pixels wide left of the resources' bars, centred on their band: the first CUE_GAP off the bars, the
-- next CUE_APART past it, so the theme's frames, up to CUE_FRAME out of each icon, keep 2 apart. The frame keeps to the
-- band, or in the column reaches CUE_OVER past it: the timers' icons, their own frames counted, start 5 under the bars.
-- The combo points on their own stand 96 off the bars by default, past two cues.
local CUE, CUE_GAP, CUE_FRAME, CUE_OVER = 40, 4, 3, 4
local CUE_APART = 2 * CUE_FRAME + 2

-- Where the nth cue stands by a bar height pixels tall: its side, and the x and y of its RIGHT from the bar's LEFT. above
-- is the height of the bar gap pixels over it that shares the band, or 0. onPlate is true for a bar in the stack under a
-- nameplate's cast bar, where the cue keeps to the band.
function Column.Cue(n, height, above, gap, onPlate)
    local rise = above > 0 and above + gap or 0
    local room = height + rise - 2 * CUE_FRAME + (onPlate and 0 or 2 * CUE_OVER)
    local side = math.max(math.min(CUE, room), 8)
    return side, -CUE_GAP - (n - 1) * (side + CUE_APART), rise / 2
end

-- Puts one slot's box back where the column puts it, as a right click on its mover does, now or after combat; the
-- layout turns Column again once no box stands elsewhere. For a feature's reset, whose part stands in that slot.
function Column.ResetSlot(slot)
    assert(SLOTS[slot], "Column.ResetSlot: unknown slot " .. tostring(slot))
    local free = Store.Get("column").free
    if type(free) ~= "table" then return end
    free[slot] = nil
    schedule()
end

-- The column's opacity out of combat, in percent: for the settings window.
function Column.Fade()
    return Store.Get("fade")
end

function Column.SetFade(percent)
    Store.Set("fade", percent)
    fade()
end

-- Whether the column is unseen in a vehicle, on a flight path and in a pet battle: for the settings window.
function Column.HidesAway()
    return Store.Get("hideAway")
end

function Column.SetHidesAway(hides)
    Store.Set("hideAway", hides == true)
    fade()
end

-- Back to the Column layout at the column's default place. The widths are the features' options, the opacity and the
-- hiding away ResetVisibility's.
function Column.Reset()
    local column = Store.Get("column")
    column.free = nil
    ns.ui.anchors.Reset(column)
    schedule()
end

-- Back to full opacity out of combat and unseen when away: General's reset, with Reset.
function Column.ResetVisibility()
    Store.Reset("fade")
    Store.Reset("hideAway")
    fade()
end
