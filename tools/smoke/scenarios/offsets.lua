-- Scenarios for offset options: the kind in the feature registry and Store, the arrows in the settings window, and
-- resources' energy and combo offsets on top of every placement: on the screen, with the energy, above the target's
-- plate and in the stack under its cast bar.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local overlayOf = h.overlayOf

local THEMES = { "blizzard", "minimal", "tech" }
local GAP, RESERVE = 2, 16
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

-- Loads the addon over saved as RogueUIDB with register(ns) run where a feature file would, then logs in.
local function bootSaved(saved, register)
    RogueUIDB = saved
    local ns = wow.load(h.repo)
    local result = register and register(ns)
    wow.fire("ADDON_LOADED", "RogueUI")
    wow.login()
    return ns, result
end

-- The energy's frame, the energy bar in it, and the one pips row in the addon.
local function widgets()
    local bar, pips
    for _, f in ipairs(wow.all()) do
        if rawget(f, "status") and rawget(f, "kind") == "energy" then
            check(not bar, "one energy bar")
            bar = f
        end
        if rawget(f, "pips") and rawget(f, "spacing") then
            check(not pips, "one pips row")
            pips = f
        end
    end
    check(bar and pips, "the energy bar and the pips")
    return bar.parent, bar, pips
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
local function show(r) return ("%g..%g x %g..%g"):format(r[1], r[3], r[2], r[4]) end
local function near(a, b) return math.abs(a - b) < 1e-6 end
-- Box a is box b moved by dx, dy.
local function moved(a, b, dx, dy)
    return near(a[1], b[1] + dx) and near(a[3], b[3] + dx) and near(a[2], b[2] + dy) and near(a[4], b[4] + dy)
end
local function within(inner, outer)
    return inner[1] >= outer[1] - 1e-6 and inner[2] >= outer[2] - 1e-6 and inner[3] <= outer[3] + 1e-6
        and inner[4] <= outer[4] + 1e-6
end
local function centre(r) return (r[1] + r[3]) / 2 end
local function offset(x, y) return { x = x, y = y } end

-- The registry and Store ------------------------------------------------------------------------------------

local NUDGE = { key = "nudge", kind = "offset", label = "Nudge", min = -10, max = 10 }
local function fake(ns)
    local f = ns.platform.Feature("fake", { title = "Fake", icon = { file = "Interface\\Icons\\Ability_Stealth" },
        description = "Test.", options = { NUDGE }, defaults = {
        enabled = true, nudge = { x = 0, y = 0 }, layout = { point = { "CENTER", "UIParent", "CENTER", 0, 0 } } } })
    function f:OnEnable() end
    function f:OnDisable() end
    function f:OnSettings() end
    return f
end

-- An offset's value is one value: a saved one stays whole and keeps its table, and one that is no offset starts over
-- from the default, never mixed with it. SetOption takes only an offset within bounds.
scenario("offsets_store_keeps_the_value_whole", function()
    local kept = { x = 4, y = -6 }
    local saved = { version = 2, theme = "blizzard", locked = true, features = {
        fake = { nudge = kept, layout = {} },
        resources = { comboOffset = { x = 7 }, energyOffset = "up" },
    } }
    local ns, f = bootSaved(saved, fake)
    local db = RogueUIDB.features
    check(db.fake.nudge == kept and kept.x == 4 and kept.y == -6, "a saved offset is kept as it was")
    check(db.fake.layout.point and db.fake.layout.point[1] == "CENTER", "a table that is no option is still filled key by key")
    check(db.resources.comboOffset.x == 0 and db.resources.comboOffset.y == 0, "half an offset starts over at 0, 0, got "
        .. tostring(db.resources.comboOffset.x) .. ", " .. tostring(db.resources.comboOffset.y))
    check(db.resources.energyOffset.x == 0 and db.resources.energyOffset.y == 0, "a string starts over at 0, 0")
    ns.platform.SetOption("fake", "nudge", offset(10, -10))
    check(db.fake.nudge.x == 10 and db.fake.nudge.y == -10, "the bounds are inside")
    check(f.defaults.nudge.x == 0 and f.defaults.nudge.y == 0, "the default stays 0, 0")
    for _, bad in ipairs({ offset(11, 0), offset(0, -11), { x = 1 }, 3, "1,1" }) do
        check(throws(ns.platform.SetOption, "fake", "nudge", bad), "SetOption refuses " .. tostring(bad))
    end
    check(db.fake.nudge.x == 10, "a refused value changes nothing")
    noErrors("whole offsets")
end)

