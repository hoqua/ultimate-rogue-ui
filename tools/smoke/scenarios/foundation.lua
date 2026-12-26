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
        "deathMark", "adrenalineRush", "bladeFlurry", "ghostlyStrike", "exposeArmor", "faerieFire", "pickLock", "vanish", "stealth",
        "shank", "poised", "evasion", "sprint", "kick" }) do
        check(d.spells[name], "spell list " .. name)
    end
    check(d.sapDurations[11297] == 45, "sap rank 3 lasts 45 s")
    for _, id in ipairs(d.spells.sap) do check(d.sapDurations[id], "every Sap rank has a duration") end
    local cats = d.drCategories
    check(#cats.incapacitate == #d.spells.sap + #d.spells.gouge, "incapacitate is Sap plus Gouge")
    check(cats.kidneyShot[2] == 8643 and cats.stun[1] == 1833 and cats.disorient[1] == 2094, "dr categories")
    check(#d.drShares == 3 and d.drShares[1] == 1 and d.drShares[3] == 0.25 and d.drReset == 18, "DR shares and reset")
    for category, ids in pairs(cats) do
        for _, id in ipairs(ids) do check(d.controlDurations[id], category .. " " .. id .. " has a length") end
    end
    check(d.controlDurations[11297] == 45 and d.controlDurations[8643] == 6 and d.controlDurations[1777] == 5.5,
        "lengths by rank, Sap's from its durations")
    local set = d.Set(d.spells.sap, d.spells.blind)
    check(set[6770] and set[2094] and not set[408], "Set joins lists")
    local kinds = {}
    for _, p in ipairs(d.poisons) do
        check(p.itemID and p.spellID and p.rank, "poison entry")
        kinds[p.kind] = true
    end
    for _, k in ipairs({ "instant", "deadly", "crippling", "wound", "mindNumbing" }) do check(kinds[k], "poison kind " .. k) end
    for _, s in ipairs(d.stones) do
        check(s.kind == "sharpening" or s.kind == "weight" or s.kind == "any", "stone kind")
        check(s.manual or type(s.rank) == "number", "every stone the button may pick has a rank")
    end
    check(d.items.thistleTea == 7676 and d.items.flashPowder == 5140, "items")
    check(d.sounds[1].id == "alarm3" and type(d.sounds[1].file) == "number", "sounds")
end)

-- The shared DR model: the share of each control in the window, the window closing 18 s after the last control ends
-- or after an early end, and the keys. Each tracker counts on its own.
scenario("diminish_model", function()
    local ns = boot(nil)
    local D = ns.platform.Diminish
    check(D.Category(6770) == "incapacitate" and D.Category(1776) == "incapacitate" and D.Category(408) == "kidneyShot"
        and D.Category(1752) == nil, "categories from the data")
    local t, key = D.Tracker(), "Player-1-00000001"
    check(t:Share(key, "stun", 0) == 1 and t:Count(key, "stun", 0) == 0, "nothing counted: full")
    local share, seconds = t:Apply(key, 1833, 100)
    check(share == 1 and seconds == 4 and t:Count(key, "stun", 100) == 1, "first: full, 4 s")
    share, seconds = t:Apply(key, 1833, 101)
    check(share == 0.5 and seconds == 2, "second: half")
    share, seconds = t:Apply(key, 1833, 102)
    check(share == 0.25 and seconds == 1, "third: a quarter")
    share, seconds = t:Apply(key, 1833, 103)
    check(share == 0 and seconds == 0 and t:Count(key, "stun", 103) == 3, "fourth: immune, lands nothing")
    check(t:Share(key, "kidneyShot", 103) == 1 and t:Share("Player-1-00000002", "stun", 103) == 1,
        "other categories and other targets apart")
    check(t:Share(key, "stun", 120.9) == 0 and t:Share(key, "stun", 121) == 1, "the window closes 18 s after the third ends")
    check(t:Expire(121) == false and next(t.states) == nil, "nothing left open")
    local other = D.Tracker()
    other:Apply(key, 11297, 0)
    check(t:Share(key, "incapacitate", 1) == 1, "trackers never share")
    other:Ended(key, "incapacitate", 0, 5)
    check(other:Share(key, "incapacitate", 22.9) == 0.5 and other:Share(key, "incapacitate", 23) == 1,
        "a Sap that broke at 5 s closes the window at 23 s, not 63 s")
    other:Apply(key, 6770, 30)
    other:Ended(key, "incapacitate", 0, 31)
    check(other:Share(key, "incapacitate", 72.9) == 0.5 and other:Expire(72.9), "an end for an older control changes nothing")
    check(not other:Expire(73), "closed at 25 s + 18 s after the Sap at 30 s")
    wow.units.target = { guid = "Player-1-00000003", name = "Враг", realm = "Forever", player = true }
    check(D.Key("target") == "Player-1-00000003", "a player by GUID")
    wow.units.target.guid = wow.secret("guid")
    check(D.Key("target") == "name:Враг-Forever", "a player whose GUID is hidden, by name")
    wow.units.target = { guid = "Creature-1", name = "Волк" }
    check(D.Key("target") == nil and D.Key("target", true) == "Creature-1", "a mob only with npcs")
    wow.units.target.guid = wow.secret("guid")
    check(D.Key("target", true) == nil, "a mob's name is no key")
    wow.units.target = nil
    check(D.Key("target", true) == nil, "no target, no key")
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
            on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "range", label = "Size", min = 1, max = 3, step = 1 } }),
            off = recorder(ns, "off", { enabled = false }),
        }
    end)
    local p = ns.platform
    check(#logs.on == 1 and logs.on[1] == "enable", "enabled feature started on load")
    check(#logs.off == 0, "disabled feature not started")
    local list = p.Features()
    local resources
    for _, f in ipairs(list) do if f.id == "resources" then resources = f end end
    check(resources and resources.title == "Resources" and resources.db.enabled == true, "resources listed")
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
        return { on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "range", label = "Size", min = 1, max = 3, step = 1 } }) }
    end)
    local p = ns.platform
    check(throws(p.SetOption, "on", "nope", 1), "undeclared option rejected")
    p.SetOption("on", "size", 2)
    check(UltimateRogueUIDB.features.on.size == 2 and logs.on[2] == "settings", "option saved and OnSettings called")
    p.SetEnabled("on", false)
    check(logs.on[3] == "disable", "disabled")
    p.SetOption("on", "size", 3)
    check(#logs.on == 3 and UltimateRogueUIDB.features.on.size == 3, "stopped feature: saved, no OnSettings")
    check(throws(p.Feature, "on", { title = "x", defaults = { enabled = true } }), "duplicate id rejected")
    check(throws(p.Feature, "bad", { title = "x", defaults = { enabled = true }, options = { { key = "a", kind = "range", label = "A" } } }),
        "option without default and range bounds rejected")
    check(throws(p.Feature, "bad2", { title = "x", defaults = { enabled = true, a = 1 }, options = { { key = "a", kind = "picture", label = "A" } } }),
        "unknown kind rejected")
end)

