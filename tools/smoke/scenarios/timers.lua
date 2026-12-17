-- Scenarios for shared/ui/widgets/TimerList.lua and the rows the features put in it: the order of the rows, the gap a
-- hidden row leaves closing, the look in every theme, the aura rows set up only while aura buttons are open to the
-- addon, the list's place on the screen, and Death Mark under the character.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local ROW = 24
local FLAT = "Interface\\Buttons\\WHITE8X8"

local function timers(ns) return ns.ui.TimerList("timers") end
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
local function errorOf(fn)
    local ok, err = pcall(fn)
    return not ok and tostring(err) or nil
end
local function has(text, needle) return text ~= nil and text:find(needle, 1, true) ~= nil end
local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end

-- The y of a frame's top edge below the top of the list, along the chain: every foot and row hangs by its top left
-- from the top left or bottom left of the frame before it. A hidden frame that collapses lends the frames hanging
-- from it its own anchor (Plater's slot stack on this client).
local function topOf(frame, root)
    if frame == root then return 0 end
    local p = assert(frame._points[1], "every frame in the chain hangs by a point")
    assert(p[1] == "TOPLEFT", "hangs by its top left, got " .. tostring(p[1]))
    local rel, relPoint, y = p[2], p[3], p[5] or 0
    if rel ~= root and rel.collapses and not rel.shown then
        local own = rel._points[1]
        rel, relPoint, y = own[2], own[3], own[5] or 0
    end
    local top = topOf(rel, root)
    if relPoint == "BOTTOMLEFT" then top = top - rel.height end
    return top + y
end
-- What the list shows, top down: "key@top" for every row on screen.
local function stack(ns)
    local list = timers(ns)
    local shown = {}
    for _, row in ipairs(list.rows) do
        if row.frame and row.frame.shown then shown[#shown + 1] = { key = row.key, top = topOf(row.frame, list.root) } end
    end
    table.sort(shown, function(a, b) return a.top > b.top end)
    local parts = {}
    for _, s in ipairs(shown) do parts[#parts + 1] = s.key .. "@" .. s.top end
    return table.concat(parts, ",")
end
-- Rows on screen without a gap: the n-th at -(n-1) rows.
local function packed(ns, keys)
    local want = {}
    for i, key in ipairs(keys) do want[i] = key .. "@" .. -(i - 1) * ROW end
    return stack(ns) == table.concat(want, ","), stack(ns)
end

-- Order -------------------------------------------------------------------------------------------------------
scenario("timers_rows_stack_in_order_without_gaps", function()
    local ns = boot(nil)
    -- The client's display from here: a button shows only while its aura is up.
    wow.showAura("player", 1784, nil)
    check(stack(ns) == "", "no aura, no row: " .. stack(ns))
    local function expect(keys, what)
        local ok, got = packed(ns, keys)
        check(ok, what .. ": " .. got)
    end
    wow.showAura("player", 13750, "HELPFUL")
    expect({ "adrenalineRush" }, "Adrenaline Rush alone, at the top")
    wow.showAura("player", 6774, "HELPFUL")
    expect({ "sliceAndDice", "adrenalineRush" }, "Slice and Dice above it")
    wow.showAura("target", 11275, "HARMFUL")
    wow.showAura("target", 11198, "HARMFUL")
    expect({ "sliceAndDice", "rupture", "exposeArmor", "adrenalineRush" }, "the debuffs between")
    wow.showAura("player", 13877, "HELPFUL")
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [6770] = true } }
    cast(6770)
    wow.showAura("target", 6770, "HARMFUL")
    -- The client's row for the target's Sap stands in for the slot's own, at the top: Sap leads the list.
    expect({ "sapTarget", "sliceAndDice", "rupture", "exposeArmor", "adrenalineRush", "bladeFlurry" }, "Sap first")
    wow.showAura("player", 6774, nil)
    wow.showAura("target", 11198, nil)
    expect({ "sapTarget", "rupture", "adrenalineRush", "bladeFlurry" }, "fallen off: the rest close the gaps")
    wow.showAura("player", 1784, "HELPFUL")
    wow.showAura("target", 8647, "HELPFUL")
    expect({ "sapTarget", "rupture", "adrenalineRush", "bladeFlurry" }, "an untracked aura, or a buff on the target: nothing")
    -- In combat the client keeps showing and hiding; Lua touches no aura button.
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.showAura("target", 11290, "HARMFUL")
    wow.showAura("target", 11275, nil)
    wow.showAura("player", 13750, nil)
    expect({ "sapTarget", "garrote", "bladeFlurry" }, "in combat")
    wow.units.target = { guid = "Creature-2", name = "Маг" }
    wow.showAura("target", 6770, nil)
    wow.fire("PLAYER_TARGET_CHANGED")
    expect({ "sap1", "garrote", "bladeFlurry" }, "another target: the first Sap's own row, in combat too")
    cast(2070)
    wow.showAura("target", 2070, "HARMFUL")
    expect({ "sap1", "sapTarget", "garrote", "bladeFlurry" }, "a second Sap in combat: the client's row for it")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    ns.platform.SetOption("trackers", "garrote", false)
    expect({ "sap1", "sapTarget", "bladeFlurry" }, "Garrote turned off while up: out of the list")
    noErrors("with rows coming and going")
end)

scenario("timers_row_added_later_takes_its_place", function()
    local ns = boot(nil)
    local list = timers(ns)
    wow.showAura("player", 6774, "HELPFUL")
    wow.showAura("target", 11275, "HARMFUL")
    -- Between Slice and Dice and Rupture, added after both were linked.
    local row = list:AuraRow("smokeBetween", { order = 15, unit = "player", filter = "HELPFUL|PLAYER",
        spellIDs = { 2983 }, kind = "bladeFlurry" })
    row:SetEnabled(true)
    wow.showAura("player", 2983, "HELPFUL")
    local ok, got = packed(ns, { "sliceAndDice", "smokeBetween", "rupture" })
    check(ok, "the new row between them: " .. got)
    check(list.byKey.rupture.foot._points[1][2] == row.frame, "Rupture hangs from it now")
    check(list:AuraRow("smokeBetween", {}) == row, "the same key, the same row")
    check(has(errorOf(function() list:Row("smokeBetween", { order = 1, kind = "sap" }) end), 'row "smokeBetween" is no Lua row'),
        "a key is one kind of row")
    noErrors("adding a row later")
end)

-- What the client gets -------------------------------------------------------------------------------------------
scenario("timers_aura_rows_hand_their_parts_to_the_client", function()
    local ns = boot(nil)
    for _, row in ipairs(timers(ns).rows) do
        local b = row.frame
        if row.rowKind == "aura" then
            check(b.parts.icon == b.icon and b.parts.name == b.name and b.parts.text == b.time and b.parts.bar == b.bar,
                row.key .. ": icon, spell name, countdown and bar filled by the client")
            local formatter = b.textOptions and b.textOptions.textFormatter
            check(formatter and #formatter.breakpoints == 3 and formatter.breakpoints[1].format == "%.1f"
                and formatter.breakpoints[2].threshold == 5 and formatter.breakpoints[3].format == "%d:%02d",
                row.key .. ": tenths under 5 s, seconds, then m:ss")
            check(b.collapses and lastCall(b, "SetMouseClickEnabled")[2] == false
                and lastCall(b, "SetMouseMotionEnabled")[2] == false, row.key .. ": collapses, lets the mouse through")
            check(b.width == 210 and b.height == ROW and b._points[1][2] == row.foot, row.key .. ": hangs from its foot")
        end
    end
    noErrors("checking the parts")
end)

scenario("timers_lua_row_counts_down", function()
    local ns = boot(nil)
    local row = timers(ns):Row("smokeClock", { order = 99, kind = "sap", icon = 136175 })
    row:SetTimer("Тест", wow.now + 125, 125)
    check(not row.shown, "disabled: hidden even with a timer")
    row:SetEnabled(true)
    check(row.shown and row.time.text == "2:05" and row.bar.max == 125 and row.bar.value == 125, "m:ss over a minute")
    wow.advance(65.5)
    check(row.time.text == "59" and math.abs(row.bar.value - 59.5) < 0.06, "whole seconds: " .. row.time.text)
    wow.advance(55)
    check(row.time.text == "4.5", "tenths under 5 s: " .. row.time.text)
    wow.advance(5)
    check(row.time.text == "0.0" and row.bar.value == 0, "never below zero")
    row:Clear()
    check(not row.shown, "cleared: hidden")
    row:SetEnabled(false)
    row:SetEnabled(true)
    check(not row.shown, "no timer: stays hidden")
    noErrors("counting down")
end)

scenario("timers_refuse_unknown_names", function()
    local ns = boot(nil)
    local ui = ns.ui
    local err = errorOf(function()
        local list = ui.TimerList("cooldowns")
        return list
    end)
    check(has(err, "TimerList: unknown list cooldowns; the lists are timers") and has(err, "scenarios/timers.lua:"),
        "an unknown list errors at the caller: " .. tostring(err))
    err = errorOf(function()
        local row = timers(ns):AuraRow("smokeKind", { order = 1, unit = "player", filter = "HELPFUL",
            spellIDs = { 1 }, kind = "ready" })
        return row
    end)
    check(has(err, 'TimerList:AuraRow: unknown kind "ready"') and has(err, "scenarios/timers.lua:"),
        "an unknown kind errors at the caller: " .. tostring(err))
    check(not timers(ns).byKey.smokeKind, "and adds no row")
    err = errorOf(function() timers(ns):Row("smokeKind", { order = 1 }) end)
    check(has(err, "TimerList:Row: unknown kind nil"), "a Lua row needs a kind: " .. tostring(err))
    noErrors("refusing names")
end)

-- Themes -------------------------------------------------------------------------------------------------------
-- Every row's bar color, by kind; the row of each.
local function rowsByKind(ns)
    local rows = {}
    for _, row in ipairs(timers(ns).rows) do rows[row.kind] = rows[row.kind] or row.frame end
    return rows
end
local function rgb(frame)
    local c = lastCall(frame, "SetStatusBarColor")
    return c and table.concat({ c[2], c[3], c[4] }, ",")
end
-- The extras a theme shows on a row: shown textures on the row or its bar that are none of its parts.
local function extras(row)
    local n = 0
    for _, parent in ipairs({ row, row.bar }) do
        for _, child in ipairs(parent.children) do
            if child.objType == "Texture" and child.shown and child ~= row.icon and child ~= row.back
                and child ~= row.bar.fill then
                n = n + 1
            end
        end
    end
    return n
end

for _, theme in ipairs({ "blizzard", "minimal", "tech" }) do
    scenario("timers_look_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local rows = rowsByKind(ns)
        -- Three hues: buffs on you, your debuffs on the target, Sap.
        local groups = { sliceAndDice = "buff", adrenalineRush = "buff", bladeFlurry = "buff",
            rupture = "debuff", garrote = "debuff", exposeArmor = "debuff", sap = "sap" }
        local colorOf, groupOf = {}, {}
        for kind, row in pairs(rows) do
            check(ns.ui.Theme.Applied(row) == theme, kind .. " row wears " .. theme)
            local color, group = rgb(row.bar), groups[kind]
            check(color and group, kind .. " has a color and a group in " .. theme)
            check(colorOf[group] == nil or colorOf[group] == color, kind .. " shares its group's color in " .. theme)
            check(groupOf[color] == nil or groupOf[color] == group, kind .. " differs from the other groups in " .. theme)
            colorOf[group], groupOf[color] = color, group
        end
        local snd = rows.sliceAndDice
        local texture = lastCall(snd.bar, "SetStatusBarTexture")[2]
        if theme == "blizzard" then
            check(texture == "UI-HUD-CoolDownManager-Bar" and snd.back.texture == "atlas:UI-HUD-CoolDownManager-Bar-BG",
                "the client's tracked-bar art")
            check(snd.name.fontObject == "NumberFontNormalSmall" and extras(snd) == 1, "number fonts, the icon frame")
            check(snd.icon.width == 22 and snd.bar.height == 16, "a 16px bar beside a 22px icon")
        elseif theme == "minimal" then
            check(texture == FLAT and snd.bar.height == 3 and extras(snd) == 0, "a thin flat bar, no frame")
            check(snd.name.font[2] == 11 and snd.name._points[1][1] == "BOTTOMLEFT", "the text above the bar")
        else
            check(texture == FLAT and snd.bar.height == 20 and extras(snd) == 2, "a flat bar in two cyan outlines")
            check(snd.time.font[1] == "Fonts\\ARIALN.TTF" and lastCall(snd.icon, "SetTexCoord")[2] == 0.1, "Arial Narrow")
        end
        noErrors("in " .. theme)
    end)
end

scenario("timers_theme_switch_waits_for_aura_rows", function()
    local ns = boot(nil)
    local rows = rowsByKind(ns)
    local aura, lua = rows.rupture, timers(ns).byKey.sap1
    wow.restrict("PvPMatch", true)
    ns.ui.Theme.Set("tech")
    noErrors("switching themes in a PvP match")
    check(ns.ui.Theme.Applied(lua) == "tech" and lastCall(lua.bar, "SetStatusBarTexture")[2] == FLAT, "Lua rows at once")
    check(ns.ui.Theme.Applied(aura) == nil and lastCall(aura.bar, "SetStatusBarTexture")[2] ~= FLAT, "aura rows wait")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(ns.ui.Theme.Applied(aura) == "tech" and lastCall(aura.bar, "SetStatusBarTexture")[2] == FLAT, "match over: tech")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    ns.ui.Theme.Set("minimal")
    check(ns.ui.Theme.Applied(aura) == nil and ns.ui.Theme.Applied(lua) == "minimal", "in combat too")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(ns.ui.Theme.Applied(aura) == "minimal" and aura.bar.height == 3, "after combat: minimal")
    noErrors("after the switches")
end)

-- An aura button denies the addon access while auras are secret, and the denial travels down its anchor family: in
-- the game a Sap row hanging below the client's row for the target turned forbidden in combat ("calling 'SetValue' on
-- bad self"), kept its stale timer and showed the target's Sap a second time. The Lua rows lead the list instead, so
-- they and their feet never hang from an aura button, whatever their order, and they count down, change and hide in
-- combat and in a match. A feature's own Lua row with a large order still goes above every aura row.
scenario("timers_lua_rows_never_hang_from_aura_buttons", function()
    local ns = boot(nil)
    local list = timers(ns)
    local late = list:Row("smokeLate", { order = 99, kind = "sap", icon = 136175 })
    late:SetEnabled(true)
    local function clean(what)
        for _, row in ipairs(list.rows) do
            if row.rowKind == "Lua" then
                check(not wow.denied(row) and not wow.denied(row.foot), what .. ": " .. row.key .. " open to the addon")
            end
        end
    end
    local keys = {}
    for _, row in ipairs(list.rows) do keys[#keys + 1] = row.key end
    check(table.concat(keys, ","):find("^sap1,sap2,smokeLate,sapTarget,"), "every Lua row first: " .. table.concat(keys, ","))
    wow.showAura("player", 6774, "HELPFUL")
    wow.showAura("target", 11275, "HARMFUL")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    clean("in combat")
    late:SetTimer("Late", wow.now + 8, 10)
    wow.units.target = { guid = "Creature-1", name = "Стражник" }
    cast(6770)
    wow.units.target = { guid = "Creature-2", name = "Маг" }
    wow.fire("PLAYER_TARGET_CHANGED")
    local ok, got = packed(ns, { "sap1", "smokeLate", "sliceAndDice", "rupture" })
    check(ok, "the Lua rows at the top in combat, the aura rows below: " .. got)
    wow.advance(2)
    check(late.time.text == "6" and list.byKey.sap1.time.text == "23", "they count down in combat: " .. late.time.text)
    ns.ui.Theme.Set("minimal")
    check(ns.ui.Theme.Applied(late) == "minimal", "and restyle in combat")
    late:Clear()
    ok, got = packed(ns, { "sap1", "sliceAndDice", "rupture" })
    check(ok, "a Lua row hides in combat, the rows below close the gap: " .. got)
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.restrict("PvPMatch", true)
    clean("in a match")
    late:SetTimer("Late", wow.now + 3, 10)
    ok, got = packed(ns, { "sap1", "smokeLate", "sliceAndDice", "rupture" })
    check(ok, "and in a match: " .. got)
    noErrors("in a match")
end)

-- Aura rows waiting -----------------------------------------------------------------------------------------------
scenario("timers_reload_in_combat", function()
    wow.combat = true
    local ns = boot(nil)
    wow.combat = false
    wow.restrict("Encounter", true)
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("starting inside an encounter")
    local list = timers(ns)
    check(list.byKey.rupture and next(list.containers.target.slots) == nil, "aura rows listed, their slots wait")
    check(list.byKey.sap1.foot._points[1][2] == list.content and list.byKey.sap2.foot._points[1][2] == list.byKey.sap1,
        "Sap's rows hang from the top meanwhile")
    wow.units.target = { guid = "Creature-1", name = "Стражник" }
    cast(6770)
    check(list.byKey.sap1.shown and topOf(list.byKey.sap1, list.root) == 0,
        "a Sap shows at the top: no client row for the target yet")
    wow.restrict("Encounter", false)
    wow.advance(0.05)
    noErrors("after the encounter")
    check(list.byKey.sap1.foot._points[1][2] == list.content and list.byKey.sapTarget.foot._points[1][2] == list.byKey.sap2
        and list.byKey.sliceAndDice.foot._points[1][2] == list.byKey.sapFocus.frame,
        "the aura rows hang below the Sap slots now, the slots still from the top")
    wow.showAura("player", 1784, nil)
    wow.showAura("target", 6770, "HARMFUL")
    local ok, got = packed(ns, { "sapTarget" })
    check(ok, "the client's row for the target's Sap now, in place of its slot's: " .. got)
    wow.units.target = nil
    wow.showAura("target", 6770, nil)
    wow.fire("PLAYER_TARGET_CHANGED")
    ok, got = packed(ns, { "sap1" })
    check(ok, "no aura up: Sap at the top still: " .. got)
    wow.showAura("player", 6774, "HELPFUL")
    ok, got = packed(ns, { "sap1", "sliceAndDice" })
    check(ok, "Slice and Dice below it: " .. got)
end)

-- Place --------------------------------------------------------------------------------------------------------
scenario("timers_list_place", function()
    local ns = boot(nil)
    local root = h.screenFrame("Timers")
    check(root == timers(ns).root and root.parent == UIParent, "one list on the screen, titled Timers")
    local p = root._points[1]
    check(p[1] == "TOP" and p[3] == "CENTER" and p[4] == 0 and p[5] == -128, "centred across the screen, under the energy")
    check(root.width == 210 and root.height == 10 * ROW, "as big as its rows")
    ns.ui.anchors.SetLocked(false)
    local overlay = h.overlayOf(root)
    check(overlay.shown, "unlocked: the overlay")
    -- The mover drags the list's centre along the cursor on the screen grid and saves it as a point from UIParent's centre.
    wow.cursor = { 700, 300 }
    overlay.scripts.OnDragStart(overlay)
    wow.cursor = { 740, 260 }
    wow.advance(0.05)
    overlay.scripts.OnDragStop(overlay)
    local saved = RogueUIDB.lists.timers.point
    check(saved[1] == "CENTER" and saved[2] == "UIParent" and saved[3] == "CENTER" and saved[4] % 8 == 0
        and saved[5] % 8 == 0, "the drop saved on the grid")
    check(root._points[1][4] == saved[4] and root._points[1][5] == saved[5], "the list stands where it was dropped")
    noErrors("moving the list")
end)

scenario("timers_list_place_saved", function()
    boot({ version = 1, theme = "blizzard", locked = true, features = {},
        lists = { timers = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 40, -300 } } } })
    local p = h.screenFrame("Timers")._points[1]
    check(p[1] == "TOPLEFT" and p[4] == 40 and p[5] == -300, "placed where it was left")
end)

