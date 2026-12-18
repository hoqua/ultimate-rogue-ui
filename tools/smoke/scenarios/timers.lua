-- Scenarios for shared/ui/widgets/TimerList.lua and the rows the features put in it: the order of the rows, the gap a
-- hidden row leaves closing, the look in every theme, the aura rows set up only while aura buttons are open to the
-- addon, the list's place on the screen, and Death Mark as one of its rows.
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
    -- The slot hides behind the client's row on the next tick, once the row shows the aura.
    wow.advance(0.1)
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
            check(b.width == 120 and b.height == ROW and b._points[1][2] == row.foot, row.key .. ": hangs from its foot")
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
        local groups = { sliceAndDice = "buff", adrenalineRush = "buff", bladeFlurry = "buff", ghostlyStrike = "buff",
            rupture = "debuff", garrote = "debuff", exposeArmor = "debuff", deathMark = "debuff", sap = "sap" }
        for kind in pairs(groups) do check(rows[kind], kind .. " has a row in " .. theme) end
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
    check(list.byKey.sap1.foot._points[1][2] == list.root and list.byKey.sap2.foot._points[1][2] == list.byKey.sap1,
        "Sap's rows hang from the top meanwhile")
    wow.units.target = { guid = "Creature-1", name = "Стражник" }
    cast(6770)
    check(list.byKey.sap1.shown and topOf(list.byKey.sap1, list.root) == 0,
        "a Sap shows at the top: no client row for the target yet")
    wow.restrict("Encounter", false)
    wow.advance(0.05)
    noErrors("after the encounter")
    check(list.byKey.sap1.foot._points[1][2] == list.root and list.byKey.sapTarget.foot._points[1][2] == list.byKey.sap2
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
-- left, bottom, right, top of a frame in UIParent units.
local function box(frame)
    local l, b, w, hgt = wow.rect(frame)
    assert(l, "a frame placed on the screen")
    return { l, b, l + w, b + hgt }
end

-- The list stands in the column under the resources, as wide as the column, with no mover of its own: the column's
-- drags it.
scenario("timers_list_in_the_column", function()
    local ns = boot(nil)
    local root, column = timers(ns).root, h.column()
    check(h.screenFrame("Timers") == nil and ns.ui.anchors.Column.Parts().timers == root and root.parent == column,
        "the list in the column, no mover of its own")
    check(root.width == 120 and root.height == ROW, "as wide as the column, room for one row")
    local list, resources = box(root), box(ns.ui.anchors.Column.Parts().resources)
    check(math.abs((list[1] + list[3]) / 2 - 683) < 0.01 and math.abs(list[4] - (resources[2] - 8)) < 0.01,
        "centred across the screen, 8 px under the resources")
    for _, row in ipairs(timers(ns).rows) do
        check(row.frame.width == 120, row.key .. ": as wide as the column")
    end
    noErrors("the list in the column")
end)

-- A wider column widens every row; the aura rows wait until their buttons are open to the addon.
scenario("timers_rows_follow_the_column_width", function()
    local ns = boot(nil)
    local list, Column = timers(ns), ns.ui.anchors.Column
    Column.SetWidth(200)
    check(list.root.width == 200 and list.byKey.rupture.frame.width == 200 and list.byKey.sap1.width == 200,
        "every row 200 wide")
    wow.restrict("PvPMatch", true)
    Column.SetWidth(160)
    check(RogueUIDB.columnWidth == 160 and list.byKey.rupture.frame.width == 200, "in a match: saved now, applied later")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(list.byKey.rupture.frame.width == 160 and list.root.width == 160, "match over: applied")
    noErrors("widening the rows")
end)

-- Death Mark -----------------------------------------------------------------------------------------------------
-- Death Mark is a row of the timer list like Rupture: after the other debuffs on the target, in the debuff hue, shown
-- only while it is up. An old place of its own is dropped, and nothing of it stands beside the list.
scenario("death_mark_is_a_timer_row", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = {
        trackers = { deathMarkLayout = { point = { "TOP", "UIParent", "TOP", 0, -120 } } } } })
    local list = timers(ns)
    local keys = {}
    for _, row in ipairs(list.rows) do keys[#keys + 1] = row.key end
    keys = table.concat(keys, ",")
    check(keys:find("exposeArmor,deathMark,adrenalineRush", 1, true), "after the debuffs, before the buffs: " .. keys)
    local row = list.byKey.deathMark
    check(row.rowKind == "aura" and row.container == list.containers.target and row.frame.parent == row.container,
        "an aura row on the target")
    check(rgb(row.frame.bar) == rgb(list.byKey.rupture.frame.bar), "the debuff hue, as Rupture")
    check(h.screenFrame("Death Mark") == nil and ns.ui.anchors.Column.Parts().deathMark == nil,
        "no mover and no slot of its own")
    check(RogueUIDB.features.trackers.deathMarkLayout == nil and RogueUIDB.features.trackers.markLayout == nil,
        "the old places dropped")
    local button = list.containers.target.slots.deathMark.button
    wow.showAura("target", 1784, nil)
    check(not button.shown, "hidden while Death Mark is down")
    wow.showAura("target", 1316709, "HARMFUL")
    check(button.shown, "shown while it is up")
    wow.showAura("target", 1316709, nil)
    check(not button.shown, "and gone when it falls off")
    noErrors("with Death Mark")
end)

