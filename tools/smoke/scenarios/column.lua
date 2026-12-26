-- Scenarios for shared/ui/anchors/Column.lua and the screen's scale: the parts under the character stand in one
-- column, each with a mover of its own, the first drag frees them all, a part that is off leaves no hole in the
-- column, the scale reaches every frame on the screen, and saves from before the column take its width and scale.
local h = ...
local wow, scenario, check, noErrors, boot, throws = h.wow, h.scenario, h.check, h.noErrors, h.boot, h.throws

-- left, bottom, right, top of a frame in UIParent units.
local function box(frame)
    local l, b, w, hgt = wow.rect(frame)
    check(l, "a frame placed on the screen")
    return { l, b, l + w, b + hgt }
end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function show(r) return ("%.1f..%.1f x %.1f..%.1f"):format(r[1], r[3], r[2], r[4]) end
-- Where a SetPoint point of a box sits, as x, y.
local SHARES = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }
local function at(r, point)
    local share = SHARES[point]
    return r[1] + share[1] * (r[3] - r[1]), r[2] + share[2] * (r[4] - r[2])
end

-- Every part of the column now, by slot.
local function parts(ns) return ns.ui.anchors.Column.Parts() end
local SLOTS = { "resources", "timers", "weapons", "stealth" }
local TITLES = { resources = "Resources", timers = "Timers", weapons = "Poisons & Buffs", stealth = "Stealth Blockers" }

-- Drags a slot's mover by dx, dy in UIParent units.
local function drag(slot, dx, dy)
    local mover = h.overlayOf(h.box(slot))
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + dx, 384 + dy }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
end
-- Every slot's box on the screen, by slot.
local function boxes()
    local out = {}
    for _, slot in ipairs(SLOTS) do out[slot] = box(h.box(slot)) end
    return out
end
local function same(a, b) return near(a[1], b[1]) and near(a[2], b[2]) and near(a[3], b[3]) and near(a[4], b[4]) end

-- By default every part stands in the column: the resources at its top, the timer list under them, Stealth right of
-- the column's top and the poisons under it. Nothing stands left of the list. The column shows no mover; each part's
-- box carries one, titled after the part, and none is the part's own.
scenario("column_holds_the_parts", function()
    local ns = boot(nil)
    local docked, column = parts(ns), h.column()
    check(docked.deathMark == nil, "no slot for Death Mark: it is a timer row")
    check(not h.overlayOf(column).shown and h.overlayOf(column).title.text == nil, "no Column mover")
    for _, slot in ipairs(SLOTS) do
        local frame = docked[slot]
        check(frame and frame.parent == column, slot .. ": in the column")
        check(not h.overlayOf(frame), slot .. ": no mover of the part's own")
        check(h.screenFrame(TITLES[slot]) == h.box(slot), slot .. ": its box carries the mover " .. TITLES[slot])
        check(not h.overlayOf(h.box(slot)).shown, slot .. ": locked, the mover hidden")
    end
    local res, list = box(docked.resources), box(docked.timers)
    local weapons, stealth = box(docked.weapons), box(docked.stealth)
    check(near(res[4], 384 - 104) and near((res[1] + res[3]) / 2, 683), "the resources at the column's top, centred")
    check(near(list[4], res[2] - 8), "the timer list 8 px under them")
    check(near(stealth[1], math.max(683 + 60, res[3]) + 8) and near(stealth[4], res[4]), "Stealth right of the top")
    check(near(weapons[1], stealth[1]) and near(weapons[4], stealth[2] - 8), "the poisons under Stealth")
    noErrors("the column")
end)