-- Death Mark -----------------------------------------------------------------------------------------------------
local function deathMarkIcon()
    for _, f in ipairs(wow.all()) do
        local slot = f.objType == "AuraContainer" and f.slots.RogueUI
        local ids = slot and slot.candidate and slot.candidate.includeSpellIDs
        if ids and ids[1316709] then return f.parent end
    end
end

scenario("death_mark_under_the_character", function()
    -- Saved before: the old Death Mark place at the top of the screen.
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = {
        trackers = { deathMarkLayout = { point = { "TOP", "UIParent", "TOP", 0, -120 } } } } })
    local frame = h.screenFrame("Death Mark")
    local p = frame._points[1]
    check(p[1] == "CENTER" and p[3] == "CENTER" and p[4] == -168 and p[5] == -160, "left of the timer list, the old place dropped")
    check(frame.width == 56 and frame.height == 56, "56px")
    local list = timers(ns).root._points[1]
    check(list[1] == "TOP" and list[4] - 105 > p[4] + 28, "the timer list starts right of it")
    local icon = deathMarkIcon()
    check(icon and icon.size == "big" and icon.parent == frame.content, "one big icon")
    wow.showAura("target", 1784, nil)
    check(not icon.buttons[1].shown, "hidden while Death Mark is down")
    wow.showAura("target", 1316709, "HARMFUL")
    check(icon.buttons[1].shown, "shown while it is up")
    wow.showAura("target", 1316709, nil)
    check(not icon.buttons[1].shown, "and gone when it falls off")
    ns.ui.anchors.SetLocked(false)
    local overlay = h.overlayOf(frame)
    check(overlay.shown and overlay.title.text == "Death Mark", "movable in unlock mode")
    wow.cursor = { 700, 300 }
    overlay.scripts.OnDragStart(overlay)
    wow.cursor = { 732, 276 }
    wow.advance(0.05)
    overlay.scripts.OnDragStop(overlay)
    local saved = RogueUIDB.features.trackers.markLayout.point
    check(saved[1] == "CENTER" and saved[4] == -136 and saved[5] == -184, "the drop saved in markLayout: "
        .. tostring(saved[4]) .. "," .. tostring(saved[5]))
    noErrors("with Death Mark")
