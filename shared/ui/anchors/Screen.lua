-- Screen anchor: puts a frame on UIParent at the point saved in its layout. While unlocked, every frame on the screen
-- shows a mover: a box the size of the frame in the theme's look, its title in a tab above the box, lit under the
-- mouse and while dragged. Dragging moves the frame on a grid and saves where it lands; a right click puts it back at
-- the default point the feature declared for that layout. The frame's own mouse handling stays untouched, so secure
-- buttons keep their clicks. Every frame on the screen carries one scale, the screen's, and keeps its place at any
-- scale; a frame that leaves the screen drops it at once, so no frame carries it twice and none carries it on a plate.
-- Mover parts for skins: shade (texture over the frame), border (BackdropTemplate frame), title (font string), tab
-- (texture behind the title); title and tab sit on a frame above any frame a skin adds. A skin also sets idle and
-- lit, the looks of a mover at rest and under the mouse, each { shade = { r, g, b, a }, edge = { r, g, b, a } or nil },
-- glow, a region shown only while lit, or nil, and lift, the pixels between the box and the tab.
-- While unlocked, a bar at the top of the screen in the movers' look says what to do and holds Lock and Reset
-- positions; Escape locks too. Combat refuses an unlock. Unlocked and out of combat is test mode, in which the parts
-- that listen (OnTest) show sample content at their real size.
local _, ns = ...
ns.ui.anchors = ns.ui.anchors or {}

local Store, Gate, Secret = ns.platform.Store, ns.platform.Gate, ns.platform.Secret
local Theme = ns.ui.Theme

-- The grid a dragged frame's anchor point snaps to, in UIParent units.
local GRID = 8
local TAB_PAD, TAB_HEIGHT = 6, 16
local NO_EDGE = { 0, 0, 0, 0 }
local HINT = "Drag to move: the frame snaps to a grid of " .. GRID .. " points.\nRight-click: back to the default position."
-- The scales every frame on the screen takes: the lowest, the highest and the step; 1 is the default. At the highest,
-- the column at its default place still fits a 1366x768 screen with every part shown.
local SCALE_LOW, SCALE_HIGH, SCALE_STEP = 0.5, 1.5, 0.1
-- Where a SetPoint point sits on a frame, as shares of its width and height from its bottom left corner.
local SHARES = {
    TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}

-- A saved scale as the screen takes it: a number on the step between the lowest and the highest, 1 for anything else.
local function scaleOf(value)
    if type(value) ~= "number" or value ~= value then return 1 end
    value = SCALE_LOW + math.floor((value - SCALE_LOW) / SCALE_STEP + 0.5) * SCALE_STEP
    return math.floor(math.min(math.max(value, SCALE_LOW), SCALE_HIGH) * 100 + 0.5) / 100
end

local movers = setmetatable({}, { __mode = "k" })
-- The scale the frames on the screen carry now, nil until the first read. A saved scale reaches them all at once, when
-- aura buttons are open to the addon; until then a frame that comes to the screen takes this one, as the others have.
local carried
-- Anchors that keep frames in state of their own, such as the stack under a plate: each gave a function that lets a
-- frame go. Screen and Unpin call them all, so a frame another anchor places is held by that anchor alone.
local holders = {}
-- Anchors that lay frames out one way while unlocked and another while locked: each gave a function run after every
-- change of the lock.
local lockWatchers = {}

local function release(frame)
    for _, let in ipairs(holders) do let(frame) end
end

-- After every skin and on every change of state or title: the look for the state, the glow while lit, and a tab as
-- wide as the title, lift pixels above the box, at its top centre or top left. The tab takes the mouse too, so a frame
-- drags by its title.
local function paint(mover)
    local look = mover.hot and mover.lit or mover.idle
    if not look then return end
    mover.shade:SetColorTexture(unpack(look.shade))
    mover.border:SetBackdropBorderColor(unpack(look.edge or NO_EDGE))
    if mover.glow then mover.glow:SetShown(mover.hot == true) end
    mover.tab:ClearAllPoints()
    local side = mover.tabAt == "TOPLEFT" and "LEFT" or ""
    mover.tab:SetPoint("BOTTOM" .. side, mover, "TOP" .. side, 0, mover.lift)
    mover.tab:SetSize(mover.title:GetStringWidth() + 2 * TAB_PAD, TAB_HEIGHT)
    mover:SetHitRectInsets(0, 0, -(mover.lift + TAB_HEIGHT), 0)
end