-- Unlocked, each part shows its own mover over itself, every part in its box. Each part under another in its stack
-- stands 16 lower, and the side stack 16 further right, so every title stands clear of the boxes and titles around it.
-- A part that is off or hidden keeps its mover, the size its part last had, where the column puts it, and the parts
-- under it keep their places, so no two movers overlap. Locked again, the column closes up.
local SHIFT = { resources = { 0, 0 }, timers = { 0, -16 }, stealth = { 16, 0 }, weapons = { 16, -16 } }
scenario("column_unlocked_every_part_has_a_mover", function()
    local ns = boot(nil)
    local p, docked = ns.platform, parts(ns)
    local locked = {}
    for _, slot in ipairs(SLOTS) do locked[slot] = box(docked[slot]) end
    ns.ui.anchors.SetLocked(false)
    local before = boxes()
    for _, slot in ipairs(SLOTS) do
        local mover = h.overlayOf(h.box(slot))
        check(mover.shown and mover.title.text == TITLES[slot], slot .. ": its mover shows, titled " .. TITLES[slot])
        check(docked[slot].parent == h.box(slot) and same(box(docked[slot]), before[slot]), slot .. ": the part in its box")
        local was, now, shift = locked[slot], before[slot], SHIFT[slot]
        check(near(now[1] - was[1], shift[1]) and near(now[4] - was[4], shift[2]), slot .. ": moved by "
            .. shift[1] .. "," .. shift[2] .. " from the column, at " .. show(now))
    end
    p.SetEnabled("resources", false)
    p.SetEnabled("stealth-guard", false)
    check(parts(ns).resources == nil, "Resources off: out of the column")
    local now = boxes()
    for _, slot in ipairs(SLOTS) do
        check(h.overlayOf(h.box(slot)).shown and same(now[slot], before[slot]), slot .. ": its mover where it was, at "
            .. show(now[slot]))
    end
    check(same(box(docked.timers), before.timers), "the timer list stays under the room of the resources")
    ns.ui.anchors.SetLocked(true)
    check(near(box(docked.timers)[4], locked.resources[4]), "locked: the list up at the column's top")
    check(near(box(docked.weapons)[4], locked.stealth[4]), "locked: the poisons up in the place of Stealth")
    check(docked.timers.parent == h.column(), "locked: back in the column")
    noErrors("movers of the parts")
end)

-- The first drop of any part turns the column Free: every part saved where it stands, at any scale, so only the
-- dragged one moves. In Free each part keeps its own place: another drag moves only it, a hidden part leaves its
-- hole, and the places stay after a reload. A drag that starts in combat moves nothing and changes no layout.
scenario("column_first_drag_frees_every_part", function()
    local ns = boot(nil)
    local anchors, docked = ns.ui.anchors, parts(ns)
    anchors.SetScale(1.5)
    anchors.SetLocked(false)
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    local mover = h.overlayOf(h.box("timers"))
    mover.scripts.OnDragStart(mover)
    check(not mover.scripts.OnUpdate and UltimateRogueUIDB.column.free == nil, "combat: no drag, still the column")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    local before = boxes()
    drag("timers", 64, -40)
    local free = UltimateRogueUIDB.column.free
    check(type(free) == "table", "Free now")
    local now = boxes()
    for _, slot in ipairs(SLOTS) do
        check(type(free[slot]) == "table" and free[slot].point[2] == "UIParent", slot .. ": a point of its own")
        check(docked[slot].parent == h.box(slot) and same(box(docked[slot]), now[slot]), slot .. ": in its box")
        if slot ~= "timers" then
            check(same(now[slot], before[slot]), slot .. ": stays at " .. show(before[slot]) .. ", got " .. show(now[slot]))
        end
    end
    local moved = now.timers
    -- The point it hangs by lands on the 8-point grid, so it lands within 4 of the cursor's move.
    check(math.abs(moved[1] - before.timers[1] - 64) <= 4 and math.abs(moved[4] - before.timers[4] + 40) <= 4,
        "the timers moved alone, to " .. show(moved) .. " from " .. show(before.timers))
    drag("resources", -80, 16)
    local after = boxes()
    check(same(after.timers, moved) and same(after.weapons, before.weapons), "a second drag moves only the resources")
    -- Locked in Free: a hidden part leaves its hole.
    anchors.SetLocked(true)
    check(docked.weapons.parent == h.box("weapons"), "locked: the parts stay in their boxes")
    docked.weapons:Hide()
    check(same(box(docked.stealth), after.stealth), "the poisons hidden: Stealth stays")
    docked.weapons:Show()
    -- After a reload, every part where it was: locked, out of test mode, the timer list one row tall again.
    local locked = boxes()
    local saved = UltimateRogueUIDB
    boot(saved)
    for _, slot in ipairs(SLOTS) do
        check(same(box(h.box(slot)), locked[slot]), slot .. ": after a reload at " .. show(locked[slot]) .. ", got "
            .. show(box(h.box(slot))))
    end
    noErrors("freeing the parts")
end)