-- A missing offset is a copy of the default, and one out of bounds starts over from it.
scenario("offsets_store_fills_a_copy", function()
    local _, f = bootSaved({ version = 2, theme = "blizzard", locked = true, features = {
        resources = { comboOffset = offset(500, 0) } } }, fake)
    local nudge = RogueUIDB.features.fake.nudge
    check(nudge ~= f.defaults.nudge and nudge.x == 0 and nudge.y == 0, "a missing offset is a copy of the default")
    check(RogueUIDB.features.resources.comboOffset.x == 0, "out of bounds starts over")
    noErrors("copies")
end)

-- An offset option needs min and max around 0 and a default { x, y } within them.
-- Each declaration is right but for its offset, so only the offset can be what the registry refuses.
local ICON = { file = "Interface\\Icons\\Ability_Stealth" }
scenario("offsets_declared_right", function()
    bootSaved(nil, function(ns)
        local Feature = ns.platform.Feature
        check(throws(Feature, "a", { title = "A", icon = ICON, description = "Test.", defaults = { enabled = true, n = offset(0, 0) },
            options = { { key = "n", kind = "offset", label = "N" } } }), "an offset needs min and max")
        check(throws(Feature, "b", { title = "B", icon = ICON, description = "Test.", defaults = { enabled = true, n = { 0, 0 } },
            options = { { key = "n", kind = "offset", label = "N", min = -5, max = 5 } } }), "its default is { x, y }")
        check(throws(Feature, "c", { title = "C", icon = ICON, description = "Test.", defaults = { enabled = true, n = offset(9, 0) },
            options = { { key = "n", kind = "offset", label = "N", min = -5, max = 5 } } }), "its default is in bounds")
        check(throws(Feature, "d", { title = "D", icon = ICON, description = "Test.", defaults = { enabled = true, n = offset(0, 0) },
            options = { { key = "n", kind = "offset", label = "N", min = 1, max = 5 } } }), "its bounds hold 0")
    end)
    noErrors("declarations")
end)

-- Resources on the screen ------------------------------------------------------------------------------------

-- The energy moves by its offset and takes the pips that go with it along; the combo offset moves the pips alone,
-- above or below the bar, and the frame grows to hold them while the bar stays put. The mover covers the frame.
for _, theme in ipairs(THEMES) do
    for _, combo in ipairs({ "with-energy", "below-energy" }) do
        scenario("offsets_screen_" .. combo .. "_" .. theme, function()
            local where = theme .. " " .. combo
            local ns = boot({ version = 2, theme = theme, locked = false, features = { resources = { combo = combo, health = "hidden" } } })
            local p = ns.platform
            local holder, bar, pips = widgets()
            local bar0, pips0 = box(bar), box(pips)
            p.SetOption("resources", "energyOffset", offset(3, -5))
            check(moved(box(bar), bar0, 3, -5) and moved(box(pips), pips0, 3, -5), where .. ": the energy offset moves both")
            check(RogueUIDB.features.resources.layout.point[5] == -80, where .. ": the layout keeps its point")
            for _, o in ipairs({ offset(0, 6), offset(-7, 0), offset(12, -30), offset(-4, 25), offset(100, -100) }) do
                p.SetOption("resources", "comboOffset", o)
                local what = where .. ", pips at " .. o.x .. ", " .. o.y
                check(moved(box(bar), bar0, 3, -5), what .. ": the bar stays at " .. show(box(bar)))
                check(moved(box(pips), pips0, 3 + o.x, -5 + o.y), what .. ": the pips move by the offset, at "
                    .. show(box(pips)))
                local frame = box(holder)
                check(within(box(bar), frame) and within(box(pips), frame), what .. ": the frame holds both, "
                    .. show(frame))
                check(near(frame[2], math.min(box(bar)[2], box(pips)[2])) and near(frame[4], math.max(box(bar)[4], box(pips)[4])),
                    what .. ": as tall as both")
                check(near(centre(frame), centre(box(bar))), what .. ": centred on the bar")
                local mover = overlayOf(holder)
                local m = box(mover)
                check(mover.shown and near(m[1], frame[1]) and near(m[2], frame[2]) and near(m[3], frame[3])
                    and near(m[4], frame[4]), what .. ": the mover covers the frame")
            end
            -- A theme switch changes the pips' width; the bar stays.
            for _, other in ipairs(THEMES) do
                ns.ui.Theme.Set(other)
                check(moved(box(bar), bar0, 3, -5), where .. " to " .. other .. ": the bar stays")
            end
            ns.ui.Theme.Set(theme)
            p.SetOption("resources", "comboOffset", offset(0, 0))
            p.SetOption("resources", "energyOffset", offset(0, 0))
            check(moved(box(bar), bar0, 0, 0) and moved(box(pips), pips0, 0, 0), where .. ": back to 0, 0: as at first")
            noErrors(where)
        end)
    end