local function light(mover, hot)
    mover.hot = hot
    paint(mover)
end

local function cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

local function snap(value)
    return math.floor(value / GRID + 0.5) * GRID
end

-- Puts the frame at a layout's point. The point's offsets count in UIParent units, so the frame keeps its place at any
-- scale.
local function pin(frame, point)
    local anchor, relative, relativePoint, x, y = unpack(point)
    local scale = frame:GetScale()
    frame:ClearAllPoints()
    frame:SetPoint(anchor, relative, relativePoint, (x or 0) / scale, (y or 0) / scale)
end

-- Ends a drag; the last point the frame took is its layout now, and the caller that asked hears of the move.
local function stopDrag(mover)
    local drag = mover.drag
    mover.drag = nil
    mover:SetScript("OnUpdate", nil)
    if not (drag and drag.point) then return end
    mover.layout.point = drag.point
    if mover.moved then mover.moved(mover.frame) end
end

-- One frame of a drag: the frame follows the cursor, and the point it hangs by, the layout's own, lands on the grid
-- from UIParent's centre. The layout keeps that point, so the frame stays where it was dropped, and a frame that hangs
-- by its top keeps growing down from there. Combat ends the drag where it is: the client refuses to move protected
-- frames then.
local function follow(mover)
    local drag = mover.drag
    if not Gate.Allows("protected") then return stopDrag(mover) end
    local cx, cy = cursor()
    local own, at = SHARES[drag.anchor], SHARES[drag.relativePoint]
    local x = snap(cx + drag.dx + (own[1] - 0.5) * drag.width)
    local y = snap(cy + drag.dy + (own[2] - 0.5) * drag.height)
    if x == drag.x and y == drag.y then return end
    drag.x, drag.y = x, y
    local width, height = UIParent:GetSize()
    drag.point = { drag.anchor, "UIParent", drag.relativePoint, x - (at[1] - 0.5) * width, y - (at[2] - 0.5) * height }
    pin(mover.frame, drag.point)
end

-- Keeps the cursor's offset from the frame's centre, so the frame does not jump to the cursor.
local function startDrag(mover)
    if not Gate.Allows("protected") then return end
    local frame = mover.frame
    local fx, fy = frame:GetCenter()
    if not fx then return end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local width, height = UIParent:GetSize()
    local fw, fh = frame:GetSize()
    local cx, cy = cursor()
    local point = mover.layout.point
    local anchor = SHARES[point[1]] and point[1] or "CENTER"
    local relativePoint = SHARES[point[3]] and point[3] or anchor
    mover.drag = { dx = fx * ratio - width / 2 - cx, dy = fy * ratio - height / 2 - cy,
        width = fw * ratio, height = fh * ratio, anchor = anchor, relativePoint = relativePoint }
    mover:SetScript("OnUpdate", follow)
end

local function carriedScale()
    carried = carried or scaleOf(Store.Get("scale"))
    return carried
end

-- Whether the client lets the addon move frame now: out of combat, or in combat a frame that is not protected, by a
-- secure template or as the parent of a secure frame. A secret answer counts as protected.
local function movable(frame)
    if Gate.Allows("protected") then return true end
    local protected = frame:IsProtected()
    return not Secret.Is(protected) and not protected
end

-- Runs fn now if frame may move now, otherwise once combat ends.
local function whenMovable(frame, fn)
    if movable(frame) then fn() else Gate.When("protected", fn) end
end

-- What a change of a frame's scale waits for: a scale reaches the aura buttons a frame holds, so such a frame waits
-- until they are open to the addon; any other frame only until it may move, as its place does.
local function whenScalable(frame, fn)
    if ns.ui.HoldsAuras(frame) then Gate.When("auraFrames", fn) else whenMovable(frame, fn) end
end

-- Brings a frame on the screen to the carried scale, and its mover to the inverse, so the title on its tab reads at
-- scale 1. The frame keeps its place.
local function rescale(mover)
    local frame = mover.frame
    whenScalable(frame, function()
        local scale = carriedScale()
        if not mover.pinned or frame:GetScale() == scale then return end
        frame:SetScale(scale)
        mover:SetScale(1 / scale)
        pin(frame, mover.layout.point)
    end)
end

-- The default a layout resets to: default, or the one the frame came to Screen with, either a { point } or a function
-- that returns one now, or else the layout's default in the feature's defaults.
local function defaultOf(layout, default)
    if type(default) == "function" then default = default() end
    return default or Store.Default(layout)
end

