-- Scenarios for the shared layers: data, platform, widgets, themes and anchors.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local bootWith, recorder, overlayOf = h.bootWith, h.recorder, h.overlayOf

scenario("data", function()
    local ns = boot(nil)
    local d = ns.data
    for name, ranks in pairs(d.spells) do
        check(#ranks > 0, name .. " has ranks")
        for _, id in ipairs(ranks) do check(type(id) == "number" and id > 0, name .. " id") end
    end
    for _, name in ipairs({ "sliceAndDice", "rupture", "garrote", "sap", "kidneyShot", "cheapShot", "gouge", "blind",
        "deathMark", "adrenalineRush", "bladeFlurry", "exposeArmor", "faerieFire", "pickLock", "vanish", "stealth",
        "shank", "poised", "evasion", "sprint", "kick" }) do
        check(d.spells[name], "spell list " .. name)
    end
    check(d.sapDurations[11297] == 45, "sap rank 3 lasts 45 s")
    for _, id in ipairs(d.spells.sap) do check(d.sapDurations[id], "every Sap rank has a duration") end
    local cats = d.drCategories
    check(#cats.incapacitate == #d.spells.sap + #d.spells.gouge, "incapacitate is Sap plus Gouge")
    check(cats.kidneyShot[2] == 8643 and cats.stun[1] == 1833 and cats.disorient[1] == 2094, "dr categories")
    local set = d.Set(d.spells.sap, d.spells.blind)
    check(set[6770] and set[2094] and not set[408], "Set joins lists")
    local kinds = {}
    for _, p in ipairs(d.poisons) do
        check(p.itemID and p.spellID and p.rank, "poison entry")
        kinds[p.kind] = true
    end
    for _, k in ipairs({ "instant", "deadly", "crippling", "wound", "mindNumbing" }) do check(kinds[k], "poison kind " .. k) end
    for _, s in ipairs(d.stones) do check(s.kind == "sharpening" or s.kind == "weight", "stone kind") end
    check(d.items.thistleTea == 7676 and d.items.flashPowder == 5140, "items")
    check(d.sounds[1].id == "alarm3" and type(d.sounds[1].file) == "number", "sounds")
end)

scenario("secret", function()
    local ns = boot(nil)
    local Is = ns.platform.Secret.Is
    check(Is(wow.secret("x")) == true, "secret is secret")
    check(Is(5) == false and Is(nil) == false and Is(false) == false, "plain values are not")
end)

scenario("feature_lifecycle", function()
    local ns, logs = bootWith(function(ns)
        return {
            on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "range", label = "Размер", min = 1, max = 3, step = 1 } }),
            off = recorder(ns, "off", { enabled = false }),
        }
    end)
    local p = ns.platform
    check(#logs.on == 1 and logs.on[1] == "enable", "enabled feature started on load")
    check(#logs.off == 0, "disabled feature not started")
    local list = p.Features()
    local resources
    for _, f in ipairs(list) do if f.id == "resources" then resources = f end end
    check(resources and resources.title == "Ресурсы" and resources.db.enabled == true, "resources listed")
    check(list[#list - 1].id == "on" and list[#list].id == "off", "load order kept")
    check(list[#list - 1].options[1].key == "size", "options exposed")

    p.SetEnabled("on", true)
    p.SetEnabled("on", true)
    check(#logs.on == 1, "enabling twice is a no-op")
    p.SetEnabled("off", false)
    check(#logs.off == 0, "disabling a stopped feature is a no-op")

    check(throws(p.SetOption, "off", "enabled", true), "enabled is not an option: SetEnabled owns it")
    check(throws(p.SetEnabled, "nope", true), "unknown feature rejected")
end)

scenario("feature_option_rules", function()
    local ns, logs = bootWith(function(ns)
        return { on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "range", label = "Размер", min = 1, max = 3, step = 1 } }) }
    end)
    local p = ns.platform
    check(throws(p.SetOption, "on", "nope", 1), "undeclared option rejected")
    p.SetOption("on", "size", 2)
    check(RogueUIDB.features.on.size == 2 and logs.on[2] == "settings", "option saved and OnSettings called")
    p.SetEnabled("on", false)
    check(logs.on[3] == "disable", "disabled")
    p.SetOption("on", "size", 3)
    check(#logs.on == 3 and RogueUIDB.features.on.size == 3, "stopped feature: saved, no OnSettings")
    check(throws(p.Feature, "on", { title = "x", defaults = { enabled = true } }), "duplicate id rejected")
    check(throws(p.Feature, "bad", { title = "x", defaults = { enabled = true }, options = { { key = "a", kind = "range", label = "A" } } }),
        "option without default and range bounds rejected")
    check(throws(p.Feature, "bad2", { title = "x", defaults = { enabled = true, a = 1 }, options = { { key = "a", kind = "color", label = "A" } } }),
        "unknown kind rejected")
end)

scenario("feature_toggle_in_combat", function()
    local ns, logs = bootWith(function(ns)
        return { on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "toggle", label = "Р" } }) }
    end)
    local p = ns.platform
    wow.combat = true
    p.SetEnabled("on", false)
    p.SetEnabled("on", true)
    p.SetEnabled("on", false)
    p.SetOption("on", "size", 5)
    check(#logs.on == 1, "nothing runs in combat")
    check(RogueUIDB.features.on.enabled == false, "the wish is saved at once")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#logs.on == 2 and logs.on[2] == "disable", "after combat: one disable, got " .. table.concat(logs.on, ","))
end)

scenario("bags", function()
    local ns = boot(nil)
    local w = wow
    w.bags[0] = { 7676, false }
    w.bags[0][2] = nil
    w.bags[2] = { 5140 }
    local items = ns.platform.Bags.Items()
    check(#items == 2 and items[1].bag == 0 and items[1].slot == 1 and items[1].itemID == 7676, "backpack item")
    check(items[2].bag == 2 and items[2].itemID == 5140 and items[2].link:find("5140"), "bag item with link")
    local hits = 0
    local h = ns.platform.Bags.OnChange(function() hits = hits + 1 end)
    w.fire("BAG_UPDATE_DELAYED")
    h.Stop()
    w.fire("BAG_UPDATE_DELAYED")
    check(hits == 1, "Stop ends the subscription")
end)

scenario("sound", function()
    -- trackers registers its own aura sounds on load; this scenario counts only the ones it makes.
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { trackers = { enabled = false } } })
    local Sound = ns.platform.Sound
    Sound.Play("alarm3")
    check(wow.sounds[1].file == 567458 and wow.sounds[1].channel == "Master", "preset played on Master")
    Sound.Play("gone")
    Sound.Play(false)
    check(#wow.sounds == 1, "unknown and false play nothing")

    local h = Sound.OnAuraRemoved("player", ns.data.spells.sliceAndDice, "bell")
    local n = 0
    for _, s in pairs(wow.auraSounds) do
        n = n + 1
        check(s.trigger == 2 and s.sound.unitToken == "player" and s.sound.soundFileID == 566558, "AddAuraSound shape")
    end
    check(n == 2, "one aura sound per rank")
    h.Stop()
    h.Stop()
    check(next(wow.auraSounds) == nil, "Stop removes them, twice is harmless")

    wow.combat = true
    local h2 = Sound.OnAuraRemoved("target", { 1943 }, "alarm3")
    check(next(wow.auraSounds) == nil, "deferred in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(next(wow.auraSounds) ~= nil, "registered after combat")
    wow.combat = true
    local h3 = Sound.OnAuraRemoved("target", { 1943 }, "alarm3")
    h3.Stop()
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    local count = 0
    for _ in pairs(wow.auraSounds) do count = count + 1 end
    check(count == 1, "a handle stopped in combat never registers")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

-- Builds one of every widget. Returns them by name.
local function buildAll(ns)
    local ui, data = ns.ui, ns.data
    local w = {}
    w.bar = ui.Bar(UIParent, { kind = "energy", text = true })
    w.bar:SetSize(180, 14)
    w.bar:SetRange(0, wow.secret("max"))
    w.bar:SetValue(wow.secret("energy"))
    w.bar:SetMarks({ 35, 40, 60 }, 100)
    w.pips = ui.Pips(UIParent, { count = 5 })
    w.pips:SetSize(100, 8)
    w.pips:SetValue(wow.secret("cp"))
    w.slot = ui.AuraIcon(UIParent, { unit = "player", filter = "HELPFUL|PLAYER", spellIDs = data.spells.sliceAndDice })
    w.big = ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|PLAYER", spellIDs = data.spells.deathMark, size = "big" })
    w.row = ui.AuraIcon(UIParent, { unit = "player", filter = "HARMFUL", candidate = { maxDuration = 600 }, max = 6, grow = "LEFT" })
    w.cc = ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big" })
    w.mainHand = ui.EnchantIcon(UIParent, { slot = "MainHand" })
    w.offHand = ui.EnchantIcon(UIParent, { slot = "OffHand", size = "big" })
    w.indicator = ui.Indicator(UIParent, { icon = 132147, size = 14 })
    w.indicator:SetActive(wow.secret("inCombat"))
    w.button = ui.ActionButton(UIParent, { name = "RogueUISmokeButton" })
    w.button:SetIcon(132273)
    w.button:SetCount(wow.secret("charges"))
    return w
end

-- Every part a skin may touch exists on every aura button.
local function checkAuraButtons(widget, n)
    check(#widget.buttons == n, "expected " .. n .. " aura buttons, got " .. #widget.buttons)
    for _, b in ipairs(widget.buttons) do
        check(b.parts.icon == b.icon and b.parts.bar == b.bar and b.parts.text == b.text, "parts handed to the client")
        check(b.parts.count == b.count and b.parts.cooldown == b.cooldown, "count and cooldown handed to the client")
    end
end

for _, theme in ipairs({ "blizzard", "minimal", "tech" }) do
    scenario("widgets_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local w = buildAll(ns)
        check(#wow.errors == 0, "no errors building in " .. theme .. ": " .. table.concat(wow.errors, "; "))
        checkAuraButtons(w.slot, 1)
        checkAuraButtons(w.row, 10)
        checkAuraButtons(w.mainHand, 1)
        local container = w.slot.container
        check(container.slots.RogueUI.candidate.includeSpellIDs[6774], "SnD ranks become includeSpellIDs")
        check(container.unit == "player" and container.slots.RogueUI.filter == "HELPFUL|PLAYER", "unit and filter")
        check(w.row.container.groups.RogueUI.candidate.maxDuration == 600, "candidate passed to the group")
        check(w.row.container.anchorPoint == "TOPRIGHT" and w.row.container.growth[1] == -1, "LEFT grows from the right")
        check(w.row.width == 6 * 32 + 5 * 2 and w.row.height == 32, "row sized for max icons")
        check(w.big.width == 56, "big size")
        check(w.mainHand.container.enchantments[0] and w.offHand.container.enchantments[1], "enchantment slots")
        check(w.indicator.alphaFrom[2] == 1 and w.indicator.alphaFrom[3] == 0, "indicator alpha from boolean")
        check(issecretvalue(w.indicator.alphaFrom[1]), "the secret boolean reaches the client untouched")
        check(issecretvalue(w.bar.status.value) and issecretvalue(w.bar.text.text), "secret energy in bar and text")
        check(issecretvalue(w.pips.pips[1].value) and issecretvalue(w.button.count.text), "secret points and count")
        -- A frame pinned to a dungeon nameplate may report secret geometry: layout must not do arithmetic on it.
        w.pips.width = wow.secret("width")
        w.pips:SetCount(4)
        check(#wow.errors == 0, "secret width left the last layout")
        check(#w.bar.marks == 3 and w.bar.tracks[2].value == 40 and w.bar.tracks[2].max == 100, "marks ride their tracks")
        check(#w.pips.pips == 5 and w.pips.pips[3].min == 2 and w.pips.pips[3].max == 3, "pip i spans i-1..i")
        check(w.pips.pips[5].width and w.pips.pips[5].width > 0, "pips laid out")
        check(RogueUISmokeButton == w.button and w.button.protected, "named secure button")
        local clicks = w.button.calls[1]
        check(clicks[1] == "RegisterForClicks" and clicks[2] == "AnyUp" and clicks[3] == "AnyDown", "clicks on up and down")
    end)
end

scenario("theme_switch_live", function()
    local ns = boot(nil)
    local w = buildAll(ns)
    for _, name in ipairs({ "tech", "minimal", "blizzard", "tech" }) do
        check(ns.ui.Theme.Set(name), "theme " .. name)
    end
    check(not ns.ui.Theme.Set("nope"), "unknown theme refused")
    check(ns.ui.Theme.Current() == "tech", "current theme reported")
    local names = table.concat(ns.ui.Theme.Names(), ",")
    check(names == "blizzard,minimal,tech", "theme names: " .. names)
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
    -- Tech's corners show on tech, hide on minimal.
    local corners
    for _, child in ipairs(w.bar.children) do
        if child.objType == "Frame" and child.level == w.bar.level + 4 then corners = child end
    end
    check(corners and corners.shown, "tech corners shown")
    ns.ui.Theme.Set("minimal")
    check(not corners.shown, "tech corners hidden under minimal")
end)

scenario("theme_switch_in_combat", function()
    local ns = boot(nil)
    local w = buildAll(ns)
    wow.combat = true
    -- Aura buttons and secure buttons refuse restyling now; the stub throws if the theme touches them.
    check(throws(function() w.slot.buttons[1].icon:SetTexCoord(0, 1, 0, 1) end), "stub locks aura buttons in combat")
    ns.ui.Theme.Set("tech")
    w.bar:SetMarks({ 20 }, 100)
    w.pips:SetCount(6)
    w.pips:SetValue(wow.secret("cp"))
    w.indicator:SetActive(true)
    w.indicator:SetActive(nil)
    check(w.indicator.alphaFrom[1] == false, "nil becomes false")
    w.slot:SetUnit("focus")
    w.row:SetCandidate({ maxDuration = 30 })
    check(w.slot.container.unit == "player", "unit change waits for combat to end")
    w.button:SetAttributes({ type1 = "item", item1 = "item:8928", ["target-slot1"] = 16 })
    check(w.button.attributes.type1 == nil, "attributes wait for combat to end")
    check(#wow.errors == 0, "nothing failed in combat: " .. table.concat(wow.errors, "; "))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#wow.errors == 0, "nothing failed after combat: " .. table.concat(wow.errors, "; "))
    check(w.slot.container.unit == "focus", "unit changed after combat")
    check(w.row.container.groups.RogueUI.candidate.maxDuration == 30, "candidate changed after combat")
    check(w.button.attributes["target-slot1"] == 16, "attributes applied after combat")
    local b = w.slot.buttons[1]
    check(b.icon._points[1][4] == 2, "tech skin reached the aura button after combat")
end)

scenario("menu", function()
    local ns = boot(nil)
    local picked
    local owner = ns.ui.ActionButton(UIParent, {})
    check(ns.ui.Menu(owner, {
        { text = "Мгновенный яд VI", icon = 132273, checked = true, onClick = function() picked = "instant" end },
        { text = "Смертельный яд IV", icon = 132290, checked = false, onClick = function() picked = "deadly" end },
        { text = "Снять выбор", onClick = function() picked = "none" end },
    }), "menu opened out of combat")
    local root = wow.menus[1].root
    check(root.elements[1].kind == "radio" and root.elements[3].kind == "button", "radio for checked, button otherwise")
    check(root.elements[1].args[1]() == true and root.elements[2].args[1]() == false, "radio state from checked")
    root.elements[2].args[2]()
    check(picked == "deadly", "onClick runs")
    check(#root.elements[1].initializers == 1 and #root.elements[3].initializers == 0, "icon only where given")
    wow.combat = true
    check(ns.ui.Menu(owner, { { text = "x", onClick = function() end } }) == false and #wow.menus == 1, "no menu in combat")
end)

scenario("screen_unlock", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    local bar
    for _, f in ipairs(wow.all()) do
        if f.kind == "energy" then bar = f end
    end
    check(bar and bar._points[1][1] == "CENTER" and bar.parent == UIParent, "resources bar placed on the screen")
    local overlay = overlayOf(bar)
    check(overlay and overlay.title.text == "Ресурсы", "overlay titled with the feature")
    check(not overlay.shown, "locked: overlay hidden")
    for _, call in ipairs(bar.calls) do check(call[1] ~= "EnableMouse", "the frame's own mouse is left alone") end
    anchors.SetLocked(false)
    check(overlay.shown and RogueUIDB.locked == false, "unlocked: overlay shown and saved")
    check(anchors.IsLocked() == false, "lock state reported")
    overlay.scripts.OnDragStart(overlay)
    check(bar.moving, "dragging the overlay moves the frame")
    bar._points = { { "TOPLEFT", UIParent, "TOPLEFT", 10, -20 } }
    overlay.scripts.OnDragStop(overlay)
    local point = RogueUIDB.features.resources.layout.point
    check(point[1] == "TOPLEFT" and point[2] == "UIParent" and point[4] == 10 and point[5] == -20, "drop saved to layout")
    wow.combat = true
    bar.moving = false
    overlay.scripts.OnDragStart(overlay)
    check(not bar.moving, "no drag in combat")
    wow.combat = false

    -- A secure button on the screen: placed after combat, and clicks stay enabled while locked.
    local button = ns.ui.ActionButton(UIParent, { name = "RogueUIScreenButton" })
    local layout = { point = { "CENTER", "UIParent", "CENTER", 100, 0 } }
    wow.combat = true
    anchors.Screen(button, layout, "Оружие")
    anchors.SetLocked(true)
    check(#button._points == 0, "secure button waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(button._points[1][4] == 100, "placed after combat")
    check(#wow.errors == 0, "no blocked actions: " .. table.concat(wow.errors, "; "))
    check(not overlayOf(button).shown, "locked again")
end)

scenario("nameplates", function()
    local ns = boot(nil)
    local plates = ns.ui.anchors.Nameplates
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.plates.nameplate2 = wow.platerPlate()
    wow.plates.nameplate3 = wow.forbiddenPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(plates.HealthBar("nameplate1") == wow.plates.nameplate1.UnitFrame.HealthBarsContainer.healthBar, "Blizzard bar")
    check(plates.HealthBar("nameplate2") == wow.plates.nameplate2.unitFrame.healthBar, "Plater bar first")
    check(plates.HealthBar("nameplate3") == wow.plates.nameplate3, "unreadable plate falls back to the plate")
    check(plates.HealthBar("nameplate9") == nil, "no plate, no bar")

    local seen, gone = {}, {}
    local watch = plates.Watch({
        added = function(unit, plate) seen[#seen + 1] = unit end,
        removed = function(unit) gone[#gone + 1] = unit end,
    })
    check(seen[1] == "nameplate1" and #seen == 1, "plates on screen reported at once")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
    check(seen[2] == "nameplate2" and gone[1] == "nameplate1" and #gone == 1, "added and removed, unknown removals ignored")
    watch.Stop()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(#seen == 2, "Stop ends the watch")

    local indicator = ns.ui.Indicator(UIParent, { icon = 132147 })
    check(plates.Attach(indicator, "nameplate2", "LEFT", 3), "attached to Plater")
    local p = indicator._points[1]
    check(p[1] == "RIGHT" and p[2] == wow.plates.nameplate2.unitFrame.healthBar and p[3] == "LEFT" and p[4] == -3,
        "right edge 3px left of the bar")
    check(indicator.parent == wow.plates.nameplate2 and indicator.shown, "child of the plate, shown")
    check(plates.Attach(indicator, "nameplate1", "TOP", 2) and indicator._points[1][5] == 2, "above the bar")
    check(not plates.Attach(indicator, "nameplate3", "TOP") and not indicator.shown, "secret geometry: hidden, false")
    check(not plates.Attach(indicator, "nameplate9", "TOP"), "no plate: false")
    check(throws(plates.Attach, indicator, "nameplate1", "MIDDLE"), "bad side rejected")

    -- Moving a screen frame to a plate takes its overlay away.
    local pips = ns.ui.Pips(UIParent, { count = 5 })
    ns.ui.anchors.Screen(pips, { point = { "CENTER", "UIParent", "CENTER", 0, 0 } }, "Комбо")
    ns.ui.anchors.SetLocked(false)
    check(overlayOf(pips).shown, "on screen: overlay")
    plates.Attach(pips, "nameplate1", "BOTTOM")
    check(not overlayOf(pips).shown, "on a plate: no overlay")
    ns.ui.anchors.SetLocked(true)
    ns.ui.anchors.SetLocked(false)
    check(not overlayOf(pips).shown, "unlock skips frames off the screen")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

scenario("portrait_bags_trade", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    local cc = ns.ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big" })
    check(anchors.Portrait(cc), "portrait found")
    check(cc.parent == TargetFrame and cc._points[1][1] == "ALL" and cc._points[1][2] == TargetFrame.TargetFrameContainer.Portrait,
        "over the portrait at its size")

    local lockpick = ns.ui.ActionButton(UIParent, { name = "RogueUILockpickBagButton" })
    local trade = ns.ui.ActionButton(UIParent, { name = "RogueUILockpickTradeButton" })
    wow.combat = true
    anchors.Bags(lockpick)
    anchors.Trade(trade)
    check(#wow.errors == 0 and lockpick.parent == UIParent, "secure buttons wait for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lockpick.parent == MainMenuBarBackpackButton and lockpick._points[1][2] == MainMenuBarBackpackButton, "on the backpack")
    check(trade.parent == TradeFrame and trade._points[1][2] == TradeRecipientItem7, "beside trade slot 7")
    check(not trade:IsVisible(), "hidden while the trade window is closed")
    TradeFrame:Show()
    check(trade:IsVisible(), "shown with the trade window")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)