-- Ghostly Strike is a buff timer: the last row, on the player, in the buff hue, shown while either of its buffs is up,
-- with its own sound for both and its own toggle.
scenario("ghostly_strike_is_a_buff_timer", function()
    local ns = boot(nil)
    local list, p = timers(ns), ns.platform
    check(list.rows[#list.rows].key == "ghostlyStrike", "after Blade Flurry, last in the list")
    local row = list.byKey.ghostlyStrike
    check(row.rowKind == "aura" and row.container == list.containers.player, "an aura row on the player")
    check(rgb(row.frame.bar) == rgb(list.byKey.sliceAndDice.frame.bar), "the buff hue, as Slice and Dice")
    local button = list.containers.player.slots.ghostlyStrike.button
    for _, id in ipairs({ 14278, 1329326 }) do
        wow.showAura("player", id, "HELPFUL")
        check(button.shown, id .. " up: shown")
        wow.showAura("player", id, nil)
        check(not button.shown, id .. " gone: hidden")
    end
    local function ringing()
        local ids = {}
        for _, s in pairs(wow.auraSounds) do
            if s.sound.unitToken == "player" and (s.sound.spellID == 14278 or s.sound.spellID == 1329326) then
                ids[#ids + 1] = s.sound.soundFileID
            end
        end
        return ids
    end
    check(#ringing() == 2 and ringing()[1] == 567458, "both buffs ring the list's alarm3")
    p.SetOption("trackers", "ghostlyStrikeSound", "bell")
    check(#ringing() == 2 and ringing()[1] == 566558 and ringing()[2] == 566558, "its own sound: bell")
    p.SetOption("trackers", "ghostlyStrike", false)
    check(not row.enabled and #ringing() == 0, "off: no row, no sound")
    noErrors("with Ghostly Strike")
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

-- Countdown colors -------------------------------------------------------------------------------------------------
-- Every countdown turns to the theme's warn tone in its last 5 seconds and to its bad tone in its last 2. The client
-- draws its own countdowns through one color curve keyed on the seconds left, whose colors follow the theme; Lua rows
-- color their time from Lua alike.
local TONES = {
    blizzard = { normal = "1,1,1", warn = "1,0.82,0", bad = "1,0.1,0.1" },
    tech = { normal = "0.85,1,1", warn = "1,0.78,0.1", bad = "1,0.25,0.35" },
}
local function colorOf(c) return ("%g,%g,%g"):format(c.r, c.g, c.b) end
local function curveSays(curve, left) return colorOf(curve:Evaluate(left)) end
local function textColor(fontString)
    local call = lastCall(fontString, "SetTextColor")
    return call and ("%g,%g,%g"):format(call[2], call[3], call[4])
end
-- Every client countdown of the list: the options each button handed the client.
local function clientCountdowns(ns)
    local found = {}
    for _, row in ipairs(timers(ns).rows) do
        if row.rowKind == "aura" then found[#found + 1] = { name = row.key, options = row.frame.textOptions } end
    end
    return found
end

scenario("timers_countdown_turns_warn_then_bad", function()
    local ns = boot(nil)
    local curve
    for _, c in ipairs(clientCountdowns(ns)) do
        local color = c.options and c.options.textColor
        check(color and color.property == Enum.DurationTextBindingProperty.RemainingDuration,
            c.name .. ": the client colors the countdown by the seconds left")
        check(curve == nil or color.curve == curve, c.name .. ": one curve for every countdown")
        curve = color.curve
    end
    check(timers(ns).byKey.rupture.frame.textOptions.textFormatter, "the formatter stays beside the color")
    local blizzard = TONES.blizzard
    for left, tone in pairs({ [3600] = "normal", [5] = "normal", [4.9] = "warn", [2.01] = "warn", [1.99] = "bad",
        [0] = "bad" }) do
        check(curveSays(curve, left) == blizzard[tone], ("%s s left: %s, got %s"):format(left, tone, curveSays(curve, left)))
    end
    ns.ui.Theme.Set("tech")
    check(curveSays(curve, 4) == TONES.tech.warn and curveSays(curve, 1) == TONES.tech.bad
        and curveSays(curve, 30) == TONES.tech.normal, "the curve follows the theme")

    local row = timers(ns):Row("smokeClock", { order = 99, kind = "sap", icon = 136175 })
    row:SetEnabled(true)
    row:SetTimer("Тест", wow.now + 8, 8)
    check(textColor(row.time) == TONES.tech.normal, "a Lua row: the normal tone with time to spare")
    wow.advance(3.1)
    check(row.time.text == "4.9" and textColor(row.time) == TONES.tech.warn, "warn in its last 5 s: " .. row.time.text)
    wow.advance(3)
    check(row.time.text == "1.9" and textColor(row.time) == TONES.tech.bad, "bad in its last 2 s")
    ns.ui.Theme.Set("blizzard")
    wow.advance(0.05)
    check(textColor(row.time) == TONES.blizzard.bad, "a theme switch: the new theme's bad, got " .. textColor(row.time))
    ns.ui.Theme.SetAnimated(false)
    wow.advance(0.05)
    check(textColor(row.time) == TONES.blizzard.bad, "a restyle in the same theme keeps it, got " .. textColor(row.time))
    noErrors("coloring countdowns")
end)

-- A client without color curves keeps today's countdown; so does one that refuses the color: no error either way.
scenario("timers_countdown_without_curves", function()
    C_CurveUtil = nil
    local ns = boot(nil)
    for _, c in ipairs(clientCountdowns(ns)) do
        check(c.options and c.options.textColor == nil, c.name .. ": no curve, no color")
    end
    check(timers(ns).byKey.rupture.frame.textOptions.textFormatter, "the formatter still")
    noErrors("without curves")
end)

scenario("timers_countdown_color_refused", function()
    -- Curves the stub's SetDurationText does not know, as a client that rejects the option.
    wow.curves = setmetatable({}, { __newindex = function() end })
    local ns = boot(nil)
    for _, c in ipairs(clientCountdowns(ns)) do
        check(c.options and c.options.textColor == nil, c.name .. ": refused, the plain countdown")
    end
    check(timers(ns).byKey.rupture.frame.parts.text == timers(ns).byKey.rupture.frame.time, "the client still draws it")
    noErrors("with the color refused")
end)