end

-- Pips on the screen on their own move by their offset over their layout; a drag saves where the frame lands less
-- the offset, and a right click puts it back at the default point plus the offset.
scenario("offsets_screen_drag_keeps_the_offset", function()
    local ns = boot(nil)
    local p = ns.platform
    ns.ui.anchors.SetLocked(false)
    local holder, bar, pips = widgets()
    p.SetOption("resources", "combo", "separate")
    p.SetOption("resources", "comboOffset", offset(5, -3))
    local pp = pips._points[1]
    check(pp[1] == "CENTER" and pp[4] == -163 and pp[5] == -91, "separate pips at their layout plus the offset")
    p.SetOption("resources", "energyOffset", offset(-4, 7))
    local hp = holder._points[1]
    check(hp[1] == "CENTER" and hp[4] == -4 and hp[5] == -73 and holder.height == 32, "energy with health, moved")
    check(pips._points[1][4] == -163 and pips._points[1][5] == -91, "the pips stay")
    p.SetOption("resources", "energyOffset", offset(0, 0))
    local mover = overlayOf(pips)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + 40, 384 + 24 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    local dropped = box(pips)
    pp = pips._points[1]
    check(pp[4] % 8 == 0 and pp[5] % 8 == 0 and math.abs(pp[4] - (-163 + 40)) <= 4 and math.abs(pp[5] - (-91 + 24)) <= 4,
        "the frame follows the cursor on the grid: " .. pp[4] .. ", " .. pp[5])
    local saved = RogueUIDB.features.resources.comboLayout.point
    check(saved[4] == pp[4] - 5 and saved[5] == pp[5] + 3, "the drop is saved less the offset")
    p.SetOption("resources", "comboSize", 14)
    check(moved(box(pips), dropped, 0, 0), "the next settings change leaves it where it was dropped")
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(saved ~= RogueUIDB.features.resources.comboLayout.point, "reset")
    pp = pips._points[1]
    check(pp[4] == -163 and pp[5] == -91, "reset: the default point plus the offset")

    -- The energy's frame with pips moved in it: the drag and the reset keep the bar where the offsets put it.
    p.SetOption("resources", "combo", "with-energy")
    p.SetOption("resources", "comboOffset", offset(0, 8))
    local bar0 = box(bar)
    mover = overlayOf(holder)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 - 64, 384 + 16 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    local dragged = box(bar)
    check(not moved(dragged, bar0, 0, 0), "dragged")
    p.SetOption("resources", "text", false)
    check(moved(box(bar), dragged, 0, 0), "a settings change keeps the dragged bar where it was dropped")
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(moved(box(bar), bar0, 0, 0), "reset: the bar back where it was")
    noErrors("drags with offsets")
end)

-- A layout pinned by a corner, as a hand-edited one may be: pips moved in the energy's frame still leave the bar where
-- it was, sideways too.
scenario("offsets_screen_layout_by_a_corner", function()
    local ns = boot({ version = 2, theme = "blizzard", locked = true, features = { resources = {
        layout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 300, -300 } } } } })
    local holder, bar, pips = widgets()
    check(holder._points[1][1] == "TOPLEFT", "pinned by its top left corner")
    local bar0, pips0 = box(bar), box(pips)
    for _, o in ipairs({ offset(6, 0), offset(-20, 4), offset(0, -9) }) do
        ns.platform.SetOption("resources", "comboOffset", o)
        check(moved(box(bar), bar0, 0, 0), o.x .. ", " .. o.y .. ": the bar stays at " .. show(box(bar)))
        check(moved(box(pips), pips0, o.x, o.y), o.x .. ", " .. o.y .. ": the pips move")
        check(within(box(pips), box(holder)), o.x .. ", " .. o.y .. ": inside the frame")
    end
    noErrors("a corner layout")
end)

-- On the target's plate -------------------------------------------------------------------------------------