end)

-- Row height -----------------------------------------------------------------------------------------------------
-- Whether frame hangs inside top.
local function inside(frame, top)
    while frame do
        if frame == top then return true end
        frame = frame.parent
    end
    return false
end
local function near(a, b) return math.abs(a - b) < 1e-9 end
local function scaleOf(list) return lastCall(list.content, "SetScale")[2] end

-- The list's row height scales every row, the trackers' and Sap's alike, through the list's content; the list on the
-- screen takes the scaled size, so its mover covers the rows. The height survives theme switches, and a change while
-- auras are secret waits for the gate: the scale reaches the client's buttons.
scenario("timers_row_height_scales_every_row", function()
    local ns = boot(nil)
    local list = timers(ns)
    local low, high, step = list:RowHeights()
    check(list:RowHeight() == 22 and scaleOf(list) == 1 and low == 16 and high == 44 and step == 2,
        "22 px by default, 16 to 44 by 2")
    for _, row in ipairs(list.rows) do check(inside(row.frame, list.content), row.key .. " in the list's content") end
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [6770] = true } }
    cast(6770)
    list:SetRowHeight(33)
    local scale = 34 / 22
    check(list:RowHeight() == 34 and RogueUIDB.rowHeights.timers == 34, "on the step, saved")
    check(near(scaleOf(list), scale), "the rows scale: icon, text and bar together")
    check(near(list.root.width, 210 * scale) and near(list.root.height, 10 * ROW * scale) and list.content.height == 10 * ROW,
        "the list on the screen as big as its scaled rows")
    check(h.overlayOf(list.root)._points[1][1] == "ALL", "the mover covers the list")
    list:SetRowHeight(100)
    check(list:RowHeight() == 44, "kept under the highest")
    list:SetRowHeight(3)
    check(list:RowHeight() == 16, "kept over the lowest")
    list:SetRowHeight(30)
    scale = 30 / 22
    for _, theme in ipairs({ "tech", "minimal", "blizzard" }) do
        ns.ui.Theme.Set(theme)
        check(near(scaleOf(list), scale) and near(list.root.width, 210 * scale), theme .. ": the height stays")
        for _, row in ipairs(list.rows) do
            check(inside(row.frame, list.content) and ns.ui.Theme.Applied(row.frame) == theme,
                theme .. ": " .. row.key .. " restyled in the scaled content")
        end
    end
    wow.restrict("PvPMatch", true)
    list:SetRowHeight(40)
    check(RogueUIDB.rowHeights.timers == 40 and near(scaleOf(list), scale), "in a match: saved now, applied later")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(near(scaleOf(list), 40 / 22) and near(list.root.width, 210 * 40 / 22), "match over: applied")
    noErrors("changing the row height")
