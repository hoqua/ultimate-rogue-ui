-- Screen anchor: puts a frame on UIParent at the point saved in its layout. While unlocked, every frame on the screen
-- shows a mover: a box the size of the frame in the theme's look, its title in a tab above the box, lit under the
-- mouse and while dragged. Dragging moves the frame on a grid and saves where it lands; a right click puts it back at
-- the default point the feature declared for that layout. The frame's own mouse handling stays untouched, so secure
-- buttons keep their clicks.
-- Mover parts for skins: shade (texture over the frame), border (BackdropTemplate frame), title (font string), tab
-- (texture behind the title); title and tab sit on a frame above any frame a skin adds. A skin also sets idle and
-- lit, the looks of a mover at rest and under the mouse, each { shade = { r, g, b, a }, edge = { r, g, b, a } or nil },
-- glow, a region shown only while lit, or nil, and lift, the pixels between the box and the tab.
local _, ns = ...
ns.ui.anchors = ns.ui.anchors or {}

local Store, Gate = ns.platform.Store, ns.platform.Gate
local Theme = ns.ui.Theme

-- The grid a dragged frame's centre snaps to, in UIParent units.
local GRID = 8
local TAB_PAD, TAB_HEIGHT = 6, 16
local NO_EDGE = { 0, 0, 0, 0 }
local NO_NUDGE = { x = 0, y = 0 }
local HINT = "Drag to move: the frame snaps to a grid of " .. GRID .. " points.\nRight-click: back to the default position."

local movers = setmetatable({}, { __mode = "k" })
-- Anchors that keep frames in state of their own, such as the stack under a plate: each gave a function that lets a
-- frame go. Screen and Unpin call them all, so a frame another anchor places is held by that anchor alone.
local holders = {}

local function release(frame)
    for _, let in ipairs(holders) do let(frame) end
end

-- After every skin and on every change of state or title: the look for the state, the glow while lit, and a tab as
-- wide as the title, lift pixels above the box. The tab takes the mouse too, so a frame drags by its title.
local function paint(mover)
    local look = mover.hot and mover.lit or mover.idle
    if not look then return end
    mover.shade:SetColorTexture(unpack(look.shade))
    mover.border:SetBackdropBorderColor(unpack(look.edge or NO_EDGE))
    if mover.glow then mover.glow:SetShown(mover.hot == true) end
    mover.tab:ClearAllPoints()
    mover.tab:SetPoint("BOTTOM", mover, "TOP", 0, mover.lift)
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

-- Puts the frame at a layout's point, moved by nudge, { x, y } in the frame's own pixels, or nil for none.
local function pin(frame, point, nudge)
    frame:ClearAllPoints()
    if nudge then
        local anchor, relative, relativePoint, x, y = unpack(point)
        frame:SetPoint(anchor, relative, relativePoint, x + nudge.x, y + nudge.y)
    else
        frame:SetPoint(unpack(point))
    end
end

-- Ends a drag; the last point the frame took is its layout now.
local function stopDrag(mover)
    local drag = mover.drag
    mover.drag = nil
    mover:SetScript("OnUpdate", nil)
    if drag and drag.point then mover.layout.point = drag.point end
end

-- One frame of a drag: the frame's centre follows the cursor on the grid, as a point from UIParent's centre. The
-- layout keeps that point less the nudge, so the frame stays where it was dropped. Combat ends the drag where it is:
-- the client refuses to move protected frames then.
local function follow(mover)
    local drag = mover.drag
    if not Gate.Allows("protected") then return stopDrag(mover) end
    local cx, cy = cursor()
    local x, y = snap(cx + drag.dx), snap(cy + drag.dy)
    if x == drag.x and y == drag.y then return end
    drag.x, drag.y = x, y
    local nudge = mover.nudge or NO_NUDGE
    drag.point = { "CENTER", "UIParent", "CENTER", x / drag.ratio - nudge.x, y / drag.ratio - nudge.y }
    pin(mover.frame, drag.point, mover.nudge)
end

-- Keeps the cursor's offset from the frame's centre, so the frame does not jump to the cursor.
local function startDrag(mover)
    if not Gate.Allows("protected") then return end
    local frame = mover.frame
    local fx, fy = frame:GetCenter()
    if not fx then return end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local width, height = UIParent:GetSize()
    local cx, cy = cursor()
    mover.drag = { ratio = ratio, dx = fx * ratio - width / 2 - cx, dy = fy * ratio - height / 2 - cy }
    mover:SetScript("OnUpdate", follow)