-- In Free a right click puts one part back where the column puts it, and the layout stays Free; the reset in
-- General's header brings the column back: no free points, the parts in the column.
scenario("column_right_click_and_reset", function()
    local ns = boot(nil)
    local anchors, docked = ns.ui.anchors, parts(ns)
    anchors.SetScale(1.3)
    local column = {}
    for _, slot in ipairs(SLOTS) do column[slot] = box(docked[slot]) end
    anchors.SetLocked(false)
    local home = boxes()
    drag("weapons", 96, 64)
    drag("stealth", -200, 0)
    local mover = h.overlayOf(h.box("weapons"))
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(same(box(h.box("weapons")), home.weapons), "the poisons back where the column puts them: "
        .. show(box(h.box("weapons"))))
    check(type(UltimateRogueUIDB.column.free) == "table" and not same(box(h.box("stealth")), home.stealth), "still Free")
    ns.ui.anchors.Column.Reset()
    check(UltimateRogueUIDB.column.free == nil, "reset: no free points")
    check(docked.stealth.parent == h.box("stealth") and same(box(h.box("stealth")), home.stealth),
        "reset, unlocked: Stealth back in the column's place, in its box")
    anchors.SetLocked(true)
    for _, slot in ipairs(SLOTS) do
        check(docked[slot].parent == h.column() and same(box(docked[slot]), column[slot]), slot .. ": in the column")
    end
    noErrors("right click and reset")
end)

-- A part that is off leaves no hole: the parts under it in its stack move up into its place, whether its feature is
-- off or the feature hid its frame in combat, where the column does not move frames.
scenario("column_part_off_leaves_no_hole", function()
    local ns = boot(nil)
    local p, docked = ns.platform, parts(ns)
    local top = box(docked.resources)[4]
    local stealthTop = box(docked.stealth)[4]
    p.SetEnabled("resources", false)
    check(parts(ns).resources == nil, "Resources off: out of the column")
    local list = box(docked.timers)
    check(near(list[4], top), "the timer list up at the column's top: " .. show(list))
    check(near(box(docked.stealth)[4], stealthTop), "Stealth stays at the top")
    p.SetEnabled("resources", true)
    check(near(box(docked.timers)[4], box(docked.resources)[2] - 8), "Resources back: the list under them again")
    -- Stealth off: the poisons up in its place.
    p.SetEnabled("stealth-guard", false)
    check(near(box(docked.weapons)[4], stealthTop), "Stealth off: the poisons at the top: " .. show(box(docked.weapons)))
    p.SetEnabled("stealth-guard", true)
    check(near(box(docked.weapons)[4], box(docked.stealth)[2] - 8), "Stealth back: the poisons under it")
    -- In combat a hidden part folds away by itself: nothing moves a frame, the client closes the gap. The poisons'
    -- frame holds secure buttons, so the client hides or shows it in combat for no one.
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    check(throws(function() docked.weapons:Hide() end), "the poisons' frame is protected in combat")
    docked.resources:Hide()
    check(near(box(docked.timers)[4], top), "the list up under a hidden resources frame")
    docked.resources:Show()
    check(near(box(docked.timers)[4], box(docked.resources)[2] - 8), "shown again: back in place")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    -- Nothing left: nothing shows.
    for _, id in ipairs({ "resources", "trackers", "sap", "weapons", "stealth-guard" }) do p.SetEnabled(id, false) end
    for slot, frame in pairs(docked) do
        check(not frame:IsVisible(), slot .. ": every part off, nothing shows")
    end
    noErrors("parts off")
end)

