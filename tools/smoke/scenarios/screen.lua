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

-- Every frame on the screen anchor now that shows a mover while unlocked; the column's own frame shows none.
local function pinned()
    local found = {}
    for _, f in ipairs(wow.all()) do
        local mover = overlayOf(f)
        if mover and mover.pinned and mover.titled then found[#found + 1] = f end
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

-- What the player sees of every screen frame while unlocked: its box and the title's tab above it; each part of the
-- column is a frame of its own, its box there whether or not the part shows. No two may touch, all stay on the screen,
-- and every one has a title outside its box. Returns how many frames it counted.
local function checkApart(where)
    local parts = {}
    local count = 0
    for _, frame in ipairs(pinned()) do
        local mover = overlayOf(frame)
        local title = mover.title.text
        check(type(title) == "string" and title ~= "", where .. ": a mover with no title")
        local frameBox, tabBox = box(frame), box(mover.tab)
        check(tabBox[2] >= frameBox[4], where .. ": " .. title .. "'s title sits above its box")
        check(mover.tab.width >= mover.title:GetStringWidth(), where .. ": " .. title .. "'s tab holds its title")
        local boxes = { { title .. " box", frameBox }, { title .. " title", tabBox } }
        count = count + 1
        for _, part in ipairs(boxes) do
            local r = part[2]
            check(r[1] >= 0 and r[2] >= 0 and r[3] <= UIParent.width and r[4] <= UIParent.height,
                where .. ": " .. part[1] .. " off the screen at " .. show(r))
            for _, other in ipairs(parts) do
                check(not overlaps(r, other[2]), where .. ": " .. part[1] .. " at " .. show(r) .. " overlaps "
                    .. other[1] .. " at " .. show(other[2]))
            end
            parts[#parts + 1] = part
        end
    end
    return count
end

-- Defaults ------------------------------------------------------------------------------------------------------
-- Each feature declares the default point of every frame it puts on the screen. In every theme, by default and with
-- any one select option changed, the frames on the screen and their titles keep apart. With Diminishing Returns on
-- the screen, which by default stands under the enemies' plates. The column, and the timer list in it, stand centred
-- across the screen at any width of the resources and the timers, and the frames keep apart at any scale.
local function checkCentred(where, frame)
    local r = box(frame)
    check(math.abs((r[1] + r[3]) / 2 - UIParent.width / 2) < 0.01, where .. ": centred across the screen at " .. show(r))
end

scenario("screen_defaults_do_not_overlap", function()
    local ns = boot(nil)
    local p = ns.platform
    p.SetOption("dr", "anchor", "screen")
    ns.ui.anchors.SetLocked(false)
    local Column, anchors = ns.ui.anchors.Column, ns.ui.anchors
    local timers = Column.Parts().timers
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        local n = checkApart(theme .. " defaults")
        -- Resources, Poisons & Buffs, Stealth Blockers, Diminishing Returns and Timers (Sap and Death Mark among them).
        check(n >= 5, theme .. ": every default screen frame counted, got " .. n)
        checkCentred(theme .. ": Timers", timers)
        checkCentred(theme .. ": Column", h.column())
        -- The resources and the timers each at their narrowest and widest, the one wider or narrower than the other.
        local low, high, _, default = Column.Widths()
        for _, widths in ipairs({ { low, high }, { high, low }, { high, high } }) do
            p.SetOption("resources", "width", widths[1])
            p.SetOption("trackers", "width", widths[2])
            local what = ("resources %d, timers %d wide"):format(widths[1], widths[2])
            checkCentred(theme .. ": Timers, " .. what, timers)
            checkCentred(theme .. ": Resources, " .. what, Column.Parts().resources)
            checkApart(theme .. ", " .. what)
        end
        p.SetOption("resources", "width", default)
        p.SetOption("trackers", "width", default)
        local small, big = anchors.Scales()
        for _, scale in ipairs({ small, big }) do
            anchors.SetScale(scale)
            checkCentred(theme .. ": Timers at scale " .. scale, timers)
            checkApart(theme .. ", scale " .. scale)
        end
        anchors.SetScale(1)
        for _, feature in ipairs(p.Features()) do
            for _, option in ipairs(feature.options or {}) do
                if option.kind == "select" then
                    local default = feature.db[option.key]
                    local values = type(option.values) == "function" and option.values(feature.db) or option.values
                    for _, value in ipairs(values) do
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
    local frame = h.box("resources")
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
-- The resources' box, free on the screen at the column's default place; the poisons stand elsewhere, so the layout
-- stays Free.
scenario("screen_mover_snaps_to_grid", function()
    local ns = boot({ version = 16, column = { point = { "TOP", "UIParent", "CENTER", 0, -104 },
        free = { resources = { point = { "TOP", "UIParent", "CENTER", 0, -104 } },
            weapons = { point = { "TOPLEFT", "UIParent", "CENTER", 400, -400 } } } } })
    ns.ui.anchors.SetLocked(false)
    local frame = h.box("resources")
    local mover = overlayOf(frame)
    check(frame._points[1][4] == 0 and frame._points[1][5] == -104, "the resources at their point")
    wow.cursor = { 700, 300 }
    mover.scripts.OnDragStart(mover)
    wow.advance(0.05)
    check(frame._points[1][4] == 0 and frame._points[1][5] == -104, "grabbing does not move the frame")
    for _, step in ipairs({ { 3, 2 }, { 11, -5 }, { -29, 17 }, { 101, -63 } }) do
        wow.cursor = { 700 + step[1], 300 + step[2] }
        wow.advance(0.05)
        local pt = frame._points[1]
        check(#frame._points == 1 and pt[1] == "TOP" and pt[2] == UIParent and pt[3] == "CENTER",
            "the top on UIParent's centre")
        check(pt[4] % GRID == 0 and pt[5] % GRID == 0, "on the grid: " .. pt[4] .. "," .. pt[5])
        check(math.abs(pt[4] - step[1]) <= GRID / 2 and math.abs(pt[5] - (-104 + step[2])) <= GRID / 2,
            "at the grid point nearest the cursor: " .. pt[4] .. "," .. pt[5])
    end
    mover.scripts.OnDragStop(mover)
    local saved = UltimateRogueUIDB.column.free.resources.point
    check(saved[1] == "TOP" and saved[2] == "UIParent" and saved[4] == 104 and saved[5] == -168, "the drop is saved: "
        .. list(saved))
    wow.cursor = { 100, 100 }
    wow.advance(0.05)
    check(frame._points[1][4] == 104, "dropped: the cursor no longer moves it")

    -- Combat ends a drag where it is; the client would refuse to move the frame.
    wow.cursor = { 700, 300 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 716, 300 }
    wow.advance(0.05)
    check(frame._points[1][4] == 120, "dragging again")
    wow.combat = true
    wow.cursor = { 800, 300 }
    wow.advance(0.05)
    check(frame._points[1][4] == 120 and UltimateRogueUIDB.column.free.resources.point[4] == 120, "combat: stopped and saved")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.advance(0.05)
    check(frame._points[1][4] == 120, "the drag does not come back after combat")
    noErrors("snapping")
end)

-- A right click puts any screen frame back at its feature's default point; a left click does nothing. With Diminishing
-- Returns on the screen, so its frame shows and drags too.
scenario("screen_mover_right_click_resets", function()
    local ns = boot(nil)
    ns.platform.SetOption("dr", "anchor", "screen")
    ns.platform.SetEnabled("pvp-coach", true)
    ns.ui.anchors.SetLocked(false)
    local frames = pinned()
    local titles = {}
    for _, frame in ipairs(frames) do titles[#titles + 1] = overlayOf(frame).title.text end
    table.sort(titles)
    check(table.concat(titles, ",") == "Diminishing Returns,Failed Press,Poisons & Buffs,PvP Coach,Resources,Stealth Blockers,Timers",
        "every screen frame, got " .. table.concat(titles, ","))
    for _, frame in ipairs(frames) do
        local mover = overlayOf(frame)
        local title = mover.title.text
        local default = show(box(frame))
        wow.cursor = { 683, 384 }
        mover.scripts.OnDragStart(mover)
        wow.cursor = { 683 + 64, 384 + 40 }
        wow.advance(0.05)
        mover.scripts.OnDragStop(mover)
        local moved = show(box(frame))
        check(moved ~= default, title .. ": dragged away")
        mover.scripts.OnMouseUp(mover, "LeftButton")
        check(show(box(frame)) == moved, title .. ": a left click leaves it")
        mover.scripts.OnMouseUp(mover, "RightButton")
        check(show(box(frame)) == default, title .. ": back at " .. default .. ", got " .. show(box(frame)))
        local saved = mover.layout.point
        check(_G[saved[2]] == frame._points[1][2] and saved[4] == frame._points[1][4] and saved[5] == frame._points[1][5],
            title .. ": the default point saved")
    end
    -- In combat the saved point changes at once. A frame with no secure button in it follows at once, the poisons'
    -- box, which holds secure buttons, after combat.
    for _, case in ipairs({ { "resources", true }, { "weapons", false } }) do
        local slot, now = case[1], case[2]
        local frame = h.box(slot)
        local mover = overlayOf(frame)
        local home = frame._points[1][4]
        wow.cursor = { 683, 384 }
        mover.scripts.OnDragStart(mover)
        wow.cursor = { 683 + 80, 384 }
        wow.advance(0.05)
        mover.scripts.OnDragStop(mover)
        local dragged = frame._points[1][4]
        check(dragged ~= home, slot .. ": dragged")
        wow.combat = true
        mover.scripts.OnMouseUp(mover, "RightButton")
        check(UltimateRogueUIDB.column.free[slot].point[4] == home, slot .. ": combat, saved at once")
        check(frame._points[1][4] == (now and home or dragged), slot .. (now and ": moved at once" or ": not moved yet"))
        wow.combat = false
        wow.fire("PLAYER_REGEN_ENABLED")
        check(frame._points[1][4] == home, slot .. ": after combat, back at the default point")
    end
    local frame = h.box("resources")
    local mover = overlayOf(frame)
    -- The default itself stays as declared.
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + 160, 384 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(frame._points[1][4] == 0, "the default point is never overwritten by a drag")
    noErrors("right click reset")
end)

-- Locking stops a drag in its tracks and hides every mover; unlocking shows the movers of the frames on the screen only.
scenario("screen_lock_ends_drags", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    anchors.SetLocked(false)
    local frame = h.box("resources")
    local mover = overlayOf(frame)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    mover.scripts.OnEnter(mover)
    anchors.SetLocked(true)
    check(not mover.shown and not mover.hot and not mover.scripts.OnUpdate, "locked: mover hidden, drag over")
    wow.cursor = { 900, 100 }
    wow.advance(0.05)
    local left, bottom, width, height = wow.rect(frame)
    check(left + width / 2 == 683 and bottom + height == 384 - 104, "the frame stays")
    anchors.SetLocked(false)
    for _, f in ipairs(pinned()) do check(overlayOf(f).shown, overlayOf(f).title.text .. ": shown when unlocked") end
    noErrors("lock")
end)