end)

scenario("timers_row_height_after_reload", function()
    local ns = boot({ version = 2, theme = "tech", locked = true, features = {}, rowHeights = { timers = 30 } })
    local list = timers(ns)
    check(list:RowHeight() == 30 and near(scaleOf(list), 30 / 22) and near(list.root.width, 210 * 30 / 22),
        "the saved height at once")
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [6770] = true } }
    cast(6770)
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    local sap = list.byKey.sap1
    check(sap.shown and inside(sap, list.content) and sap.height == ROW, "a Sap row at that height too")
    noErrors("after a reload")
end)

-- The trackers' old icon size option becomes the list's row height at the same share of its default, on the step.
scenario("timers_row_height_from_the_old_icon_size", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { trackers = { size = 40 } } })
    check(timers(ns):RowHeight() == 28 and RogueUIDB.rowHeights.timers == 22 * 40 / 32, "40 px icons: 27.5, so 28")
    check(RogueUIDB.version >= 2 and RogueUIDB.features.trackers.size == nil, "the old key is gone")
    noErrors("migrating the icon size")
end)

scenario("timers_row_height_from_the_old_default", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { trackers = { size = 32 } } })
    check(timers(ns):RowHeight() == 22 and scaleOf(timers(ns)) == 1, "the old default: the default height")