-- In combat Lua links the column only while no secure frame stands in it. With the poisons' buttons in it, a part
-- that comes back in combat keeps the place it had and the column links after combat.
scenario("column_in_combat_with_secure_parts", function()
    local ns = boot(nil)
    local p = ns.platform
    local docked = parts(ns)
    local stealthTop, resourcesTop = box(docked.stealth)[4], box(docked.resources)[4]
    p.SetEnabled("stealth-guard", false)
    p.SetEnabled("resources", false)
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    p.SetEnabled("stealth-guard", true)
    p.SetEnabled("resources", true)
    noErrors("parts back in combat beside the secure poisons")
    check(docked.resources:IsVisible() and near(box(docked.resources)[4], resourcesTop),
        "Resources show at once, where they stood")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(parts(ns).stealth == docked.stealth and near(box(docked.stealth)[4], stealthTop),
        "after combat Stealth stands right of the resources again: " .. show(box(docked.stealth)))
    noErrors("after combat")
end)

-- The scale reaches every frame on the screen: the column, and the parts in it with it, combo points on their own and
-- Diminishing Returns. Each keeps its place, its mover's title reads at scale 1, and in a match the change waits for
-- the aura buttons to open.
scenario("column_scale_applies_to_the_screen", function()
    wow.instanceType = "pvp"
    local ns = boot(nil)
    local anchors, docked = ns.ui.anchors, parts(ns)
    ns.platform.SetOption("resources", "combo", "separate")
    ns.platform.SetOption("dr", "anchor", "screen")
    local column, combo, dr = h.column(), h.screenFrame("Combo Points"), h.screenFrame("Diminishing Returns")
    check(column and combo and dr, "the column, the combo points and the DR frame on the screen")
    local before = {}
    for _, frame in ipairs({ column, combo, dr }) do before[frame] = box(frame) end
    local list = box(docked.timers)
    anchors.SetScale(1.5)
    check(UltimateRogueUIDB.scale == 1.5 and anchors.Scale() == 1.5, "saved")
    for _, frame in ipairs({ column, combo, dr }) do
        local title = h.overlayOf(frame).title.text or "Column"
        check(frame.scale == 1.5 and h.overlayOf(frame).scale == 1 / 1.5, title .. ": scaled, its mover at scale 1")
        local was, now = before[frame], box(frame)
        local point = frame._points[1][1]
        local x0, y0 = at(was, point)
        local x1, y1 = at(now, point)
        check(near(x0, x1) and near(y0, y1), title .. ": the point it hangs by, " .. point .. ", stays")
        check(near(now[3] - now[1], 1.5 * (was[3] - was[1])), title .. ": half again as wide")
    end
    local scaled = box(docked.timers)
    check(near(scaled[3] - scaled[1], 1.5 * (list[3] - list[1])) and docked.timers:GetEffectiveScale() == 1.5,
        "the parts take the column's scale")
    -- In a match the aura buttons are closed: the scale saves now and applies after.
    wow.restrict("PvPMatch", true)
    anchors.SetScale(0.73)
    check(UltimateRogueUIDB.scale == 0.7 and column.scale == 1.5 and dr.scale == 1.5, "in a match: saved on the step, not applied")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(column.scale == 0.7 and dr.scale == 0.7 and combo.scale == 0.7, "match over: applied")
    -- A frame leaving the screen goes back to scale 1.
    ns.platform.SetOption("resources", "combo", "with-energy")
    check(combo.scale == 1, "combo points back with the energy: scale 1, the column's scale through it")
    noErrors("scaling the screen")
end)