-- A color and a timer sound may default to nil, what defers to the theme and the timer list; nothing else may. A color
-- names the theme's kind it replaces and defaults to a color. An option beside a toggle needs that toggle before it,
-- with room for it, and is no toggle itself. Each declaration is right but for the one rule, so only that rule can refuse it.
scenario("feature_color_sound_and_beside_declared_right", function()
    bootWith(function(ns)
        local Feature = ns.platform.Feature
        local function declare(id, defaults, options)
            defaults.enabled = true
            return Feature(id, { title = id, icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.",
                defaults = defaults, options = options })
        end
        local on = { key = "on", kind = "toggle", label = "On" }
        check(recorder(ns, "fine", { enabled = true, on = true }, { on,
            { key = "c", kind = "color", label = "C", themeKind = "sap", beside = "on" },
            { key = "s", kind = "timerSound", label = "S", beside = "on" } }), "color and timer sound share a toggle")
        check(throws(declare, "a", {}, { { key = "s", kind = "sound", label = "S" } }), "a plain sound needs its default")
        check(throws(declare, "b", {}, { { key = "c", kind = "color", label = "C" } }), "a color needs themeKind")
        check(throws(declare, "c", { c = { 1, 1 } }, { { key = "c", kind = "color", label = "C", themeKind = "sap" } }),
            "its default is { r, g, b }")
        check(throws(declare, "d", { c = { 2, 0, 0 } }, { { key = "c", kind = "color", label = "C", themeKind = "sap" } }),
            "from 0 to 1")
        check(throws(declare, "e", { on = true }, { { key = "s", kind = "timerSound", label = "S", beside = "on" }, on }),
            "beside a toggle declared before it")
        check(throws(declare, "f", { on = true }, { on, { key = "s", kind = "timerSound", label = "S", beside = "on" },
            { key = "t", kind = "timerSound", label = "T", beside = "on" } }), "no duplicate timer sounds beside a toggle")
        check(throws(declare, "g", { on = true, off = true }, { on,
            { key = "off", kind = "toggle", label = "Off", beside = "on" } }), "no toggle beside another")
        check(throws(declare, "h", { n = 1 }, { { key = "n", kind = "range", label = "N", min = 0, max = 2, step = 1 },
            { key = "s", kind = "timerSound", label = "S", beside = "n" } }), "beside a toggle, not any option")
        return {}
    end)
    noErrors("declarations")
end)