end)

-- Colors -----------------------------------------------------------------------------------------------------------
-- A timer's own bar color: the TimerBar skin of every theme paints it in place of its kind's, a theme switch keeps it,
-- nil brings the theme's back. Aura rows take it once their buttons are open to the addon.
-- The color a row's bar wears now, as "r,g,b".
local function barColor(row) return rgb(row.bar) end

scenario("timers_row_color_in_every_theme", function()
    local ns = boot(nil)
    local p, Theme = ns.platform, ns.ui.Theme
    local rupture, garrote = timers(ns).byKey.rupture.frame, timers(ns).byKey.garrote.frame
    local sapRows = { timers(ns).byKey.sap1, timers(ns).byKey.sap2, timers(ns).byKey.sapTarget.frame,
        timers(ns).byKey.sapFocus.frame }
    local function theme(kind) local c = Theme.Color(kind); return table.concat(c, ",") end
    check(barColor(rupture) == theme("rupture"), "the theme's color at first")
    p.SetOption("trackers", "ruptureColor", { 1, 0.5, 0 })
    p.SetOption("sap", "color", { 0, 1, 0 })
    for _, name in ipairs({ "blizzard", "tech", "minimal" }) do
        Theme.Set(name)
        check(barColor(rupture) == "1,0.5,0", name .. ": Rupture wears its own color, got " .. tostring(barColor(rupture)))
        check(barColor(garrote) == theme("garrote"), name .. ": Garrote the theme's")
        for _, row in ipairs(sapRows) do check(barColor(row) == "0,1,0", name .. ": every Sap row its own") end
    end
    Theme.Set("tech")
    check(lastCall(rupture.bar, "SetStatusBarColor")[5] == 0.8, "tech keeps its own alpha over the player's color")
    p.SetOption("trackers", "ruptureColor", nil)
    check(barColor(rupture) == theme("rupture") and Theme.Color("rupture")[1] ~= nil, "nil: the theme's color again")
    Theme.Set("blizzard")
    check(barColor(rupture) == theme("rupture"), "and it follows the theme")
    noErrors("painting rows")
end)