-- The energy bar, the row of points under the character and the one on the target's plate, made in that order.
local function energyAndPips()
    local bar
    local rows = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "status") and rawget(f, "kind") == "energy" then bar = f end
        if rawget(f, "pips") and rawget(f, "spacing") then rows[#rows + 1] = f end
    end
    check(bar and #rows == 2, "the energy bar and two pips rows")
    return bar, rows[1], rows[2]
end

-- The timer list keeps room for one row, not for every row it may show: the column's frame, which the client keeps on
-- the screen, stays on a 1366x768 screen at the highest scale, so the client never pushes it up. Rows that come and go
-- move neither the frame nor the parts above and beside the list.
scenario("column_timer_rows_never_lift_the_column", function()
    local ns = boot(nil)
    local anchors, p = ns.ui.anchors, ns.platform
    local _, high = anchors.Scales()
    anchors.SetScale(high)
    local column = h.column()
    local frame = box(column)
    check(frame[2] >= 0 and frame[4] <= UIParent.height, "the column's frame on the screen at scale " .. high .. ": "
        .. show(frame))
    local before = {}
    for slot, part in pairs(parts(ns)) do before[slot] = box(part) end
    for _, option in ipairs({ "rupture", "sliceAndDice", "garrote" }) do
        p.SetOption("trackers", option, false)
        check(near(box(column)[2], frame[2]) and near(box(column)[4], frame[4]), option .. " off: the column's frame stays at "
            .. show(box(column)))
        for slot, part in pairs(parts(ns)) do
            local now, was = box(part), before[slot]
            check(near(now[2], was[2]) and near(now[4], was[4]), option .. " off: " .. slot .. " stays at " .. show(now))
        end
    end
    noErrors("rows that come and go")
end)

-- The resources and the timer list each take their own width, both centred on the column's axis, and the frames right
-- of the column stand clear of the wider one. A timers width saved in a match reaches the rows once the match is over.
scenario("column_parts_keep_their_own_widths", function()
    wow.instanceType = "pvp"
    local ns = boot(nil)
    local p = ns.platform
    local list = ns.ui.TimerList("timers")
    local bar = energyAndPips()
    local function centred(part) local r = box(part); return near((r[1] + r[3]) / 2, 683) end
    local function check2(resources, timers, what)
        local docked = parts(ns)
        check(docked.resources.width == resources and bar.width == resources, what .. ": the resources "
            .. resources .. " wide, got " .. docked.resources.width)
        check(list.root.width == timers and list.byKey.rupture.frame.width == timers and list.byKey.sap1.width == timers,
            what .. ": the timer rows " .. timers .. " wide, got " .. list.root.width)
        check(centred(docked.resources) and centred(docked.timers), what .. ": both centred on the column")
        check(near(box(docked.weapons)[1], 683 + math.max(resources, timers) / 2 + 8),
            what .. ": the poisons right of the wider part")
    end
    local default = h.defaults.width
    check2(default, default, "by default")
    p.SetOption("resources", "width", 200)
    check2(200, default, "wider bars")
    p.SetOption("trackers", "width", 300)
    check2(200, 300, "wider timers")
    wow.restrict("PvPMatch", true)
    p.SetOption("trackers", "width", 160)
    check(UltimateRogueUIDB.features.trackers.width == 160, "in a match: saved")
    check2(200, 300, "in a match: the rows wait")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check2(200, 160, "match over")
    noErrors("two widths")
end)

-- A frame carries the screen's scale once: combo points that join the energy drop their own at once and take the
-- column's through it, and on a plate they carry none, in a match too. A frame that comes to the screen in a match
-- takes the scale the other frames carry, and the saved one reaches them all when the match is over.
scenario("column_scale_carried_once", function()
    wow.instanceType = "pvp"
    local ns = boot(nil)
    local anchors, p = ns.ui.anchors, ns.platform
    local _, pips, plateRow = energyAndPips()
    anchors.SetScale(1.5)
    p.SetOption("resources", "combo", "separate")
    check(pips.scale == 1.5 and pips:GetEffectiveScale() == 1.5, "separate: the screen's scale")
    wow.restrict("PvPMatch", true)
    p.SetOption("resources", "combo", "with-energy")
    check(pips:GetEffectiveScale() == 1.5 and pips.scale == 1,
        "in a match, with the energy: the column's scale alone, got " .. pips:GetEffectiveScale())
    p.SetOption("resources", "combo", "separate")
    check(pips.scale == 1.5, "separate again: the screen's scale")
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    p.SetOption("resources", "comboPlate", "above")
    check(plateRow.parent == wow.plates.nameplate1 and plateRow:GetEffectiveScale() == 1 and pips.scale == 1.5,
        "in a match, the plate's row: no screen scale; the separate row keeps its own")
    anchors.SetScale(0.7)
    p.SetOption("resources", "combo", "with-energy")
    p.SetOption("resources", "combo", "separate")
    check(pips.scale == 1.5 and h.column().scale == 1.5, "a new scale in a match: back on the screen with the column's 1.5")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(pips.scale == 0.7 and h.column().scale == 0.7, "match over: both 0.7")
    noErrors("the scale carried once")
end)

scenario("column_scale_after_reload", function()
    boot({ version = 11, theme = "blizzard", locked = true, features = {}, scale = 1.3, columnWidth = 200 })
    check(h.column().scale == 1.3 and h.column().width == 200, "the saved scale and width at once")
    noErrors("after a reload")
end)

-- Version 11: the first size changed from its default becomes the scale, the resources' width the column's, and the
-- old places of the frames now in the column go.
scenario("column_migration_from_sizes_and_places", function()
    local ns = boot({ version = 8, theme = "blizzard", locked = true, rowHeights = { timers = 33 },
        lists = { timers = { point = { "CENTER", "UIParent", "CENTER", 40, -300 } } },
        features = {
            resources = { width = 235, layout = { point = { "CENTER", "UIParent", "CENTER", 10, 10 } } },
            trackers = { deathMarkSize = 84, markLayout = { point = { "CENTER", "UIParent", "CENTER", 1, 1 } } },
            weapons = { size = 50, layout = { point = { "CENTER", "UIParent", "CENTER", 2, 2 } } },
            ["stealth-guard"] = { layout = { point = { "CENTER", "UIParent", "CENTER", 3, 3 } } },
        } })
    check(UltimateRogueUIDB.version >= 11, "at version 11 or later")
    check(ns.ui.anchors.Scale() == 1.5 and h.column().scale == 1.5, "the timer rows' 33 of 22: scale 1.5")
    local f = UltimateRogueUIDB.features
    check(f.resources.width == 235 and f.trackers.width == 235 and UltimateRogueUIDB.columnWidth == nil
        and h.column().width == 235, "the resources' width the column's, then the resources' and the timers' own")
    check(f.resources.layout == nil and f.trackers.deathMarkSize == nil
        and f.trackers.markLayout == nil and f.weapons.size == nil and f.weapons.layout == nil
        and f["stealth-guard"].layout == nil and UltimateRogueUIDB.rowHeights == nil and UltimateRogueUIDB.lists == nil,
        "the old keys gone")
    check(UltimateRogueUIDB.column.point[5] == -104, "the column at its default place")
    noErrors("migrating")
end)

scenario("column_migration_from_the_death_mark_size", function()
    boot({ version = 8, theme = "blizzard", locked = true, rowHeights = { timers = 22 },
        features = { trackers = { deathMarkSize = 40 }, weapons = { size = 50 } } })
    check(UltimateRogueUIDB.scale == 40 / 56 and h.column().scale == 0.7, "rows at their default: Death Mark's 40 of 56, 0.7")
end)

scenario("column_migration_from_the_defaults", function()
    local ns = boot({ version = 8, theme = "blizzard", locked = true, rowHeights = { timers = 22 },
        features = { trackers = { deathMarkSize = 56 }, weapons = { size = 36 }, resources = { width = 120 } } })
    check(ns.ui.anchors.Scale() == 1 and UltimateRogueUIDB.features.resources.width == 120 and h.column():GetScale() == 1,
        "sizes at their defaults: scale 1")
    check(UltimateRogueUIDB.features.weapons.size == nil, "the old keys gone all the same")
end)

-- Version 15: the column's one width becomes the resources' width and the timers' width, each the saved one; a save
-- with no width takes the defaults, and the shared width is gone.
scenario("column_width_migrates_into_both_widths", function()
    local ns = boot({ version = 14, theme = "blizzard", locked = true, columnWidth = 155,
        features = { resources = { healthText = true } } })
    local f = UltimateRogueUIDB.features
    check(UltimateRogueUIDB.version >= 15 and UltimateRogueUIDB.columnWidth == nil, "the shared width gone")
    check(f.resources.width == 155 and f.trackers.width == 155, "both widths the saved 155")
    local docked = parts(ns)
    check(docked.resources.width == 155 and docked.timers.width == 155 and h.column().width == 155,
        "the resources and the timer list 155 wide")
    noErrors("migrating the width")
end)

scenario("column_width_migration_without_a_width", function()
    boot({ version = 14, theme = "blizzard", locked = true, features = {} })
    local default = h.defaults.width
    check(UltimateRogueUIDB.features.resources.width == default and UltimateRogueUIDB.features.trackers.width == default
        and UltimateRogueUIDB.columnWidth == nil, "the defaults")
end)

-- The column's default place is under the character's feet, at -104. A save still at the old default, -56, moves there
-- once; a place the player dragged it to stays.
scenario("column_default_moves_under_the_feet", function()
    boot({ version = 15, column = { point = { "TOP", "UIParent", "CENTER", 0, -56 } } })
    check(UltimateRogueUIDB.version >= 16 and UltimateRogueUIDB.column.point[5] == -104 and h.column()._points[1][5] == -104,
        "the old default moves under the feet")
end)

scenario("column_dragged_place_stays", function()
    boot({ version = 15, column = { point = { "TOP", "UIParent", "CENTER", 40, -56 } } })
    check(UltimateRogueUIDB.column.point[4] == 40 and UltimateRogueUIDB.column.point[5] == -56, "a dragged place stays")
end)

-- The weapons' secure buttons hang under Stealth Blockers, so the client protects its frame as well: turned off or on in
-- combat the blockers go or stay unseen at once, and the frame follows the last wish after combat.
scenario("column_stealth_toggled_in_combat", function()
    local ns = boot(nil)
    local stealth = ns.ui.anchors.Column.Parts().stealth
    check(stealth:IsProtected(), "the weapons' anchor is protected")
    local function fight(on)
        wow.combat = on
        wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    local function toggle(on) ns.platform.SetEnabled("stealth-guard", on) end
    fight(true)
    toggle(false)
    check(not stealth:IsVisible() or stealth:GetAlpha() == 0, "off in combat: unseen at once")
    toggle(true)
    check(stealth:IsVisible() and stealth:GetAlpha() == 1, "on again in the same fight: seen")
    toggle(false)
    fight(false)
    check(not stealth.shown, "after combat: hidden, so the weapons move up")
    fight(true)
    toggle(true)
    fight(false)
    check(stealth:IsVisible() and stealth:GetAlpha() == 1, "turned on in combat: shown after it")
    noErrors("Stealth toggled in combat")
end)
