-- Scenarios for shared/ui/anchors/Screen.lua: the movers over unlocked screen frames in each theme's look, dragging on
-- the grid, the right click back to the default point, and default points that keep every frame and title apart.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot
local overlayOf = h.overlayOf

local THEMES = { "blizzard", "minimal", "tech" }
local GRID = 8

local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
local function list(t) return table.concat((function()
    local out = {}
    for i, v in ipairs(t) do out[i] = tostring(v) end
    return out
end)(), ",") end

-- Every frame on the screen anchor now, with its mover.
local function pinned()
    local found = {}
    for _, f in ipairs(wow.all()) do
        local mover = overlayOf(f)
        if mover and mover.pinned then found[#found + 1] = f end
    end
    return found
end

-- left, bottom, right, top of a frame and of its mover's tab, in UIParent units.
local function box(obj)
    local l, b, w, hgt = wow.rect(obj)
    check(l, "a frame placed on the screen")
    return { l, b, l + w, b + hgt }
end
local function overlaps(a, b)
    return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4]
end
local function show(r) return ("%.1f..%.1f x %.1f..%.1f"):format(r[1], r[3], r[2], r[4]) end

-- What the player sees of every screen frame while unlocked: its box and the title's tab above it. No two may
-- touch, all stay on the screen, and every one has a title outside its box.
local function checkApart(where)
    local parts = {}
    for _, frame in ipairs(pinned()) do
        local mover = overlayOf(frame)
        local title = mover.title.text
        check(type(title) == "string" and title ~= "", where .. ": a mover with no title")
        local frameBox, tabBox = box(frame), box(mover.tab)
        check(tabBox[2] >= frameBox[4], where .. ": " .. title .. "'s title sits above its box")
        check(mover.tab.width >= mover.title:GetStringWidth(), where .. ": " .. title .. "'s tab holds its title")
        for _, part in ipairs({ { title .. " box", frameBox }, { title .. " title", tabBox } }) do
            local r = part[2]
            check(r[1] >= 0 and r[2] >= 0 and r[3] <= UIParent.width and r[4] <= UIParent.height,
                where .. ": " .. part[1] .. " off the screen at " .. show(r))
            for _, other in ipairs(parts) do
                check(not overlaps(r, other[2]), where .. ": " .. part[1] .. " at " .. show(r) .. " overlaps "
                    .. other[1] .. " at " .. show(other[2]))
            end
        end
        parts[#parts + 1] = { title .. " box", frameBox }
        parts[#parts + 1] = { title .. " title", tabBox }
    end
    return #parts / 2
end

-- Defaults ------------------------------------------------------------------------------------------------------
-- Each feature declares the default point of every frame it puts on the screen. In every theme, by default and with
-- any one select option changed, the frames on the screen and their titles keep apart. In a battleground, where
-- every frame shows: Diminishing Returns shows nowhere else. The timer list stands centred across the screen, at
-- any row height.
local function checkCentred(where, frame)
    local r = box(frame)
    check(math.abs((r[1] + r[3]) / 2 - UIParent.width / 2) < 0.01, where .. ": centred across the screen at " .. show(r))
end

scenario("screen_defaults_do_not_overlap", function()
    wow.instanceType = "pvp"
    local ns = boot(nil)
    local p = ns.platform
    ns.ui.anchors.SetLocked(false)
    local timers, list = h.screenFrame("Timers"), ns.ui.TimerList("timers")
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        local n = checkApart(theme .. " defaults")
        -- Resources, Poisons & Stones, Stealth Blockers, Diminishing Returns, Timers (Sap among them) and Death Mark.
        check(n >= 6, theme .. ": every default screen frame counted, got " .. n)
        checkCentred(theme .. ": Timers", timers)
        local low, high = list:RowHeights()
        for _, height in ipairs({ low, high }) do
            list:SetRowHeight(height)
            checkCentred(theme .. ": Timers in rows of " .. height, timers)
        end
        list:SetRowHeight(22)
        for _, feature in ipairs(p.Features()) do
            for _, option in ipairs(feature.options or {}) do
                if option.kind == "select" then
                    local default = feature.db[option.key]
                    for _, value in ipairs(option.values) do
                        p.SetOption(feature.id, option.key, value.value)
                        checkApart(theme .. ", " .. feature.id .. " " .. option.key .. "=" .. value.value)
                    end
                    p.SetOption(feature.id, option.key, default)
                end
            end
        end
    end
    noErrors("defaults apart")
end)

-- Look ------------------------------------------------------------------------------------------------------------
-- Every theme draws movers its own way: a box with a title tab above it, lit under the mouse and while dragged.
scenario("screen_mover_style_per_theme", function()
    local ns = boot(nil)
    ns.ui.anchors.SetLocked(false)
    local frame = h.screenFrame("Resources")
    local mover = overlayOf(frame)
    local looks = {}
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(mover) == theme, "the mover wears " .. theme)
        check(lastCall(mover, "SetFrameStrata")[2] == "DIALOG", "above the frames it moves")
        local tp = mover.tab._points[1]
        check(tp[1] == "BOTTOM" and tp[2] == mover and tp[3] == "TOP" and tp[5] >= 0, theme .. ": the tab above the box")
        check(mover.title._points[1][2] == mover.tab and mover.tab.height == 16, theme .. ": the title on its tab")
        check(mover.tab.width == mover.title:GetStringWidth() + 12, theme .. ": the tab as wide as the title")
        local inset = lastCall(mover, "SetHitRectInsets")
        check(inset[4] == -(tp[5] + 16), theme .. ": the tab takes the mouse too")
        local idle = list(mover.shade.color)
        local idleEdge = list({ table.unpack(lastCall(mover.border, "SetBackdropBorderColor"), 2) })
        check(not mover.glow or not mover.glow.shown, theme .. ": no glow at rest")
        mover.scripts.OnEnter(mover)
        local lit = list(mover.shade.color)
        local litEdge = list({ table.unpack(lastCall(mover.border, "SetBackdropBorderColor"), 2) })
        check(lit ~= idle or litEdge ~= idleEdge or (mover.glow and mover.glow.shown), theme .. ": lit under the mouse")
        check(GameTooltip.shown and GameTooltip.text == "Resources", theme .. ": a tooltip names the frame")
        local hint = lastCall(GameTooltip, "AddLine")[2]
        check(hint:find("grid", 1, true) and hint:find("Right-click", 1, true), theme .. ": the tooltip tells grid and reset")
        mover.scripts.OnDragStart(mover)
        mover.scripts.OnLeave(mover)
        check(mover.hot and not GameTooltip.shown, theme .. ": still lit while dragged")
        mover.scripts.OnDragStop(mover)
        check(not mover.hot and list(mover.shade.color) == idle, theme .. ": at rest once dropped away from the mouse")
        looks[theme] = idle .. "|" .. idleEdge .. "|" .. tostring(mover.title.fontObject) .. "|" .. list(mover.title.font or {})
    end
    check(looks.blizzard ~= looks.minimal and looks.minimal ~= looks.tech and looks.tech ~= looks.blizzard,
        "three different looks")

    -- Blizzard: Edit Mode's own highlight, and its selection while lit.
    ns.ui.Theme.Set("blizzard")
    local highlight, selected
    for _, child in ipairs(mover.children) do
        local corner = rawget(child, "TopLeftCorner")
        if corner and corner.texture == "atlas:editmode-actionbar-highlight-NineSlice-Corner" then highlight = child end
        if corner and corner.texture == "atlas:editmode-actionbar-selected-NineSlice-Corner" then selected = child end
    end
    check(highlight and highlight.shown and selected and not selected.shown, "blizzard: Edit Mode's highlight at rest")
    check(highlight.Center.texture == "atlas:editmode-actionbar-highlight-NineSlice-Center", "with its centre")
    mover.scripts.OnEnter(mover)
    check(selected.shown, "blizzard: Edit Mode's selection under the mouse")
    mover.scripts.OnLeave(mover)
    ns.ui.Theme.Set("minimal")
    check(not highlight.shown and not selected.shown, "minimal: no Edit Mode pieces")
    local edge = lastCall(mover.border, "SetBackdrop")[2]
    check(edge and edge.edgeSize == 1, "minimal: a 1px line")
    noErrors("mover looks")
end)

-- Dragging ----------------------------------------------------------------------------------------------------------
scenario("screen_mover_snaps_to_grid", function()
    local ns = boot(nil)
    ns.ui.anchors.SetLocked(false)
    local frame = h.screenFrame("Poisons & Stones")
    local mover = overlayOf(frame)
    check(frame._points[1][4] == 208 and frame._points[1][5] == -88, "weapons at their default point")
    wow.cursor = { 700, 300 }
    mover.scripts.OnDragStart(mover)
    wow.advance(0.05)
    check(frame._points[1][4] == 208 and frame._points[1][5] == -88, "grabbing does not move the frame")
    for _, step in ipairs({ { 3, 2 }, { 11, -5 }, { -29, 17 }, { 101, -63 } }) do
        wow.cursor = { 700 + step[1], 300 + step[2] }
        wow.advance(0.05)
        local pt = frame._points[1]
        check(#frame._points == 1 and pt[1] == "CENTER" and pt[2] == UIParent and pt[3] == "CENTER",
            "the centre on UIParent's centre")
        check(pt[4] % GRID == 0 and pt[5] % GRID == 0, "on the grid: " .. pt[4] .. "," .. pt[5])
        check(math.abs(pt[4] - (208 + step[1])) <= GRID / 2 and math.abs(pt[5] - (-88 + step[2])) <= GRID / 2,
            "at the grid point nearest the cursor: " .. pt[4] .. "," .. pt[5])
    end
    mover.scripts.OnDragStop(mover)
    local saved = RogueUIDB.features.weapons.layout.point
    check(saved[1] == "CENTER" and saved[2] == "UIParent" and saved[4] == 312 and saved[5] == -152, "the drop is saved: "
        .. list(saved))
    wow.cursor = { 100, 100 }
    wow.advance(0.05)
    check(frame._points[1][4] == 312, "dropped: the cursor no longer moves it")

    -- Combat ends a drag where it is; the client would refuse to move the frame.
    wow.cursor = { 700, 300 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 716, 300 }
    wow.advance(0.05)
    check(frame._points[1][4] == 328, "dragging again")
    wow.combat = true
    wow.cursor = { 800, 300 }
    wow.advance(0.05)
    check(frame._points[1][4] == 328 and RogueUIDB.features.weapons.layout.point[4] == 328, "combat: stopped and saved")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.advance(0.05)
    check(frame._points[1][4] == 328, "the drag does not come back after combat")
    noErrors("snapping")
end)

-- A right click puts any screen frame back at its feature's default point; a left click does nothing. In a
-- battleground, so the Diminishing Returns frame shows and drags too.
scenario("screen_mover_right_click_resets", function()
    wow.instanceType = "pvp"
    local ns = boot(nil)
    ns.ui.anchors.SetLocked(false)
    local frames = pinned()
    check(#frames >= 6, "every screen frame, got " .. #frames)
    for _, frame in ipairs(frames) do
        local mover = overlayOf(frame)
        local title = mover.title.text
        local default = list(frame._points[1])
        wow.cursor = { 683, 384 }
        mover.scripts.OnDragStart(mover)
        wow.cursor = { 683 + 64, 384 + 40 }
        wow.advance(0.05)
        mover.scripts.OnDragStop(mover)
        local moved = list(frame._points[1])
        check(moved ~= default, title .. ": dragged away")
        mover.scripts.OnMouseUp(mover, "LeftButton")
        check(list(frame._points[1]) == moved, title .. ": a left click leaves it")
        mover.scripts.OnMouseUp(mover, "RightButton")
        check(list(frame._points[1]) == default, title .. ": back at " .. default .. ", got " .. list(frame._points[1]))
        local saved = mover.layout.point
        check(_G[saved[2]] == frame._points[1][2] and saved[4] == frame._points[1][4] and saved[5] == frame._points[1][5],
            title .. ": the default point saved")
    end
    -- In combat the saved point changes at once and the frame follows after combat.
    local frame = h.screenFrame("Poisons & Stones")
    local mover = overlayOf(frame)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + 80, 384 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    wow.combat = true
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(RogueUIDB.features.weapons.layout.point[4] == 208 and frame._points[1][4] == 288, "combat: saved, not moved yet")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(frame._points[1][4] == 208, "after combat: back at the default point")
    -- The default itself stays as declared.
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + 160, 384 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(frame._points[1][4] == 208, "the default point is never overwritten by a drag")
    noErrors("right click reset")
end)

-- Locking stops a drag in its tracks and hides every mover; unlocking shows the movers of the frames on the screen only.
scenario("screen_lock_ends_drags", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    anchors.SetLocked(false)
    local frame = h.screenFrame("Resources")
    local mover = overlayOf(frame)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    mover.scripts.OnEnter(mover)
    anchors.SetLocked(true)
    check(not mover.shown and not mover.hot and not mover.scripts.OnUpdate, "locked: mover hidden, drag over")
    wow.cursor = { 900, 100 }
    wow.advance(0.05)
    check(frame._points[1][4] == 0 and frame._points[1][5] == -80, "the frame stays")
    anchors.SetLocked(false)
    for _, f in ipairs(pinned()) do check(overlayOf(f).shown, overlayOf(f).title.text .. ": shown when unlocked") end
    noErrors("lock")
end)