for _, kind in ipairs(KINDS) do
    -- Above the plate: the pips' offset moves them off the health bar's top.
    scenario("offsets_above_the_plate_" .. kind.name, function()
        local ns = boot(nil)
        local _, _, pips = widgets()
        local plate = kind.make()
        target("nameplate1", plate)
        ns.platform.SetOption("resources", "combo", "plate-top")
        local at = box(pips)
        ns.platform.SetOption("resources", "comboOffset", offset(-6, 9))
        local pp = pips._points[1]
        check(pp[1] == "BOTTOM" and pp[2] == kind.bar(plate) and pp[3] == "TOP" and pp[4] == -6 and pp[5] == GAP + 9,
            "above the health bar, moved")
        check(moved(box(pips), at, -6, 9), "by the offset")
        target("nameplate2", kind.make({ x = -300 }))
        local hb = box(kind.bar(wow.plates.nameplate2))
        check(near(box(pips)[2], hb[4] + GAP + 9) and near(centre(box(pips)), centre(hb) - 6), "the next target: the same offset")
        noErrors("pips above a " .. kind.name .. " plate")
    end)

    -- Under the cast bar: the pips' offset moves them and, up or down, the energy under them along; the energy's
    -- offset moves the energy alone. A cast moves nothing.
    scenario("offsets_plate_stack_" .. kind.name, function()
        local ns = boot(nil)
        local p = ns.platform
        local holder, bar, pips = widgets()
        local plate = kind.make()
        target("nameplate1", plate)
        p.SetOption("resources", "energy", "plate")
        holder = widgets()
        p.SetOption("resources", "combo", "plate-bottom")
        local cast = kind.cast(plate)
        local pips0, energy0 = box(pips), box(holder)
        check(near(pips0[4], box(cast)[2] - GAP) and near(energy0[4], pips0[2] - GAP), "at 0, 0: the stack as it was")

        p.SetOption("resources", "comboOffset", offset(0, -4))
        check(moved(box(pips), pips0, 0, -4), "the pips 4 lower than under the cast bar")
        check(moved(box(holder), energy0, 0, -4) and near(box(holder)[4], box(pips)[2] - GAP),
            "the energy moved down with them, 2 under them")
        p.SetOption("resources", "comboOffset", offset(0, 6))
        check(moved(box(pips), pips0, 0, 6) and moved(box(holder), energy0, 0, 6), "up: the energy follows up")
        p.SetOption("resources", "comboOffset", offset(5, -4))
        check(moved(box(pips), pips0, 5, -4) and moved(box(holder), energy0, 0, -4), "sideways: the pips alone")
        p.SetOption("resources", "energyOffset", offset(-3, -2))
        check(moved(box(pips), pips0, 5, -4) and moved(box(holder), energy0, -3, -6), "the energy's offset moves it alone")
        local before = { box(pips), box(holder) }
        kind.castBar(plate):Show()
        wow.fire("UNIT_SPELLCAST_START", "nameplate1")
        check(moved(box(pips), before[1], 0, 0) and moved(box(holder), before[2], 0, 0), "a cast moves nothing")
        kind.castBar(plate):Hide()

        -- The next target keeps the offsets.
        target("nameplate2", kind.make({ x = -300 }))
        local cast2 = kind.cast(wow.plates.nameplate2)
        check(near(box(pips)[4], box(cast2)[2] - GAP - 4) and near(centre(box(pips)), centre(box(cast2)) + 5),
            "the next target: the pips' offset")
        check(near(box(holder)[4], box(pips)[2] - GAP - 2) and near(centre(box(holder)), centre(box(cast2)) - 3),
            "the next target: the energy's offset")

        -- The energy alone under the cast bar, with the pips in its frame: the pips move, the bar stays.
        wow.target = "nameplate1"
        wow.fire("PLAYER_TARGET_CHANGED")
        p.SetOption("resources", "energyOffset", offset(0, 0))
        p.SetOption("resources", "comboOffset", offset(0, 0))
        for _, combo in ipairs({ "with-energy", "below-energy" }) do
            p.SetOption("resources", "combo", combo)
            p.SetOption("resources", "comboOffset", offset(0, 0))
            local bar0, pipsIn = box(bar), box(pips)
            check(holder._points[1][2] == cast and near(box(holder)[4], box(cast)[2] - GAP), combo .. ": under the cast bar")
            for _, o in ipairs({ offset(2, 3), offset(-8, -12), offset(0, 20) }) do
                p.SetOption("resources", "comboOffset", o)
                local what = combo .. ", pips at " .. o.x .. ", " .. o.y
                check(moved(box(bar), bar0, 0, 0), what .. ": the bar stays at " .. show(box(bar)))
                check(moved(box(pips), pipsIn, o.x, o.y), what .. ": the pips move by the offset")
                check(within(box(bar), box(holder)) and within(box(pips), box(holder)), what .. ": the frame holds both")
            end
            p.SetOption("resources", "energyOffset", offset(4, -4))
            check(moved(box(bar), bar0, 4, -4), combo .. ": the energy's offset moves the bar")
            p.SetOption("resources", "energyOffset", offset(0, 0))
        end
        noErrors("offsets under the " .. kind.name .. " cast bar")
    end)

    -- A plate whose cast bar is not found: the offsets go on top of the room kept for it.
    scenario("offsets_plate_without_cast_bar_" .. kind.name, function()
        local ns = boot(nil)
        local p = ns.platform
        local holder, _, pips = widgets()
        local plate = kind.make({ castBar = false })
        target("nameplate1", plate)
        p.SetOption("resources", "energy", "plate")
        holder = widgets()
        p.SetOption("resources", "combo", "plate-bottom")
        p.SetOption("resources", "comboOffset", offset(1, -5))
        p.SetOption("resources", "energyOffset", offset(0, -1))
        local hb = box(kind.bar(plate))
        check(near(box(pips)[4], hb[2] - RESERVE - GAP - 5) and near(centre(box(pips)), centre(hb) + 1), "pips moved")
        check(near(box(holder)[4], box(pips)[2] - GAP - 1) and near(centre(box(holder)), centre(hb)), "energy moved")
        noErrors("offsets with no cast bar on a " .. kind.name .. " plate")
    end)