scenario("timers_row_color_waits_for_aura_frames", function()
    local ns = boot(nil)
    local p = ns.platform
    local rupture, sap1 = timers(ns).byKey.rupture.frame, timers(ns).byKey.sap1
    wow.restrict("PvPMatch", true)
    p.SetOption("trackers", "ruptureColor", { 0.25, 0.5, 0.75 })
    p.SetOption("sap", "color", { 0.5, 0.5, 0.5 })
    noErrors("painting in a match")
    check(barColor(sap1) == "0.5,0.5,0.5", "a Lua row at once")
    check(barColor(rupture) ~= "0.25,0.5,0.75", "the aura row waits")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(barColor(rupture) == "0.25,0.5,0.75", "match over: painted")
    noErrors("after the match")
end)

-- Saved colors come back with the rows; a saved value that is no color gives the theme's.
scenario("timers_row_color_saved", function()
    local ns = boot({ version = 4, theme = "minimal", locked = true, features = {
        trackers = { garroteColor = { 0.1, 0.2, 0.3 }, ruptureColor = { 2, 0, 0 } }, sap = { color = "red" } } })
    local list = timers(ns)
    check(barColor(list.byKey.garrote.frame) == "0.1,0.2,0.3", "Garrote's color from the saved settings")
    check(RogueUIDB.features.trackers.ruptureColor == nil and RogueUIDB.features.sap.color == nil,
        "no color: back to the theme's")
    local minimal = table.concat(ns.ui.Theme.Color("rupture"), ",")
    check(barColor(list.byKey.rupture.frame) == minimal and barColor(list.byKey.sap1) == table.concat(ns.ui.Theme.Color("sap"), ","),
        "and painted so")
    local ok, err = pcall(ns.platform.SetOption, "trackers", "garroteColor", { 1, 1 })
    check(not ok and tostring(err):find("a color is { r, g, b }", 1, true), "SetOption refuses a broken color")
    ok, err = pcall(function() list.byKey.sap1:SetColor({ 0, 0, 5 }) end)
    check(not ok and tostring(err):find("LuaRow:SetColor: a color", 1, true), "so does the row: " .. tostring(err))
    noErrors("saved colors")
end)