-- Back to the point the feature declared as the default for this layout, now or after combat. default, a { point },
-- overrides the declared one.
local function reset(mover, default)
    default = defaultOf(mover.layout, default or mover.default)
    if not (default and default.point) then return end
    stopDrag(mover)
    mover.layout.point = { unpack(default.point) }
    local frame, point = mover.frame, mover.layout.point
    whenMovable(frame, function()
        if mover.pinned and mover.layout.point == point then pin(frame, point) end
    end)
end

-- The mover that keeps this layout, or nil before its frame came to the screen anchor.
local function moverOf(layout)
    for _, mover in pairs(movers) do
        if mover.layout == layout then return mover end
    end
end

-- The parts every skin of a mover draws on, on frame, in the DIALOG strata; returns the frame over them, for the title
-- and anything else that must draw above a skin's own frames.
local function addLook(frame)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame.lift = 1
    frame.shade = frame:CreateTexture(nil, "BACKGROUND")
    frame.shade:SetAllPoints()
    frame.border = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.border:SetAllPoints()
    local label = CreateFrame("Frame", nil, frame)
    label:SetAllPoints()
    label:SetFrameLevel(frame:GetFrameLevel() + 10)
    frame.tab = label:CreateTexture(nil, "BACKGROUND")
    frame.title = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.title:SetPoint("CENTER", frame.tab, "CENTER")
    return label
end

local function newMover(frame)
    local mover = CreateFrame("Frame", nil, frame)
    mover.frame = frame
    mover:SetAllPoints()
    mover:SetToplevel(true)
    mover:RegisterForDrag("LeftButton")
    addLook(mover)
    mover:SetScript("OnEnter", function(self)
        self:Raise()
        light(self, true)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.title:GetText(), 1, 1, 1)
        GameTooltip:AddLine(HINT, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    mover:SetScript("OnLeave", function(self)
        if not self.drag then light(self, false) end
        GameTooltip:Hide()
    end)
    mover:SetScript("OnDragStart", startDrag)
    mover:SetScript("OnDragStop", function(self)
        stopDrag(self)
        light(self, self:IsMouseOver() == true)
    end)
    mover:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then reset(self) end
    end)
    Theme.Track(mover, "Mover", nil, paint)
    return mover
end

-- layout.point holds SetPoint arguments with the relative frame by name, such as { "CENTER", "UIParent", "CENTER", 0, -180 },
-- or by the frame itself in a layout that is never saved.
-- title names the frame on its mover, usually the feature's title; a frame with no title shows no mover, for a frame
-- that only carries others, such as the column's. A layout from a feature's db resets to the point in the feature's
-- defaults; a layout Store did not fill from defaults, such as a shared timer list's, passes default, a { point } or a
-- function that returns one at the time of the reset. moved, a function or nil, runs as moved(frame) after the player
-- drops the frame somewhere new, once its layout holds the new point. The frame's size is what the mover shows, so a
-- feature sizes the frame to its content. tabAt puts the title's tab over the box's "TOP", the default, or "TOPLEFT",
-- for a frame that grows right from its left edge. The frame takes the scale the frames on the screen carry and keeps
-- its place at any scale.
function ns.ui.anchors.Screen(frame, layout, title, default, moved, tabAt)
    release(frame)
    local mover = movers[frame] or newMover(frame)
    movers[frame] = mover
    mover.layout = layout
    mover.default = default
    mover.moved = moved
    mover.tabAt = tabAt
    mover.pinned = true
    mover.titled = title ~= nil
    mover.title:SetText(title)
    paint(mover)
    mover:SetShown(mover.titled and not Store.Get("locked"))
    -- A frame that waits for combat to end and leaves meanwhile, or comes again on another layout, is not pinned here.
    whenMovable(frame, function()
        if not mover.pinned or mover.layout ~= layout then return end
        frame:SetParent(UIParent)
        pin(frame, layout.point)
        frame:SetClampedToScreen(true)
    end)
    rescale(mover)
end

-- Takes a frame off the screen anchor, so it shows no mover, and off every anchor that holds it. Every other anchor
-- calls it before placing a frame, and so does a feature that places a frame itself. A frame that leaves the screen
-- goes back to scale 1 as soon as it may: a part that joins the column takes the column's scale, and a mark on a plate
-- keeps its own size.
function ns.ui.anchors.Unpin(frame)
    local mover = movers[frame]
    if mover and mover.pinned then
        mover.pinned = false
        stopDrag(mover)
        mover:Hide()
        whenScalable(frame, function()
            if mover.pinned then return end
            frame:SetScale(1)
            mover:SetScale(1)
        end)
    end
    release(frame)
