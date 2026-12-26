-- Scenarios for the stack under a nameplate's cast bar (shared/ui/anchors/Nameplates.lua) and what resources puts
-- there: under the target's plate come the health bar, the cast bar, whose room stays kept while the enemy is not
-- casting, then the combo points, then the energy bar, each only if it is set to go there. The stub's plates are laid
-- out as Plater and the client lay theirs out, so wow.rect places everything that hangs on them.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot

-- The two kinds of plate: where the health bar is, and the bottom-most part of the cast bar the stack hangs from.
-- The client's CastBarsContainer holds the cast bar and, under it, the spell's icon and name.
local KINDS = {
    {
        name = "blizzard", make = wow.blizzardPlate,
        bar = function(plate) return plate.UnitFrame.healthBar end,
        cast = function(plate) return plate.UnitFrame.CastBarsContainer end,
        castBar = function(plate) return plate.UnitFrame.CastBarsContainer.castBar end,
    },
    {
        name = "plater", make = wow.platerPlate,
        bar = function(plate) return plate.unitFrame.healthBar end,
        cast = function(plate) return plate.unitFrame.castBar end,
        castBar = function(plate) return plate.unitFrame.castBar end,
    },
}
local RESERVE = 16

-- The energy's frame, the plate's row of points and the row under the character, the second made first.
local function widgets()
    local holder
    local rows = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") == "energy" then holder = f.parent end
        if rawget(f, "pips") and rawget(f, "spacing") then rows[#rows + 1] = f end
    end
    check(holder and #rows == 2, "the energy's frame and two pips rows")
    return holder, rows[2], rows[1]
end
-- The points in one place, as "Combo points" offered before they took two: on the plate, above or below it, puts the
-- plate's row there and hides the character's; any other place is the character's row's alone.
local ON_PLATE = { ["plate-top"] = "above", ["plate-bottom"] = "below" }
local function place(p, combo)
    p.SetOption("resources", "combo", ON_PLATE[combo] and "hidden" or combo)
    p.SetOption("resources", "comboPlate", ON_PLATE[combo] or "none")
end
local function target(token, plate)
    wow.plates[token] = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    wow.target = token
    wow.fire("PLAYER_TARGET_CHANGED")
end

-- left, bottom, right, top in UIParent units.
local function box(frame)
    local l, b, w, hgt = wow.rect(frame)
    check(l, "a frame with a place")
    return { l, b, l + w, b + hgt }
end
local function overlaps(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
local function same(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] end
local function centre(r) return (r[1] + r[3]) / 2 end
local function show(r) return ("%.1f..%.1f x %.1f..%.1f"):format(r[1], r[3], r[2], r[4]) end
-- frame hangs from the bottom edge of above, centred, gap pixels under it, and shows.
local function hangs(frame, above, gap)
    local p = frame._points[1]
    return frame.shown and #frame._points == 1 and p[1] == "TOP" and p[2] == above and p[3] == "BOTTOM"
        and (p[4] or 0) == 0 and p[5] == -gap
end
-- Top to bottom on the screen, each gap pixels under the one before, all centred on the first.
local function column(where, frames, gap)
    local first = box(frames[1])
    for i = 2, #frames do
        local over, under = box(frames[i - 1]), box(frames[i])
        check(under[4] == over[2] - (gap[i] or 0), where .. ": part " .. i .. " at " .. show(under) .. " right under "
            .. show(over))
        check(math.abs(centre(under) - centre(first)) < 1e-6, where .. ": part " .. i .. " centred")
    end
end

for _, kind in ipairs(KINDS) do
    -- Combo points alone under the plate: under the cast bar, whose room stays kept while the enemy is not casting,
    -- so a cast moves nothing.
    scenario("plates_combo_under_the_cast_bar_" .. kind.name, function()
        local ns = boot(nil)
        local holder, pips = widgets()
        local plate = kind.make()
        target("nameplate1", plate)
        place(ns.platform, "plate-bottom")
        local bar, cast, castBar = kind.bar(plate), kind.cast(plate), kind.castBar(plate)
        check(not castBar.shown, "the enemy is not casting")
        check(pips.parent == plate and hangs(pips, cast, 2), "the pips hang 2 under the cast bar")
        column(kind.name, { bar, cast, pips }, { nil, kind.name == "blizzard" and 2 or 0, 2 })
        local before = box(pips)
        check(not overlaps(before, box(cast)) and not overlaps(before, box(bar)), "clear of the cast bar and the health bar")
        castBar:Show()
        wow.fire("UNIT_SPELLCAST_START", "nameplate1")
        check(same(box(pips), before) and hangs(pips, cast, 2), "the enemy casts: nothing moves")
        castBar:Hide()
        check(same(box(pips), before), "the cast ends: nothing moves")
        check(holder.parent == h.column() and holder.shown, "the energy stays on the screen")
        noErrors("pips under the " .. kind.name .. " cast bar")
    end)

    -- Combo points and energy both under the plate: health bar, cast bar, combo points, energy bar.
    scenario("plates_energy_under_the_combo_" .. kind.name, function()
        local ns = boot(nil)
        local p = ns.platform
        local holder, pips = widgets()
        local plate = kind.make()
        target("nameplate1", plate)
        p.SetOption("resources", "energy", "plate")
        holder = widgets()
        place(p, "plate-bottom")
        local bar, cast = kind.bar(plate), kind.cast(plate)
        check(hangs(pips, cast, 2) and hangs(holder, pips, 2), "the pips under the cast bar, the energy under the pips")
        check(holder.parent == plate and pips.parent == plate, "both the plate's children")
        check(holder.height == UltimateRogueUIDB.features.resources.height and holder.width == UltimateRogueUIDB.features.resources.width,
            "the energy's frame holds the bar alone")
        column(kind.name, { bar, cast, pips, holder }, { nil, kind.name == "blizzard" and 2 or 0, 2, 2 })
        -- Another target and back: the same order, whichever the feature placed first.
        target("nameplate2", kind.make({ x = -300 }))
        check(hangs(pips, kind.cast(wow.plates.nameplate2), 2) and hangs(holder, pips, 2), "the next target: same order")
        wow.target = "nameplate1"
        wow.fire("PLAYER_TARGET_CHANGED")
        check(hangs(pips, cast, 2) and hangs(holder, pips, 2), "back: same order")
        -- Sizes change, the column follows.
        p.SetOption("resources", "comboSize", 24)
        p.SetOption("resources", "height", 30)
        column(kind.name .. ", bigger", { bar, cast, pips, holder }, { nil, kind.name == "blizzard" and 2 or 0, 2, 2 })
        noErrors("energy under the pips under the " .. kind.name .. " cast bar")
    end)

    -- A plate whose cast bar is not found keeps the client's default cast bar height free under the health bar.
    scenario("plates_no_cast_bar_keeps_its_room_" .. kind.name, function()
        local ns = boot(nil)
        local p = ns.platform
        local holder, pips = widgets()
        local plate = kind.make({ castBar = false })
        target("nameplate1", plate)
        p.SetOption("resources", "energy", "plate")
        holder = widgets()
        place(p, "plate-bottom")
        local bar = kind.bar(plate)
        check(hangs(pips, bar, RESERVE + 2) and hangs(holder, pips, 2), "room for a cast bar, then the pips and the energy")
        column(kind.name, { bar, pips, holder }, { nil, RESERVE + 2, 2 })
        if kind.name == "plater" then
            check(pips._points[1][2] ~= plate.UnitFrame.CastBarsContainer, "never the hidden client cast bar under Plater")
        end
        noErrors("no cast bar on a " .. kind.name .. " plate")
    end)
end

-- The energy alone under the plate sits right under the cast bar, wherever the pips are; when the pips leave the
-- stack the energy moves up, and when they come back it goes under them again.
scenario("plates_energy_alone_under_the_cast_bar", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, pips, screenPips = widgets()
    local plate = wow.platerPlate()
    target("nameplate1", plate)
    local cast = plate.unitFrame.castBar
    p.SetOption("resources", "energy", "plate")
    holder = widgets()
    for _, combo in ipairs({ "with-energy", "below-energy", "separate", "plate-top" }) do
        place(p, combo)
        check(hangs(holder, cast, 2), combo .. ": the energy right under the cast bar")
        check(not overlaps(box(holder), box(cast)), combo .. ": clear of the cast bar")
    end
    place(p, "plate-bottom")
    check(hangs(pips, cast, 2) and hangs(holder, pips, 2), "pips back under the plate: first again")
    place(p, "separate")
    check(hangs(holder, cast, 2) and not pips.shown and screenPips.parent == UIParent,
        "pips to the screen: the energy moves up")
    -- Both rows at once: the plate's under the cast bar, the energy under it holding its own over the bar.
    p.SetOption("resources", "combo", "with-energy")
    p.SetOption("resources", "comboPlate", "below")
    check(hangs(pips, cast, 2) and hangs(holder, pips, 2) and screenPips.parent == holder and screenPips.shown,
        "both rows: the plate's first, then the energy with its own")
    place(p, "plate-bottom")
    p.SetOption("resources", "energy", "screen")
    holder = widgets()
    check(hangs(pips, cast, 2) and holder.parent == h.column(), "energy to the screen: the pips stay right under the cast bar")
    noErrors("the energy alone under the plate")
end)

-- Dungeon plates may have secret geometry: the stack only sets anchors and reads nothing, and a plate whose fields
-- refuse to be read takes nothing.
scenario("plates_secret_geometry", function()
    local ns = boot(nil)
    local p = ns.platform
    local plates = ns.ui.anchors.Nameplates
    local holder, platePips, screenPips = widgets()
    local pips = platePips
    p.SetOption("resources", "energy", "plate")
    holder = widgets()
    place(p, "plate-bottom")
    target("nameplate3", wow.forbiddenPlate())
    check(not holder.shown and not pips.shown, "a plate that refuses to be read: both hidden")
    local loose = CreateFrame("Frame", nil, UIParent)
    check(not plates.Below(loose, "nameplate3", 1, 2) and not loose.shown, "Below says false and hides")
    for _, kind in ipairs(KINDS) do
        local plate = kind.make({ secret = true })
        target("nameplate1", plate)
        local cast = kind.cast(plate)
        check(hangs(pips, cast, 2) and hangs(holder, pips, 2), kind.name .. ", secret: both placed")
        check(issecretvalue(holder:GetWidth()) and issecretvalue(pips:GetHeight()), kind.name .. ": their size reads secret")
        for _, combo in ipairs({ "with-energy", "below-energy", "plate-top", "plate-bottom" }) do
            place(p, combo)
            p.SetOption("resources", "comboSize", combo == "with-energy" and 20 or 14)
            local row = ON_PLATE[combo] and platePips or screenPips
            check(holder.shown and row.shown, kind.name .. ", secret, " .. combo .. ": shown")
        end
        wow.combat = true
        target("nameplate2", kind.make({ secret = true, x = 200 }))
        check(hangs(pips, kind.cast(wow.plates.nameplate2), 2) and hangs(holder, pips, 2), kind.name .. ": in combat too")
        wow.combat = false
        wow.fire("PLAYER_REGEN_ENABLED")
    end
    noErrors("on plates with secret geometry")
end)

-- The stack itself, with plain frames: order, gaps, leaving by any anchor, plates coming and going.
scenario("plates_stack", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    local plates = anchors.Nameplates
    local one, two = wow.platerPlate(), wow.blizzardPlate({ x = 300 })
    wow.plates.nameplate1, wow.plates.nameplate2 = one, two
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    local cast1, cast2 = one.unitFrame.castBar, two.UnitFrame.CastBarsContainer
    local function frame(height)
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(60, height)
        return f
    end
    local a, b, c, d = frame(10), frame(14), frame(8), frame(6)
    check(plates.Below(c, "nameplate1", 3, 1) and plates.Below(a, "nameplate1", 1, 2) and plates.Below(b, "nameplate1", 2, 4),
        "placed")
    check(hangs(a, cast1, 2) and hangs(b, a, 4) and hangs(c, b, 1), "by order, not by call, each with its own gap")
    check(a.parent == one and b.parent == one and c.parent == one, "the plate's children")
    column("stack", { a, b, c }, { nil, 4, 1 })
    plates.Below(d, "nameplate1", 2, 0)
    check(hangs(d, b, 0) and hangs(c, d, 1), "equal order: the one that joined first stays first")
    plates.Below(b, "nameplate1", 2, 4)
    check(hangs(b, a, 4) and hangs(d, b, 0), "placed again: it keeps its place")
    -- Any other anchor takes a frame out, and the frames under it move up.
    plates.Attach(b, "nameplate1", "RIGHT", 2)
    check(hangs(d, a, 0) and hangs(c, d, 1) and b._points[1][1] == "LEFT", "Attach: out of the stack")
    anchors.Screen(d, { point = { "CENTER", "UIParent", "CENTER", 0, 0 } }, "D")
    check(hangs(c, a, 1) and d.parent == UIParent, "Screen: out of the stack")
    anchors.Unpin(a)
    check(hangs(c, cast1, 1), "Unpin: out of the stack")
    -- Another plate has a stack of its own.
    plates.Below(a, "nameplate1", 1, 2)
    plates.Below(c, "nameplate2", 1, 2)
    check(hangs(a, cast1, 2) and hangs(c, cast2, 2) and c.parent == two, "a frame moves to another plate's stack")
    check(not plates.Below(c, "nameplate9", 1, 2) and not c.shown, "no plate: false, hidden")
    plates.Below(b, "nameplate2", 1, 2)
    check(hangs(b, cast2, 2), "the frame that had no plate left that stack")
    check(throws(plates.Below, b, "nameplate2"), "order is a number")
    -- The plate goes away: its stack hides and is let go, so the plate, back for another unit, starts empty.
    plates.Below(b, "nameplate1", 2, 2)
    wow.plates.nameplate1 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not a.shown and not b.shown, "plate removed: its stack hidden")
    wow.plates.nameplate4 = one
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
    plates.Below(d, "nameplate4", 5, 2)
    check(hangs(d, cast1, 2), "the plate back for another unit: a new frame right under its cast bar")
    noErrors("in the stack")
end)

-- Beside and above the health bar: the combat indicator on every side and size, and the DR row past it in its row.
-- Neither reaches down to the cast bar or to the stack under it, even with the widest energy bar.
for _, kind in ipairs(KINDS) do
    scenario("plates_side_frames_clear_of_the_stack_" .. kind.name, function()
        wow.instanceType = "pvp"
        local ns = boot(nil)
        local p = ns.platform
        local holder, pips = widgets()
        local plate = kind.make()
        wow.units.nameplate1 = { guid = "Player-1-00000001", name = "Enemy", player = true }
        wow.units.target = wow.units.nameplate1
        wow.inCombat.nameplate1 = true
        target("nameplate1", plate)
        p.SetOption("resources", "energy", "plate")
        holder = widgets()
        p.SetOption("dr", "anchor", "nameplate")
        wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1833", 1833)
        local row
        for _, f in ipairs(wow.all()) do
            if rawget(f, "cells") and f.parent == plate and f.shown then row = f end
        end
        check(row and row._points[1][2] ~= holder, "the DR row on the plate, out of the stack under the energy")
        local indicator
        for _, f in ipairs(wow.all()) do
            if f.parent and f.parent.parent == plate and rawget(f, "cross") and f.cross.shown then indicator = f end
        end
        check(indicator and indicator.shown, "the combat indicator on the plate")
        local bar, cast = kind.bar(plate), kind.cast(plate)
        for _, combo in ipairs({ "plate-bottom", "with-energy" }) do
            place(p, combo)
            for _, width in ipairs({ 180, 400 }) do
                p.SetOption("resources", "width", width)
                for _, side in ipairs({ "LEFT", "RIGHT", "TOP" }) do
                    p.SetOption("combat-indicator", "side", side)
                    for _, size in ipairs({ 16, 40 }) do
                        p.SetOption("combat-indicator", "size", size)
                        local where = ("%s, combo %s, energy %d, indicator %s %d"):format(kind.name, combo, width, side, size)
                        local below = { { "cast bar", cast }, { "energy", holder } }
                        if combo == "plate-bottom" then below[#below + 1] = { "combo points", pips } end
                        if side ~= "TOP" and size == 16 then
                            local r, b = box(indicator), box(bar)
                            check(math.abs((r[2] + r[4]) - (b[2] + b[4])) < 0.01,
                                where .. ": the combat indicator centred on the health bar")
                        end
                        for _, beside in ipairs({ { "combat indicator", indicator }, { "DR row", row } }) do
                            local r = box(beside[2])
                            check(not overlaps(r, box(bar)), where .. ": " .. beside[1] .. " clear of the health bar")
                            for _, part in ipairs(below) do
                                check(not overlaps(r, box(part[2])), where .. ": " .. beside[1] .. " at " .. show(r)
                                    .. " overlaps the " .. part[1] .. " at " .. show(box(part[2])))
                            end
                        end
                    end
                end
            end
        end
        noErrors("side frames beside the stack")
    end)
end

-- Plater's icons beside the health bar, with its default profile: the indicators, elite, rare, faction and the like,
-- and the raid mark, all on the bar's left and drawn over what stands there. The row of marks on that side starts
-- past the outermost one shown and follows them as Plater shows, hides and moves them; with nothing of Plater's there
-- it stands next to the bar.
scenario("plates_row_clear_of_plater_icons", function()
    local ns = boot(nil)
    local plates = ns.ui.anchors.Nameplates
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.units.nameplate1 = { guid = "Creature-0-1-1-1-116-0000000001", name = "Defias Pillager", creature = 7 }
    local bar, raid = plate.unitFrame.healthBar, plate.unitFrame.PlaterRaidTargetFrame
    -- Plater handles the new plate before the row is made, as either may come first.
    plate.platerIcons = { 12, 12 }
    Plater.UpdateIndicators(plate)
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local function mark()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(16, 16)
        return f
    end
    local marks = { mark(), mark(), mark() }
    for order, f in ipairs(marks) do check(plates.Beside(f, "nameplate1", "LEFT", order, 2), "in the row") end
    -- Plater's icons shown now: its indicators and the raid mark.
    local function icons()
        local list = {}
        for i = 1, plate.IconIndicators.Next - 1 do list[#list + 1] = plate.IconIndicators[i] end
        if raid.RaidTargetIcon.shown then list[#list + 1] = raid end
        return list
    end
    -- side LEFT or RIGHT: no mark on an icon, the first 2 past the outermost icon or with none 2 off the bar.
    local function clear(where, side)
        side = side or "LEFT"
        local outer = side == "LEFT" and box(bar)[1] or box(bar)[3]
        for _, icon in ipairs(icons()) do
            local r = box(icon)
            for i, f in ipairs(marks) do
                check(not overlaps(box(f), r), where .. ": mark " .. i .. " at " .. show(box(f)) .. " on Plater's icon at "
                    .. show(r))
            end
            if side == "LEFT" and r[1] < outer and r[3] <= box(bar)[1] then outer = r[1] end
            if side == "RIGHT" and r[3] > outer and r[1] >= box(bar)[3] then outer = r[3] end
        end
        local first = box(marks[1])
        local off = side == "LEFT" and outer - first[3] or first[1] - outer
        check(math.abs(off - 2) < 0.01, where .. ": the first mark 2 past " .. outer .. ", not " .. off)
        local b = box(bar)
        check(math.abs((first[2] + first[4]) - (b[2] + b[4])) < 0.01, where .. ": centred on the bar")
    end
    clear("a rare elite")
    plate.platerIcons = { 12 }
    Plater.UpdateIndicators(plate)
    clear("an elite, after Plater's update")
    plate.platerIcons = {}
    Plater.UpdateIndicators(plate)
    clear("no indicator")
    plate.platerRaidMark = true
    Plater.UpdatePlateRaidMarker(plate)
    clear("a raid mark")
    plate.platerIcons = { 12, 12, 10 }
    Plater.UpdateIndicators(plate)
    clear("a raid mark past three indicators")
    plate.platerRaidMark = false
    Plater.UpdatePlateRaidMarker(plate)
    clear("the raid mark gone")
    Plater.db.profile.indicator_scale = 1.5
    Plater.UpdateIndicators(plate)
    clear("indicators at scale 1.5")
    -- Plater's indicators on the right: the left row next to the bar, a right row past them.
    Plater.db.profile.indicator_anchor = { side = 6, x = 2, y = 0 }
    Plater.UpdateIndicators(plate)
    clear("indicators on the right, the row on the left")
    for order, f in ipairs(marks) do plates.Beside(f, "nameplate1", "RIGHT", order, 2) end
    clear("indicators and the row on the right", "RIGHT")
    -- Secret geometry: no error, the row past the raid mark, which reaches farther by default.
    Plater.db.profile.indicator_anchor = { side = 2, x = -2, y = 0 }
    local secret = wow.platerPlate({ secret = true, x = 300 })
    wow.plates.nameplate2 = secret
    wow.units.nameplate2 = wow.units.nameplate1
    secret.platerIcons, secret.platerRaidMark = { 12 }, true
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    Plater.UpdateIndicators(secret)
    Plater.UpdatePlateRaidMarker(secret)
    local f = mark()
    check(plates.Beside(f, "nameplate2", "LEFT", 1, 2) and f.shown, "secret: in the row")
    for _, icon in ipairs({ secret.IconIndicators[1], secret.unitFrame.PlaterRaidTargetFrame }) do
        check(not overlaps(box(f), box(icon)), "secret: clear of Plater's icon at " .. show(box(icon)))
    end
    noErrors("beside Plater's icons")
end)

-- The client measures nothing on a plate: a tall mark is still lifted over the stack under the cast bar.
scenario("plates_tall_mark_measures_nothing", function()
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local mark = CreateFrame("Frame", nil, UIParent)
    mark:SetSize(40, 40)
    check(ns.ui.anchors.Nameplates.Beside(mark, "nameplate1", "LEFT", 1, 2), "in the row")
    check(box(mark)[2] == box(plate.unitFrame.castBar)[2], "its foot level with the cast bar's: " .. show(box(mark)))
    check(not (UltimateRogueUIDB.probe and UltimateRogueUIDB.probe.placement), "no refused call")
    noErrors("a tall mark")
end)

-- Sap Helper's own mark on a Plater plate stands past Plater's elite icon, not under it.
scenario("plates_sap_helper_clear_of_plater_icons", function()
    boot(nil)
    local plate = wow.platerPlate()
    plate.platerIcons = { 12 }
    wow.plates.nameplate1 = plate
    wow.units.nameplate1 = { guid = "Creature-0-1-1-1-116-0000000001", name = "Defias Pillager", creature = 7 }
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    Plater.UpdateIndicators(plate)
    local slot
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and f.parent and f.parent.parent == plate then slot = f.parent end
    end
    check(slot and slot.shown, "Sap Helper's slot on the plate")
    local icon = plate.IconIndicators[1]
    check(not overlaps(box(slot), box(icon)) and box(slot)[3] <= box(icon)[1],
        "Sap Helper at " .. show(box(slot)) .. " past Plater's icon at " .. show(box(icon)))
    noErrors("Sap Helper beside Plater's icons")
end)