-- A protected feature moves secure frames itself: the registry runs it only out of combat, one step for every toggle.
scenario("feature_toggle_in_combat", function()
    local ns, logs = bootWith(function(ns)
        return { on = recorder(ns, "on", { enabled = true, size = 1 }, { { key = "size", kind = "toggle", label = "S" } },
            true) }
    end)
    local p = ns.platform
    wow.combat = true
    p.SetEnabled("on", false)
    p.SetEnabled("on", true)
    p.SetEnabled("on", false)
    p.SetOption("on", "size", 5)
    check(#logs.on == 1, "nothing runs in combat")
    check(UltimateRogueUIDB.features.on.enabled == false, "the wish is saved at once")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#logs.on == 2 and logs.on[2] == "disable", "after combat: one disable, got " .. table.concat(logs.on, ","))
end)

-- Every other feature hears its toggles and options at once, in combat too: its widgets put off their own protected
-- work. After a /reload mid-fight it starts at once; a protected one waits for combat to end.
scenario("feature_runs_in_combat", function()
    wow.combat = true
    local ns, logs = bootWith(function(ns)
        return {
            plain = recorder(ns, "plain", { enabled = true, size = false }, { { key = "size", kind = "toggle", label = "S" } }),
            secure = recorder(ns, "secure", { enabled = true }, nil, true),
        }
    end)
    local p = ns.platform
    check(logs.plain[1] == "enable" and #logs.secure == 0, "loaded in combat: the plain one starts, the protected waits")
    p.SetOption("plain", "size", true)
    p.SetEnabled("plain", false)
    p.SetEnabled("plain", true)
    check(table.concat(logs.plain, ",") == "enable,settings,disable,enable", "every step at once: " .. table.concat(logs.plain, ","))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#logs.plain == 4 and logs.secure[1] == "enable", "after combat the protected one starts, the plain one stays")
    check(throws(p.Feature, "bad", { title = "x", icon = { file = "x" }, description = "x", defaults = { enabled = true },
        protected = "yes" }), "protected is true or nil")
    noErrors("in and after combat")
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
    w.bar:SetMarks({ 35, 40, 60 })
    w.pips = ui.Pips(UIParent, { count = 5 })
    w.pips:SetSize(100, 8)
    w.pips:SetValue(wow.secret("cp"))
    w.slot = ui.AuraIcon(UIParent, { unit = "player", filter = "HELPFUL|PLAYER", spellIDs = data.spells.sliceAndDice })
    w.big = ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|PLAYER", spellIDs = data.spells.deathMark, size = "big" })
    w.row = ui.AuraIcon(UIParent, { unit = "player", filter = "HARMFUL", candidate = { maxDuration = 600 }, max = 6, grow = "LEFT" })
    w.cc = ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big" })
    w.indicator = ui.Indicator(UIParent, { icon = 132147, size = 14 })
    w.indicator:SetActive(wow.secret("inCombat"))
    w.button = ui.ActionButton(UIParent, { name = "UltimateRogueUISmokeButton" })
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
        local container = w.slot.container
        check(container.slots.UltimateRogueUI.candidate.includeSpellIDs[6774], "SnD ranks become includeSpellIDs")
        check(container.unit == "player" and container.slots.UltimateRogueUI.filter == "HELPFUL|PLAYER", "unit and filter")
        check(w.row.container.groups.UltimateRogueUI.candidate.maxDuration == 600, "candidate passed to the group")
        check(w.row.container.anchorPoint == "TOPRIGHT" and w.row.container.growth[1] == -1, "LEFT grows from the right")
        check(w.row.width == 6 * 32 + 5 * 2 and w.row.height == 32, "row sized for max icons")
        check(w.big.width == 56, "big size")
        check(w.indicator.alphaFrom[2] == 1 and w.indicator.alphaFrom[3] == 0, "indicator alpha from boolean")
        check(issecretvalue(w.indicator.alphaFrom[1]), "the secret boolean reaches the client untouched")
        check(issecretvalue(w.bar.status.value) and issecretvalue(w.bar.text.text), "secret energy in bar and text")
        check(issecretvalue(w.pips.pips[1].bar.value) and issecretvalue(w.button.count.text), "secret points and count")
        -- A frame pinned to a dungeon nameplate may report secret geometry: layout must not do arithmetic on it.
        w.pips.width = wow.secret("width")
        w.pips:SetCount(4)
        check(#wow.errors == 0, "secret width left the last layout")
        check(#w.bar.marks == 3 and w.bar.tracks[2].value == 40 and issecretvalue(w.bar.tracks[2].max),
            "marks ride their tracks, on the bar's own secret range")
        check(#w.pips.pips == 5 and w.pips.pips[3].bar.min == 2 and w.pips.pips[3].bar.max == 3, "pip i spans i-1..i")
        check(w.pips.pips[5].width and w.pips.pips[5].width > 0, "pips laid out")
        check(UltimateRogueUISmokeButton == w.button and w.button.protected, "named secure button")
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
    w.bar:SetMarks({ 20 })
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
    check(w.row.container.groups.UltimateRogueUI.candidate.maxDuration == 30, "candidate changed after combat")
    check(w.button.attributes["target-slot1"] == 16, "attributes applied after combat")
    local b = w.slot.buttons[1]
    check(b.icon._points[1][4] == 2, "tech skin reached the aura button after combat")
end)

scenario("menu", function()
    local ns = boot(nil)
    local picked
    local owner = ns.ui.ActionButton(UIParent, {})
    check(ns.ui.Menu(owner, {
        { text = "Instant Poison VI", icon = 132273, checked = true, onClick = function() picked = "instant" end },
        { text = "Deadly Poison IV", icon = 132290, checked = false, onClick = function() picked = "deadly" end },
        { text = "Clear the choice", onClick = function() picked = "none" end },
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
    local bar = h.box("resources")
    check(bar and bar._points[1][1] == "TOP" and bar.parent == UIParent, "the resources' box placed on the screen by its top")
    local overlay = overlayOf(bar)
    check(overlay and overlay.title.text == "Resources", "overlay titled with the part")
    check(not overlay.shown, "locked: overlay hidden")
    for _, call in ipairs(bar.calls) do check(call[1] ~= "EnableMouse", "the frame's own mouse is left alone") end
    anchors.SetLocked(false)
    check(overlay.shown and UltimateRogueUIDB.locked == false, "unlocked: overlay shown and saved")
    check(anchors.IsLocked() == false, "lock state reported")
    -- The cursor drags the frame along; the point it hangs by, its top, lands on the grid, and the drop is saved.
    overlay.scripts.OnDragStart(overlay)
    wow.cursor = { 683 + 37, 384 - 13 }
    wow.advance(0.05)
    local left, bottom, width, height = wow.rect(bar)
    check(bar._points[1][1] == "TOP" and left + width / 2 == 683 + 40 and bottom + height == 384 - 120,
        "dragging the overlay moves the frame by its top, on the grid")
    overlay.scripts.OnDragStop(overlay)
    local point = UltimateRogueUIDB.column.free.resources.point
    check(point[1] == "TOP" and point[2] == "UIParent" and point[3] == "CENTER" and point[4] == 40 and point[5] == -120,
        "drop saved to layout")
    wow.cursor = { 683, 384 }
    wow.combat = true
    overlay.scripts.OnDragStart(overlay)
    wow.cursor = { 900, 100 }
    wow.advance(0.05)
    check(bar._points[1][4] == 40 and bar._points[1][5] == -120 and not overlay.scripts.OnUpdate, "no drag in combat")
    wow.combat = false
    wow.cursor = { 683, 384 }

    -- A secure button on the screen: placed after combat, and clicks stay enabled while locked.
    local button = ns.ui.ActionButton(UIParent, { name = "UltimateRogueUIScreenButton" })
    local layout = { point = { "CENTER", "UIParent", "CENTER", 100, 0 } }
    wow.combat = true
    anchors.Screen(button, layout, "Weapons")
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
    check(p[1] == "RIGHT" and p[2] == wow.plates.nameplate2.unitFrame.healthBar and p[3] == "LEFT"
        and p[4] == -3, "right edge 3px left of the bar, on its middle")
    check(indicator.parent == wow.plates.nameplate2 and indicator.shown, "child of the plate, shown")
    check(plates.Attach(indicator, "nameplate1", "TOP", 2) and indicator._points[1][5] == 2, "above the bar")
    check(not plates.Attach(indicator, "nameplate3", "TOP") and not indicator.shown, "secret geometry: hidden, false")
    check(not plates.Attach(indicator, "nameplate9", "TOP"), "no plate: false")
    check(throws(plates.Attach, indicator, "nameplate1", "MIDDLE"), "bad side rejected")
    check(throws(plates.Attach, indicator, "nameplate1", "BOTTOM"), "under the bar is the cast bar: BOTTOM rejected")

    -- Moving a screen frame to a plate takes its overlay away.
    local pips = ns.ui.Pips(UIParent, { count = 5 })
    ns.ui.anchors.Screen(pips, { point = { "CENTER", "UIParent", "CENTER", 0, 0 } }, "Combo")
    ns.ui.anchors.SetLocked(false)
    check(overlayOf(pips).shown, "on screen: overlay")
    plates.Below(pips, "nameplate1", 1, 2)
    check(not overlayOf(pips).shown, "under a plate: no overlay")
    ns.ui.anchors.SetLocked(true)
    ns.ui.anchors.SetLocked(false)
    check(not overlayOf(pips).shown, "unlock skips frames off the screen")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

scenario("bags_trade", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    local lockpick = ns.ui.ActionButton(UIParent, { name = "UltimateRogueUILockpickBagButton" })
    local trade = ns.ui.ActionButton(UIParent, { name = "UltimateRogueUILockpickTradeButton" })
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

-- Restrictions ------------------------------------------------------------------------------------------------
-- Auras are secret in combat and, out of combat, in encounters, keys and PvP matches; aura buttons refuse the addon
-- whenever they are. These scenarios walk the transitions between those states.
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
-- The left edge of a button's icon crop: 0 in the Blizzard theme, 0.08 in minimal, 0.1 in tech; nil before a skin.
local function crop(button)
    local call = lastCall(button.icon, "SetTexCoord")
    return call and call[2]
end
-- Every AuraContainer the addon built: one per AuraIcon, one per unit in the timer list.
local function auraWidgets()
    local list = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" then list[#list + 1] = f end
    end
    return list
end
-- How many containers there are, how many aura buttons with an icon they made, and how many of those wear the crop.
-- A button without an icon, as the ones under stealth-guard's covers, draws nothing and wears no skin.
local function auraCensus(edge)
    local containers, buttons, dressed = auraWidgets(), 0, 0
    for _, container in ipairs(containers) do
        for _, button in ipairs(container.buttons) do
            if rawget(button, "icon") then
                buttons = buttons + 1
                if crop(button) == edge then dressed = dressed + 1 end
            end
        end
    end
    return #containers, buttons, dressed
end
-- Every feature on by default. Containers: the timer list's 2 (player and target), cc-portrait 1 (on the
-- body), stealth-guard 2 (the covers over Vanish and in Stealth's place). Buttons with an icon: the 8 trackers'
-- timer rows, cc-portrait 1. LIVE_BUTTONS of them are built at once even while
-- auras are locked: cc-portrait's live slot on the target.
local ALL_WIDGETS, ALL_BUTTONS, LIVE_BUTTONS = 5, 9, 1
-- Whether a fresh Sap cast on a fresh target gets a row of the timer list, hanging in its chain.
local function sapTracks()
    wow.units.target = { guid = "Creature-" .. wow.now, name = "Стражник" }
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. wow.now, 6770)
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    for _, f in ipairs(wow.all()) do
        if rawget(f, "rowKind") == "Lua" and rawget(f, "kind") == "sap" and f.shown and f.name.text == "Стражник"
            and #f.foot._points == 1 then
            return true
        end
    end
    return false
end
local function playerSounds()
    local n = 0
    for _, s in pairs(wow.auraSounds) do
        if s.sound.unitToken == "player" then n = n + 1 end
    end
    return n
end

scenario("gate_needs_and_queue", function()
    local ns = boot(nil)
    local Gate = ns.platform.Gate
    local function needs() return Gate.Allows("protected"), Gate.Allows("auraFrames"), Gate.Allows("auraRead") end
    local p, f, r = needs()
    check(p and f and r, "open world out of combat: every need met")
    check(throws(Gate.Allows, "nope") and throws(Gate.When, "nope", function() end), "unknown need rejected")
    local ran = {}
    local function mark(name) return function() ran[#ran + 1] = name end end
    Gate.When("auraRead", mark("now"))
    check(ran[1] == "now", "a met need runs at once")

    wow.restrict("PvPMatch", true)
    p, f, r = needs()
    check(p and not f and not r, "a PvP match out of combat: protected only")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    p, f, r = needs()
    check(not p and not f and not r, "combat in the match: nothing")
    Gate.When("auraFrames", mark("frames 1"))
    Gate.When("protected", mark("protected"))
    Gate.When("auraRead", function() error("queued failure") end)
    Gate.When("auraFrames", mark("frames 2"))
    local sub = Gate.OnChange(mark("heard"))
    check(#ran == 1, "everything waits")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(table.concat(ran, ",") == "now,protected,heard", "combat over: protected work, then subscribers: " .. table.concat(ran, ","))
    wow.restrict("PvPMatch", false)
    check(#ran == 3, "nothing while the restriction event dispatches")
    wow.advance(0.05)
    check(table.concat(ran, ",") == "now,protected,heard,frames 1,frames 2,heard", "match over, next frame: aura work in order: "
        .. table.concat(ran, ","))
    check(#wow.errors == 1 and wow.errors[1]:find("queued failure", 1, true), "a failure goes to the error handler, the rest runs")
    sub.Stop()

    -- A zone change can end a restriction too; PLAYER_ENTERING_WORLD opens the gate as well.
    wow.restricted = true
    Gate.When("auraRead", mark("zoned"))
    wow.restricted = false
    wow.fire("PLAYER_ENTERING_WORLD")
    check(ran[#ran] == "zoned" and #ran == 7, "PLAYER_ENTERING_WORLD drains; a stopped subscriber hears nothing")
end)

scenario("gate_aura_frames_before_login", function()
    -- A /reload out of combat inside a key: aura buttons made during ADDON_LOADED stay open until PLAYER_ENTERING_WORLD.
    wow.restrict("ChallengeMode", true)
    UltimateRogueUIDB = nil
    local ns = wow.load(h.repo)
    wow.fire("ADDON_LOADED", "UltimateRogueUI")
    local Gate = ns.platform.Gate
    check(Gate.Allows("auraFrames") and not Gate.Allows("auraRead"), "before login: aura buttons open, aura data secret")
    local widgets, buttons, dressed = auraCensus(0)
    check(widgets == ALL_WIDGETS and buttons == ALL_BUTTONS and dressed == ALL_BUTTONS,
        "every feature built and skinned at ADDON_LOADED: " .. widgets .. "/" .. buttons .. "/" .. dressed)
    local button = auraWidgets()[1].buttons[1]
    check(button, "a container made a button")
    check(not throws(function() button.icon:SetTexCoord(0, 1, 0, 1) end), "the stub leaves them open before login")
    wow.login()
    check(not Gate.Allows("auraFrames"), "logged in: the key locks aura buttons")
    check(throws(function() button.icon:SetTexCoord(0, 1, 0, 1) end), "the stub locks them at PLAYER_ENTERING_WORLD")
    ns.ui.Theme.Set("tech")
    noErrors("switching the theme inside the key")
    check(select(3, auraCensus(0.1)) == 0, "aura buttons wait for the key to end")
    wow.restrict("ChallengeMode", false)
    wow.advance(0.05)
    check(select(3, auraCensus(0.1)) == ALL_BUTTONS, "key over: every aura button in tech")
    noErrors("after the key")
end)

-- A protected feature, so its tries wait for combat to end; a plain one tries again at the gate's next event, in
-- combat too.
scenario("feature_start_fails_and_retries", function()
    local fails = 2
    local ns, log = bootWith(function(ns)
        local log = {}
        local f = ns.platform.Feature("flaky", { title = "Test flaky", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true, size = 1 },
            options = { { key = "size", kind = "range", label = "Size", min = 1, max = 3, step = 1 } }, protected = true })
        function f:OnEnable()
            log[#log + 1] = "enable"
            if fails > 0 then
                fails = fails - 1
                error("flaky start")
            end
        end
        function f:OnDisable() log[#log + 1] = "disable" end
        function f:OnSettings() log[#log + 1] = "settings" end
        return log
    end)
    local p = ns.platform
    wow.echoErrors = false
    -- ADDON_LOADED tried once, PLAYER_ENTERING_WORLD once more: one try per gate event, each cleaned up at once.
    check(table.concat(log, ",") == "enable,disable,enable,disable", "failed starts cleaned up: " .. table.concat(log, ","))
    check(#wow.errors == 2, "each failure reported")
    p.SetOption("flaky", "size", 2)
    check(#log == 4, "a feature that never started hears no settings")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#log == 4, "no try in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(log[5] == "enable" and #log == 5, "tried again after combat, and started: " .. table.concat(log, ","))
    p.SetOption("flaky", "size", 3)
    check(log[6] == "settings", "active now")
    wow.fire("PLAYER_ENTERING_WORLD")
    p.SetEnabled("flaky", true)
    check(#log == 6, "a started feature is left alone")
    p.SetEnabled("flaky", false)
    check(log[7] == "disable" and #log == 7, "disabled once")
end)

scenario("feature_disable_cleans_up_a_failed_start", function()
    local cleanupFails = 1
    local ns, log = bootWith(function(ns)
        local log = {}
        local f = ns.platform.Feature("broken", { title = "Test broken", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = false } })
        function f:OnEnable()
            log[#log + 1] = "enable"
            error("broken start")
        end
        function f:OnDisable()
            log[#log + 1] = "disable"
            if cleanupFails > 0 then
                cleanupFails = cleanupFails - 1
                error("broken cleanup")
            end
        end
        function f:OnSettings() log[#log + 1] = "settings" end
        return log
    end)
    local p = ns.platform
    wow.echoErrors = false
    p.SetEnabled("broken", true)
    check(table.concat(log, ",") == "enable,disable", "start failed, its cleanup too")
    p.SetEnabled("broken", false)
    check(table.concat(log, ",") == "enable,disable,disable", "disabling a feature that never started still cleans up")
    wow.fire("PLAYER_ENTERING_WORLD")
    check(#log == 3, "off and clean: no more tries")
    check(#wow.errors == 2, "both failures reported")
end)

scenario("theme_switch_while_auras_secret", function()
    local ns = boot(nil)
    local w = buildAll(ns)
    wow.restrict("PvPMatch", true)
    check(throws(function() w.slot.buttons[1].icon:SetTexCoord(0, 1, 0, 1) end),
        "the stub locks aura buttons out of combat while auras are secret")
    local before = #w.slot.buttons[1].icon.calls
    ns.ui.Theme.Set("minimal")
    ns.ui.Theme.Set("tech")
    noErrors("switching themes in a PvP match")
    check(crop(w.slot.buttons[1]) == 0 and #w.slot.buttons[1].icon.calls == before, "aura buttons untouched meanwhile")
    check(w.bar.text.font[1] == "Fonts\\ARIALN.TTF" and crop(w.button) == 0.1, "plain and secure widgets restyled at once")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    for _, name in ipairs({ "slot", "big", "row", "cc" }) do
        for _, b in ipairs(w[name].buttons) do check(crop(b) == 0.1, name .. " button in the tech look") end
    end
    local coords = 0
    for _, call in ipairs(w.slot.buttons[1].icon.calls) do if call[1] == "SetTexCoord" then coords = coords + 1 end end
    check(coords == 2, "two theme changes meanwhile, one skin after: " .. coords)
end)

scenario("aura_widgets_built_while_auras_secret", function()
    local ns = boot(nil)
    wow.restrict("Encounter", true)
    local w = buildAll(ns)
    noErrors("building aura widgets in an encounter")
    check(#w.slot.buttons == 0 and #w.row.buttons == 0, "no aura buttons yet")
    check(w.slot.width == 32 and w.row.width == 6 * 32 + 5 * 2 and w.big.width == 56, "the widgets have their size already")
    w.slot:SetUnit("focus")
    w.cc:SetCandidate({ isFromPlayerOrPlayerPet = true })
    check(next(w.slot.container.slots) == nil, "no slot yet")
    wow.restrict("Encounter", false)
    check(#w.slot.buttons == 0, "nothing while the event dispatches")
    wow.advance(0.05)
    noErrors("after the encounter")
    checkAuraButtons(w.slot, 1)
    checkAuraButtons(w.row, 10)
    check(w.slot.container.unit == "focus" and w.slot.container.slots.UltimateRogueUI.candidate.includeSpellIDs[6774],
        "built for the unit wished last, with its spellIDs")
    check(w.cc.container.slots.UltimateRogueUI.candidate.isFromPlayerOrPlayerPet == true, "and with the candidate wished last")
    local b = w.slot.buttons[1]
    check(b._points[1][1] == "ALL" and b._points[1][2] == w.slot, "the slot's button covers its widget")
    check(crop(b) == 0 and crop(w.row.buttons[10]) == 0, "skinned in the current theme")
end)

scenario("reload_in_combat_in_encounter", function()
    wow.combat = true
    wow.restrict("Encounter", true)
    local ns = boot(nil)
    check(#auraWidgets() == ALL_WIDGETS and select(2, auraCensus(0)) == LIVE_BUTTONS,
        "features start in combat, their aura buttons wait but the live slot's")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("when the pull ends inside the encounter")
    local widgets, buttons = auraCensus(0)
    check(widgets == ALL_WIDGETS and buttons == LIVE_BUTTONS,
        "features started, their aura buttons wait but the live slot's: " .. widgets .. "/" .. buttons)
    check(playerSounds() == 5, "fall-off sounds registered out of combat")
    wow.restrict("Encounter", false)
    wow.advance(0.05)
    noErrors("after the encounter")
    local dressed
    widgets, buttons, dressed = auraCensus(0)
    check(widgets == ALL_WIDGETS and buttons == ALL_BUTTONS and dressed == ALL_BUTTONS,
        "every aura button built and skinned: " .. widgets .. "/" .. buttons .. "/" .. dressed)
    local cc
    for _, container in ipairs(auraWidgets()) do
        if container.slots.UltimateRogueUI and container.slots.UltimateRogueUI.filter == "HARMFUL|CROWD_CONTROL"
            and container.parent.parent ~= TargetFrame then cc = container.parent end
    end
    check(cc and not cc.shown, "cc-portrait's body icon waits for a target with a plate")
    check(sapTracks(), "Sap tracks a cast")
    for _, id in ipairs({ "trackers", "sap", "cc-portrait", "stealth-guard", "weapons" }) do
        ns.platform.SetEnabled(id, false)
        ns.platform.SetEnabled(id, true)
    end
    check(#auraWidgets() == ALL_WIDGETS and select(2, auraCensus(0)) == ALL_BUTTONS, "toggling builds nothing twice")
    check(playerSounds() == 5, "sounds replaced, not added")
    noErrors("toggling after the encounter")
end)

scenario("combat_ends_inside_encounter", function()
    local ns = boot(nil)
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    ns.ui.Theme.Set("tech")
    wow.restrict("Encounter", true)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("combat over, encounter on")
    check(select(3, auraCensus(0.1)) == 0, "aura buttons keep waiting")
    wow.restrict("Encounter", false)
    wow.advance(0.05)
    check(select(3, auraCensus(0.1)) == ALL_BUTTONS, "encounter over: every aura button in tech")
    noErrors("after the encounter")
end)

scenario("reload_out_of_combat", function()
    boot(nil)
    local widgets, buttons, dressed = auraCensus(0)
    check(widgets == ALL_WIDGETS and buttons == ALL_BUTTONS and dressed == ALL_BUTTONS,
        "every aura button built and skinned at once: " .. widgets .. "/" .. buttons .. "/" .. dressed)
    check(sapTracks() and playerSounds() == 5, "Sap tracks, sounds registered")
    noErrors("after a /reload out of combat")
end)

-- A /reload or a relog mid-fight: every feature that moves no secure frame itself shows at once, in combat, and
-- the protected parts follow once combat ends. (Until this change nothing started before combat ended.)
scenario("reload_in_open_world_combat", function()
    wow.combat = true
    local ns = boot(nil)
    noErrors("in combat")
    local parts = ns.ui.anchors.Column.Parts()
    local resources = parts.resources
    check(resources and resources:IsVisible() and wow.rect(resources) ~= nil,
        "energy and combo points stand under the character at once")
    check(parts.timers and wow.rect(parts.timers) ~= nil, "the timer list stands in the column at once")
    check(sapTracks(), "Sap tracks a cast in combat")
    check(#auraWidgets() == ALL_WIDGETS and select(2, auraCensus(0)) == LIVE_BUTTONS,
        "aura containers are made, their buttons but the live slot's wait for combat to end")
    check(parts.weapons == nil and UltimateRogueUIWeaponsMainHand == nil, "the poison buttons wait for combat to end")
    check(playerSounds() == 0, "aura sounds wait for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    local widgets, buttons, dressed = auraCensus(0)
    check(widgets == ALL_WIDGETS and buttons == ALL_BUTTONS and dressed == ALL_BUTTONS,
        "every aura button built and skinned after combat: " .. widgets .. "/" .. buttons .. "/" .. dressed)
    parts = ns.ui.anchors.Column.Parts()
    check(parts.weapons and wow.rect(parts.weapons) ~= nil and UltimateRogueUIWeaponsMainHand ~= nil,
        "the poison buttons stand in the column after combat")
    check(sapTracks() and playerSounds() == 5, "Sap tracks, sounds registered")
    noErrors("after combat")
end)