end

-- For anchors, and for a feature whose part the client may protect for what hangs under it: whether the client lets the
-- addon move, show or hide frame now, out of combat or as a frame that is not protected.
ns.ui.anchors.Movable = movable

-- For anchors only: an anchor that keeps frames in state of its own hands over let(frame), which lets one go.
function ns.ui.anchors.Hold(let)
    holders[#holders + 1] = let
end

-- For anchors only: fn() runs after every change of the lock, for an anchor that lays frames out otherwise while the
-- movers show.
function ns.ui.anchors.OnLock(fn)
    lockWatchers[#lockWatchers + 1] = fn
end

-- Puts a layout back to its default point, as a right click on its mover does, whether or not the frame shows a mover
-- now: a frame on the screen anchor moves there, now or after combat; a frame on another anchor, or none made yet,
-- takes the point the next time it comes to the screen. The default is default, a { point }, as Screen takes it, or
-- the one the frame came to Screen with, or the layout's default in the feature's defaults. Returns false, changing
-- nothing, for a table with no default point, so a caller may offer it every table of a feature's settings.
function ns.ui.anchors.Reset(layout, default)
    local mover = moverOf(layout)
    default = defaultOf(layout, default or mover and mover.default)
    if not (type(default) == "table" and type(default.point) == "table") then return false end
    if mover and mover.pinned then
        reset(mover, default)
    else
        layout.point = { unpack(default.point) }
    end
    return true
end

function ns.ui.anchors.IsLocked()
    return Store.Get("locked")
end

-- Back to the default lock, locked.
function ns.ui.anchors.ResetLock()
    ns.ui.anchors.SetLocked(Store.Reset("locked"))
end

-- The scale the player chose for every frame on the screen, and the scales it takes: the lowest, the highest and the
-- step. The settings window shows it.
function ns.ui.anchors.Scale()
    return scaleOf(Store.Get("scale"))
end

function ns.ui.anchors.Scales()
    return SCALE_LOW, SCALE_HIGH, SCALE_STEP
end

-- Saves scale, on the step and in range, for every frame on the screen. The frames take it together, now or once aura
-- buttons are open to the addon again, each where it stood. The settings window sets it.
function ns.ui.anchors.SetScale(scale)
    Store.Set("scale", scaleOf(scale))
    Gate.When("auraFrames", function()
        carried = scaleOf(Store.Get("scale"))
        for _, mover in pairs(movers) do rescale(mover) end
    end)
end

-- Back to the default scale, 1.
function ns.ui.anchors.ResetScale()
    ns.ui.anchors.SetScale(Store.Reset("scale"))
end

-- Test mode: while the frames are unlocked and out of combat, every part shows sample content at its real size, so
-- the player places it as it will look in a fight. PLAYER_REGEN_DISABLED comes before InCombatLockdown turns true, so
-- the event says when combat starts; InCombatLockdown covers a fight the event did not announce.
local fighting = InCombatLockdown()
-- testers: handle -> fn(on); announced: the state they last heard, nil before the first.
local testers, announced = {}, nil

local function testingNow()
    return Store.Get("locked") == false and not fighting and not InCombatLockdown()
end

local function retest()
    local now = testingNow()
    if now == announced then return end
    announced = now
    for _, fn in pairs(testers) do xpcall(function() fn(now) end, geterrorhandler()) end
end

-- Whether test mode is on: unlocked and out of combat.
function ns.ui.anchors.Testing()
    return testingNow()
end

-- fn(on) runs each time test mode turns on or off, and at once with true when it is on now, so a part that comes while
-- the player places frames shows its sample too. On a turn off in combat fn must not touch protected frames. Returns an
-- object with Stop().
function ns.ui.anchors.OnTest(fn)
    local handle = {}
    testers[handle] = fn
    if announced == nil then announced = testingNow() end
    if testingNow() then fn(true) end
    function handle.Stop() testers[handle] = nil end
    return handle
end

-- The bar at the top of the screen while the frames are unlocked: what to do, Lock, and Reset positions, which asks
-- first. It wears the movers' look, titled Ultimate Rogue UI on its tab. Escape locks too: the bar is one of the client's special
-- frames, which Escape hides; a hide while the whole interface hides (Alt-Z) is not Escape and locks nothing.
-- The bar is as wide as its hint and buttons with BAR_PAD around and between them, BAR_HEIGHT tall, BAR_TOP under the
-- screen's top edge, which leaves room for its tab.
local BAR_NAME, BAR_PAD, BAR_HEIGHT, BAR_TOP = "UltimateRogueUIUnlockedBar", 12, 36, 40
local LOCK_WIDTH, RESET_WIDTH = 70, 120
local BAR_HINT = "Drag a frame to move it. Right-click a frame to put it back."
local RESET_POSITIONS = "ULTIMATEROGUEUI_RESET_POSITIONS"
local bar
-- relock: what to run once at the next lock, given by the unlock, such as reopening the settings window.
local relock

local function newBar()
    bar = CreateFrame("Frame", BAR_NAME, UIParent)
    bar:SetHeight(BAR_HEIGHT)
    bar:SetPoint("TOP", UIParent, "TOP", 0, -BAR_TOP)
    bar:SetToplevel(true)
    bar:SetClampedToScreen(true)
    local over = addLook(bar)
    bar.title:SetText("Ultimate Rogue UI")
    local hint = over:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("LEFT", BAR_PAD, 0)
    hint:SetText(BAR_HINT)
    bar:SetWidth(hint:GetStringWidth() + LOCK_WIDTH + RESET_WIDTH + 4 * BAR_PAD)
    local reset = CreateFrame("Button", nil, over, "UIPanelButtonTemplate")
    reset:SetSize(RESET_WIDTH, 22)
    reset:SetPoint("RIGHT", -BAR_PAD, 0)
    reset:SetText("Reset positions")
    reset:SetScript("OnClick", function() StaticPopup_Show(RESET_POSITIONS) end)
    local lock = CreateFrame("Button", nil, over, "UIPanelButtonTemplate")
    lock:SetSize(LOCK_WIDTH, 22)
    lock:SetPoint("RIGHT", reset, "LEFT", -BAR_PAD, 0)
    lock:SetText("Lock")
    lock:SetScript("OnClick", function() ns.ui.anchors.SetLocked(true) end)
    bar:SetScript("OnHide", function()
        if UIParent:IsShown() and not Store.Get("locked") then ns.ui.anchors.SetLocked(true) end
    end)
    tinsert(UISpecialFrames, BAR_NAME)
    StaticPopupDialogs[RESET_POSITIONS] = {
        text = "Put every Ultimate Rogue UI frame back in its default place?",
        button1 = "Reset positions",
        button2 = "Cancel",
        OnAccept = function() ns.ui.anchors.ResetPositions() end,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
    }
    Theme.Track(bar, "Mover", nil, paint)
end

-- The bar shows while the frames are unlocked, in combat too, so the player can always lock them.
local function showBar()
    local unlocked = Store.Get("locked") == false and ns.platform.Running()
    if unlocked and not bar then newBar() end
    if bar then bar:SetShown(unlocked) end
end

ns.platform.Events.Listen({
    PLAYER_LOGIN = function()
        showBar()
        retest()
    end,
    PLAYER_REGEN_DISABLED = function()
        fighting = true
        retest()
    end,
    PLAYER_REGEN_ENABLED = function()
        fighting = false
        retest()
    end,
})

-- Locks or unlocks every frame on the screen. Unlocking is refused in combat, where no frame may move: it returns false
-- and changes nothing. back, a function or nil, runs once at the next lock, from the bar's Lock, Escape, /uri lock or a
-- reset: the settings window comes back through it. Returns true once the lock is as asked.
function ns.ui.anchors.SetLocked(locked, back)
    if not locked and (fighting or InCombatLockdown()) then return false end
    if not locked then relock = back or relock end
    Store.Set("locked", locked)
    for _, mover in pairs(movers) do
        if locked then
            stopDrag(mover)
            light(mover, false)
        end
        mover:SetShown(mover.pinned and mover.titled and not locked)
    end
    for _, fn in ipairs(lockWatchers) do fn() end
    showBar()
    retest()
    if locked and relock then
        local fn = relock
        relock = nil
        fn()
    end
    return true
end

-- Every frame on the screen back in its default place: the column's parts back in the column, every other frame at
-- the point its feature declared, now or after combat. The bar's Reset positions runs it.
function ns.ui.anchors.ResetPositions()
    ns.ui.anchors.Column.Reset()
    for _, mover in pairs(movers) do
        if mover.pinned and mover.titled then ns.ui.anchors.Reset(mover.layout) end
    end
end
