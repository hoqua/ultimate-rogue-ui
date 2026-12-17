-- Scenarios for features/resources and features/combat-indicator.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local overlayOf = h.overlayOf

local function findAll(pred)
    local list = {}
    for _, f in ipairs(wow.all()) do if pred(f) then list[#list + 1] = f end end
    return list
end
-- The energy bar is the frame resources puts on the screen under its title, so other bars the feature or other
-- features add do not get in the way.
local function resourcesWidgets()
    local bar = h.screenFrame("Ресурсы")
    local pipsList = findAll(function(f) return rawget(f, "pips") and rawget(f, "spacing") end)
    check(bar and bar.kind == "energy" and #pipsList == 1, "the energy bar and one pips row, got " .. #pipsList .. " rows")
    local label
    for _, child in ipairs(bar.children) do if rawget(child, "palette") then label = child end end
    return bar, pipsList[1], label
end
local function healthBar(token) return wow.plates[token].UnitFrame.HealthBarsContainer.healthBar end

scenario("resources_default", function()
    local ns = boot(nil)
    local bar, pips, label = resourcesWidgets()
    check(bar.parent == UIParent and bar._points[1][1] == "CENTER" and bar.shown, "energy on the screen")
    check(bar.width == 180 and bar.height == 14, "energy size")
    check(pips.parent == bar and pips._points[1][1] == "BOTTOM" and pips._points[1][2] == bar and pips._points[1][3] == "TOP",
        "pips just above the energy bar")
    check(pips.width == 180 and pips.height == 8 and pips.shown, "pips as wide as the bar")
    check(#bar.marks == 4 and bar.tracks[1].value == 25 and bar.tracks[4].value == 60 and bar.tracks[4].max == 100, "marks 25..60 of 100")
    for i = 1, 4 do check(bar.marks[i].shown, "mark " .. i .. " shown") end
    check(label and label.shown and issecretvalue(label.text.text), "energy number shows the secret energy")
    check(issecretvalue(bar.status.value) and issecretvalue(bar.status.max), "secret energy and max go to the bar")
    check(pips.pips[1].value == 0, "no combo points yet")
    wow.combo = wow.secret("cp")
    wow.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    check(issecretvalue(pips.pips[5].value), "secret combo points reach every pip")
    wow.combo = 3
    wow.fire("COMBO_TARGET_CHANGED")
    check(pips.pips[2].value == 3, "combo target change refreshes")
    noErrors("default resources")
end)

-- Every energy x combo placement, with the target's plate on screen.
local EXPECT = {
    -- energy, combo, bar on plate?, bar offset below plate, pips parent kind, pips point, pips relative point, pips y
    { "screen", "with-energy", false, nil, "bar", "BOTTOM", "TOP", 2 },
    { "screen", "separate", false, nil, "screen" },
    { "screen", "plate-top", false, nil, "plate", "BOTTOM", "TOP", 2 },
    { "screen", "plate-bottom", false, nil, "plate", "TOP", "BOTTOM", -2 },
    { "plate", "with-energy", true, -12, "bar", "BOTTOM", "TOP", 2 },
    { "plate", "separate", true, -2, "screen" },
    { "plate", "plate-top", true, -2, "plate", "BOTTOM", "TOP", 2 },
    { "plate", "plate-bottom", true, -2, "bar", "TOP", "BOTTOM", -2 },
}

scenario("resources_placements", function()
    local ns = boot(nil)
    local p = ns.platform
    local bar, pips = resourcesWidgets()
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    ns.ui.anchors.SetLocked(false)
    local plate, hb = wow.plates.nameplate1, healthBar("nameplate1")
    for _, e in ipairs(EXPECT) do
        local name = e[1] .. "/" .. e[2]
        p.SetOption("resources", "energy", e[1])
        p.SetOption("resources", "combo", e[2])
        if e[3] then
            check(bar.parent == plate and bar._points[1][1] == "TOP" and bar._points[1][2] == hb and bar._points[1][5] == e[4],
                name .. ": energy under the plate at " .. tostring(e[4]) .. ", got " .. tostring(bar._points[1][5]))
            check(not overlayOf(bar).shown, name .. ": no overlay on a plate")
        else
            check(bar.parent == UIParent and bar._points[1][1] == "CENTER" and overlayOf(bar).shown, name .. ": energy on the screen")
        end
        check(bar.shown and pips.shown, name .. ": both shown")
        if e[5] == "screen" then
            check(pips.parent == UIParent and pips._points[1][5] == -150 and pips.width == 100, name .. ": pips on their own")
            check(overlayOf(pips).shown and overlayOf(pips).title.text == "Комбо-точки", name .. ": pips overlay")
        else
            local parent, rel = bar, bar
            if e[5] == "plate" then parent, rel = plate, hb end
            local pt = pips._points[1]
            check(pips.parent == parent and #pips._points == 1 and pt[1] == e[6] and pt[2] == rel and pt[3] == e[7] and pt[5] == e[8],
                name .. ": pips at " .. e[6] .. " of " .. e[5] .. ", got " .. tostring(pt[1]) .. " " .. tostring(pt[5]))
            check(not overlayOf(pips) or not overlayOf(pips).shown, name .. ": no pips overlay")
        end
    end

    -- Energy and pips both on the plate follow the target, and hide without one.
    p.SetOption("resources", "combo", "plate-top")
    wow.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not bar.shown and not pips.shown, "no target: plate frames hidden")
    wow.plates.nameplate2 = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.target = "nameplate2"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(bar.shown and bar.parent == wow.plates.nameplate2 and bar._points[1][2] == wow.plates.nameplate2.unitFrame.healthBar,
        "new target: energy moved to its Plater plate")
    check(pips.parent == wow.plates.nameplate2, "pips moved too")
    -- The target walks out of plate range: the plate goes away, then returns.
    wow.plates.nameplate2 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    check(not bar.shown and not pips.shown, "target plate removed: hidden")
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    check(bar.shown and pips.shown and bar.parent == wow.plates.nameplate2, "target plate back: shown on it")
    -- A plate with secret geometry refuses the anchor.
    wow.plates.nameplate3 = wow.forbiddenPlate()
    wow.target = "nameplate3"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not bar.shown and not pips.shown, "unreadable plate: hidden")
    -- Back to the screen: shown again even with no target.
    p.SetOption("resources", "energy", "screen")
    p.SetOption("resources", "combo", "with-energy")
    check(bar.shown and pips.shown and bar.parent == UIParent and pips.parent == bar, "back on the screen")
    noErrors("placements")
end)

scenario("resources_options", function()
    local ns = boot(nil)
    local p = ns.platform
    local bar, pips, label = resourcesWidgets()
    p.SetOption("resources", "marks", false)
    for i = 1, 4 do check(not bar.marks[i].shown, "marks off") end
    p.SetOption("resources", "marks", true)
    check(bar.marks[3].shown and bar.tracks[3].value == 40, "marks back")
    p.SetOption("resources", "text", false)
    check(not label.shown, "energy number hidden")
    p.SetOption("resources", "width", 250)
    p.SetOption("resources", "height", 20)
    p.SetOption("resources", "comboHeight", 12)
    check(bar.width == 250 and bar.height == 20 and pips.width == 250 and pips.height == 12, "sizes with pips on the bar")
    p.SetOption("resources", "combo", "separate")
    p.SetOption("resources", "comboWidth", 120)
    check(pips.width == 120 and pips.height == 12, "separate pips use their own width")
    check(#pips.pips == 5 and pips.pips[5].width > 0, "pips laid out")
    noErrors("options")
end)

scenario("resources_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    local bar, pips, label = resourcesWidgets()
    p.SetEnabled("resources", false)
    check(not bar.shown and not pips.shown, "disabled: hidden")
    wow.combo = 4
    wow.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    check(pips.pips[1].value == 0, "disabled: events stopped")
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.target = "nameplate1"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not bar.shown and not pips.shown, "disabled: plate events ignored")
    p.SetOption("resources", "combo", "plate-bottom")
    p.SetOption("resources", "text", false)
    p.SetEnabled("resources", true)
    p.SetEnabled("resources", true)
    resourcesWidgets()
    check(pips.shown and pips.parent == wow.plates.nameplate1 and pips._points[1][1] == "TOP", "re-enabled: option from while off applied")
    check(pips.pips[1].value == 4 and not label.shown, "re-enabled: values and text refreshed")
    p.SetEnabled("resources", false)
    p.SetEnabled("resources", true)
    wow.combo = 2
    wow.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    check(pips.pips[1].value == 2, "one live subscription after cycles")
    noErrors("lifecycle")
end)

scenario("resources_in_combat", function()
    local ns = boot(nil)
    local p = ns.platform
    local bar, pips = resourcesWidgets()
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    p.SetOption("resources", "energy", "plate")
    wow.combat = true
    wow.combo = wow.secret("cp")
    p.SetOption("resources", "combo", "plate-top")
    check(pips.parent == bar, "option waits for combat to end")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(bar.shown and bar.parent == wow.plates.nameplate1, "target change in combat moves the energy to the plate")
    check(issecretvalue(pips.pips[3].value), "secret combo in combat")
    wow.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not bar.shown, "target lost in combat: hidden")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(pips.parent == wow.plates.nameplate1 and pips._points[1][1] == "BOTTOM", "after combat: pips over the plate")
    noErrors("in combat")
end)