end

-- Back to the point the feature declared as the default for this layout, moved by the nudge, now or after combat.
-- default, a { point }, overrides the declared one.
local function reset(mover, default)
    default = default or mover.default or Store.Default(mover.layout)
    if not (default and default.point) then return end
    stopDrag(mover)
    mover.layout.point = { unpack(default.point) }
    local frame, point, nudge = mover.frame, mover.layout.point, mover.nudge
    Gate.When("protected", function() pin(frame, point, nudge) end)
end

-- The mover that keeps this layout, or nil before its frame came to the screen anchor.
local function moverOf(layout)
    for _, mover in pairs(movers) do
        if mover.layout == layout then return mover end
    end
end

local function newMover(frame)
    local mover = CreateFrame("Frame", nil, frame)
    mover.frame = frame
    mover:SetAllPoints()
    mover:SetFrameStrata("DIALOG")
    mover:SetToplevel(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover.lift = 1
    mover.shade = mover:CreateTexture(nil, "BACKGROUND")
    mover.shade:SetAllPoints()
    mover.border = CreateFrame("Frame", nil, mover, "BackdropTemplate")
    mover.border:SetAllPoints()
    local label = CreateFrame("Frame", nil, mover)
    label:SetAllPoints()
    label:SetFrameLevel(mover:GetFrameLevel() + 10)
    mover.tab = label:CreateTexture(nil, "BACKGROUND")
    mover.title = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mover.title:SetPoint("CENTER", mover.tab, "CENTER")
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

-- layout.point holds SetPoint arguments with the relative frame by name, such as { "CENTER", "UIParent", "CENTER", 0, -180 }.
-- title names the frame on its mover, usually the feature's title. A layout from a feature's db resets to the point
-- in the feature's defaults; a layout Store did not fill from defaults, such as a shared timer list's, passes default,
-- a { point } to reset to. The frame's size is what the mover shows, so a feature sizes the frame to its content.
-- nudge, { x, y } in pixels or nil, moves the frame off the layout's point, as an offset option the player sets on top
-- of where the frame was dragged: a drag or a reset changes the layout and keeps the nudge.
function ns.ui.anchors.Screen(frame, layout, title, default, nudge)
    release(frame)
    local mover = movers[frame] or newMover(frame)
    movers[frame] = mover
    mover.layout = layout
    mover.default = default
    mover.nudge = nudge
    mover.pinned = true
    mover.title:SetText(title)
    paint(mover)
    mover:SetShown(not Store.Get("locked"))
    Gate.When("protected", function()
        frame:SetParent(UIParent)
        pin(frame, layout.point, nudge)
        frame:SetClampedToScreen(true)
    end)
end

-- Takes a frame off the screen anchor, so it shows no mover, and off every anchor that holds it. Every other anchor
-- calls it before placing a frame, and so does a feature that places a frame itself.
function ns.ui.anchors.Unpin(frame)
    local mover = movers[frame]
    if mover then
        mover.pinned = false
        stopDrag(mover)
        mover:Hide()
    end
    release(frame)
end

-- For anchors only: an anchor that keeps frames in state of its own hands over let(frame), which lets one go.
function ns.ui.anchors.Hold(let)
    holders[#holders + 1] = let
end

-- Puts a layout back to its default point, as a right click on its mover does, whether or not the frame shows a mover
-- now: a frame on the screen anchor moves there, now or after combat; a frame on another anchor, or none made yet,
-- takes the point the next time it comes to the screen. The default is default, a { point }, as Screen takes it, or
-- the one the frame came to Screen with, or the layout's default in the feature's defaults. Returns false, changing
-- nothing, for a table with no default point, so a caller may offer it every table of a feature's settings.
function ns.ui.anchors.Reset(layout, default)
    local mover = moverOf(layout)
    default = default or mover and mover.default or Store.Default(layout)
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

function ns.ui.anchors.SetLocked(locked)
    Store.Set("locked", locked)
    for _, mover in pairs(movers) do
        if locked then
            stopDrag(mover)
            light(mover, false)
        end
        mover:SetShown(mover.pinned and not locked)
    end
end