end

-- In combat an offset is saved at once and moves the frames once combat ends.
scenario("offsets_wait_for_combat", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, bar, pips = widgets()
    target("nameplate1", wow.blizzardPlate())
    p.SetOption("resources", "combo", "plate-bottom")
    local at = box(pips)
    wow.combat = true
    p.SetOption("resources", "comboOffset", offset(0, -7))
    check(RogueUIDB.features.resources.comboOffset.y == -7 and moved(box(pips), at, 0, 0), "combat: saved, not moved yet")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(moved(box(pips), at, 0, -7), "after combat: moved")
    noErrors("offsets in combat")
end)

-- The settings window -------------------------------------------------------------------------------------

local function descendants(obj, out)
    out = out or {}
    for _, child in ipairs(obj.children) do
        out[#out + 1] = child
        descendants(child, out)
    end
    return out
end
-- Opens the settings window on the Resources tab, where the offsets are.
local function openResources()
    SlashCmdList.ROGUEUI("")
    for _, o in ipairs(descendants(RogueUISettingsFrame)) do
        if o.objType == "Button" and o.label and o.label.text == "Resources" then o.scripts.OnClick(o, "LeftButton") end
    end
end
-- The row captioned text: its four arrows in order left, right, up, down, its "0" button and its value text.
local function offsetRow(text)
    local label
    for _, o in ipairs(descendants(RogueUISettingsFrame)) do
        if o.objType == "FontString" and o.text == text then label = o end
    end
    check(label, "caption " .. text)
    local arrows, zero, value = {}, nil, nil
    local row = label.parent.objType == "CheckButton" and label.parent.parent or label.parent
    for _, o in ipairs(descendants(row)) do
        if o.objType == "Button" and o.template == "UIPanelButtonTemplate" then zero = o
        elseif o.objType == "Button" then arrows[#arrows + 1] = o
        elseif o.objType == "FontString" and o ~= label then value = o end
    end
    check(#arrows == 4 and zero and zero.text == "0" and value, text .. ": four arrows, a 0 button and the value")
    return arrows, zero, value
end
local function click(button, shift)
    wow.shift = shift == true
    button.scripts.OnClick(button, "LeftButton")
    wow.shift = false
end

-- The arrows move the value a pixel, ten with Shift, within the option's bounds; "0" puts it back; the value shows as
-- "x, y", and the pips follow at once.
scenario("offsets_settings_arrows", function()
    local ns = boot(nil)
    local _, _, pips = widgets()
    target("nameplate1", wow.platerPlate())
    ns.platform.SetOption("resources", "combo", "plate-bottom")
    openResources()
    local arrows, zero, value = offsetRow("Combo points offset")
    local left, right, up, down = arrows[1], arrows[2], arrows[3], arrows[4]
    check(value.text == "0, 0", "the value at first: " .. tostring(value.text))
    local PAGE = "Interface\\Buttons\\UI-SpellbookIcon-"
    check(left:GetNormalTexture().texture == PAGE .. "PrevPage-Up" and left:GetPushedTexture().texture == PAGE .. "PrevPage-Down",
        "left: the game's previous page arrow")
    for _, arrow in ipairs({ right, up, down }) do
        check(arrow:GetNormalTexture().texture == PAGE .. "NextPage-Up" and arrow:GetPushedTexture().texture == PAGE .. "NextPage-Down",
            "the game's next page arrow")
        check(arrow:GetHighlightTexture().texture == "Interface\\Buttons\\UI-Common-MouseHilight", "lit under the mouse")
    end
    check(near(up:GetNormalTexture().rotation, math.pi / 2) and near(down:GetNormalTexture().rotation, -math.pi / 2)
        and near(up:GetPushedTexture().rotation, math.pi / 2) and (right:GetNormalTexture().rotation or 0) == 0,
        "up and down: the arrow turned")

    local db = RogueUIDB.features.resources
    local at = box(pips)
    local function is(x, y, what)
        check(db.comboOffset.x == x and db.comboOffset.y == y, what .. ": saved " .. x .. ", " .. y .. ", got "
            .. db.comboOffset.x .. ", " .. db.comboOffset.y)
        check(value.text == x .. ", " .. y, what .. ": shows " .. tostring(value.text))
        check(moved(box(pips), at, x, y), what .. ": the pips moved there")
    end
    click(down)
    is(0, -1, "down")
    click(down, true)
    is(0, -11, "Shift down")
    click(up)
    is(0, -10, "up")
    click(up, true)
    is(0, 0, "Shift up")
    click(left)
    is(-1, 0, "left")
    click(left, true)
    is(-11, 0, "Shift left")
    click(right, true)
    click(right, true)
    click(right)
    is(10, 0, "right")
    for _ = 1, 12 do click(up, true) end
    is(10, 100, "up to the bound")
    click(up)
    is(10, 100, "no further")
    local before = db.comboOffset
    click(zero)
    is(0, 0, "0")
    check(db.comboOffset ~= before, "a new value table for each change")

    -- The energy has its own row, and the window shows the saved value when it opens again.
    local energyArrows, _, energyValue = offsetRow("Energy cost marks")
    click(energyArrows[2], true)
    check(db.energyOffset.x == 10 and db.energyOffset.y == 0 and energyValue.text == "10, 0", "the energy row")
    ns.platform.SetOption("resources", "energyOffset", offset(-2, 3))
    RogueUISettingsFrame:Hide()
    SlashCmdList.ROGUEUI("")
    check(energyValue.text == "-2, 3", "opened again: the saved value, got " .. tostring(energyValue.text))
    noErrors("arrows")
end)

-- The offsets are saved as plain { x, y } in RogueUIDB, and a /reload puts the frames and the arrows' value back.
for _, kind in ipairs(KINDS) do
    scenario("offsets_survive_reload_" .. kind.name, function()
        boot({ version = 2, theme = "blizzard", locked = true, features = { resources = {
            energy = "plate", combo = "plate-bottom", comboOffset = { x = -2, y = -6 }, energyOffset = { x = 0, y = 3 } } } })
        local holder, _, pips = widgets()
        local plate = kind.make()
        target("nameplate1", plate)
        local cast = box(kind.cast(plate))
        check(near(box(pips)[4], cast[2] - GAP - 6) and near(centre(box(pips)), centre(cast) - 2), kind.name .. ": pips")
        check(near(box(holder)[4], box(pips)[2] - GAP + 3) and near(centre(box(holder)), centre(cast)), kind.name .. ": energy")
        openResources()
        local _, _, value = offsetRow("Combo points offset")
        check(value.text == "-2, -6", kind.name .. ": the arrows show the saved value")
        local saved = RogueUIDB.features.resources.comboOffset
        local keys = 0
        for k, v in pairs(saved) do
            keys = keys + 1
            check((k == "x" or k == "y") and type(v) == "number", "only x and y, as numbers")
        end
        check(keys == 2, "a plain { x, y }")
        noErrors("after a reload with " .. kind.name)
    end)
end