local function indicatorsOf()
    return findAll(function(f) return rawget(f, "icon") and f.icon.texture == 132147 end)
end
local function indicatorOn(token)
    for _, ind in ipairs(indicatorsOf()) do
        if ind.parent == wow.plates[token] then return ind end
    end
end

scenario("combat_indicator", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.plates.nameplate2 = wow.platerPlate()
    wow.inCombat.nameplate1 = true
    wow.attackable.nameplate2 = false
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    local one = indicatorOn("nameplate1")
    check(one and one.shown and one.alphaFrom[1] == true, "in-combat enemy: shown at full alpha")
    local pt = one._points[1]
    check(pt[1] == "RIGHT" and pt[2] == healthBar("nameplate1") and pt[3] == "LEFT" and pt[4] == -2, "left of the health bar")
    check(one.width == 16, "default size")
    local all = indicatorsOf()
    local two = all[1] == one and all[2] or all[1]
    check(#all == 2 and not two.shown, "not attackable: hidden")
    p.SetOption("combat-indicator", "attackableOnly", false)
    check(two.shown and two.alphaFrom[1] == false, "every plate when the filter is off; out of combat: alpha 0")
    wow.inCombat.nameplate2 = true
    wow.fire("UNIT_FLAGS", "nameplate2")
    check(two.alphaFrom[1] == true, "UNIT_FLAGS: now in combat")
    wow.fire("UNIT_FLAGS", "player")
    wow.fire("UNIT_FLAGS", "target")
    p.SetOption("combat-indicator", "side", "TOP")
    check(one._points[1][1] == "BOTTOM" and one._points[1][3] == "TOP" and one._points[1][5] == 2, "side TOP")
    p.SetOption("combat-indicator", "side", "RIGHT")
    check(two._points[1][1] == "LEFT" and two._points[1][2] == wow.plates.nameplate2.unitFrame.healthBar, "side RIGHT on Plater")
    p.SetOption("combat-indicator", "size", 24)
    check(one.width == 24 and two.height == 24, "size")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not one.shown, "plate removed: hidden")
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(not one.shown, "flags for a token without a plate do nothing")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(one.shown and #indicatorsOf() == 2, "token reused, no new indicator")
    noErrors("combat indicator")
end)

scenario("combat_indicator_secret_and_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.plates.nameplate3 = wow.forbiddenPlate()
    wow.combat = true
    wow.inCombat.nameplate1 = wow.secret("combat")
    wow.attackable.nameplate1 = wow.secret("attackable")
    wow.attackable.nameplate2 = "throw"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    local one, two = indicatorOn("nameplate1"), indicatorOn("nameplate2")
    check(one.shown and issecretvalue(one.alphaFrom[1]), "secret combat flag reaches the client untouched")
    check(two.shown, "UnitCanAttack refused: shown")
    check(#indicatorsOf() == 3, "three indicators")
    noErrors("secret, in combat")
    wow.combat = false
    p.SetEnabled("combat-indicator", false)
    for _, ind in ipairs(indicatorsOf()) do check(not ind.shown, "disabled: all hidden") end
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(not two.shown and not one.shown, "disabled: events ignored")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    p.SetEnabled("combat-indicator", true)
    p.SetEnabled("combat-indicator", true)
    check(one.shown and not two.shown, "re-enabled: plates on screen come back, removed ones stay hidden")
    check(#indicatorsOf() == 3, "no new indicators")
    noErrors("lifecycle")
end)
