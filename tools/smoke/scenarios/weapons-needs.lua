-- Scenarios for what features/weapons says when a weapon needs a coat: the edge on its button, the warning on screen
-- with one sound for both hands, the reminder at a ready check and on entering an instance, the coat key, the
-- off hand without a weapon.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local INSTANT, DEADLY, STONE = 8928, 8985, 12404
local DAGGER = Enum.ItemWeaponSubclass.Dagger
-- bags: the items in the first bag; poisons and a stone by default.
local function world(opts)
    opts = opts or {}
    wow.weapons[16] = DAGGER
    if opts.offHand ~= false then wow.weapons[17] = DAGGER end
    wow.bags[0] = opts.bags or { INSTANT, INSTANT, DEADLY, STONE }
    wow.itemNames[INSTANT] = "Instant Poison VI"
    wow.itemNames[DEADLY] = "Deadly Poison IV"
    wow.itemNames[STONE] = "Dense Sharpening Stone"
    wow.itemSpells[STONE] = 16138
    wow.enchantSecret = false
    return boot({ version = 1, theme = opts.theme or "blizzard", locked = true,
        features = { weapons = { choice = opts.choice or {} } } })
end
local function coat(id, ms, charges)
    return { kind = Enum.ItemEnchantType.Imbue, id = id, ms = ms, charges = charges }
end
local function stone(ms) return { kind = Enum.ItemEnchantType.Temporary, id = 1643, ms = ms } end
local function edgeOf(button)
    for _, child in ipairs(button.children) do
        if child.sides then return child end
    end
end
local function pulseOf(button)
    for _, child in ipairs(edgeOf(button).children) do
        if child.objType == "AnimationGroup" then return child end
    end
end
local function same(color, r, g, b) return color[1] == r and color[2] == g and color[3] == b end
local function toneOf(button)
    local edge = edgeOf(button)
    if not edge.shown then return nil end
    local tone = edge.tone
    check(same(edge.sides[1].color, h.ns.ui.Theme.ToneColor(tone)), "the edge in the theme's " .. tone .. " color")
    return tone
end

scenario("weapons_edge_bare_low_and_fine", function()
    local ns = world({ choice = { [16] = "deadly" } })
    local mh, buff, oh = UltimateRogueUIWeaponsMainHand, UltimateRogueUIWeaponsMainHandBuff, UltimateRogueUIWeaponsOffHand
    check(toneOf(mh) == "bad" and pulseOf(mh):IsPlaying(), "a bare dagger: a pulsing edge in the bad tone")
    check(toneOf(oh) == "bad", "poisons in the bags and none chosen: the bare off hand asks too")
    check(toneOf(buff) == "bad" and not pulseOf(buff):IsPlaying(), "a stone carried and not on: a still edge")
    wow.enchants[16] = { source = "item", rows = { coat(627, 30 * 60000, 60), stone(30 * 60000) } }
    wow.tick("weapons")
    check(toneOf(mh) == nil and not pulseOf(mh):IsPlaying() and toneOf(buff) == nil, "coated: no edge")
    wow.enchants[16].rows[1].ms = 150000
    wow.tick("weapons")
    check(toneOf(mh) == "warn" and not pulseOf(mh):IsPlaying(), "under 3 min: a still edge in the warn tone")
    wow.enchantSecret = "combat"
    wow.combat = true
    wow.tick("weapons")
    check(toneOf(mh) == "warn", "the edge holds in combat, where the time reads secret")
    wow.combat = false
    wow.enchantSecret = false
    wow.enchants[16].rows[1].ms = 30 * 60000
    wow.tick("weapons")
    check(toneOf(mh) == nil, "coated again: the edge goes")
    ns.ui.Theme.Set("tech")
    ns.ui.Theme.SetAnimated(false)
    wow.enchants[16].rows = { stone(30 * 60000) }
    wow.tick("weapons")
    check(toneOf(mh) == "bad" and not pulseOf(mh):IsPlaying(), "animations off: the edge stays still")
    wow.weapons[16] = nil
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
    check(toneOf(mh) == nil and toneOf(buff) == nil, "no weapon: nothing to coat, no edge")
    noErrors("edges")
end)

scenario("weapons_edge_needs_poisons_to_ask", function()
    world({ bags = {} })
    check(toneOf(UltimateRogueUIWeaponsMainHand) == nil and toneOf(UltimateRogueUIWeaponsMainHandBuff) == nil,
        "no poison and no stone yet, as before level 20: no edge")
    noErrors("no poisons")
end)

scenario("weapons_warning_on_screen_one_sound", function()
    world({ choice = { [16] = "deadly", [17] = "instant" }, bags = { INSTANT, DEADLY } })
    wow.enchants[16] = { source = "item", rows = { coat(627, 30 * 60000) } }
    wow.enchants[17] = { source = "item", rows = { coat(625, 30 * 60000) } }
    wow.tick("weapons")
    check(#wow.screen == 0 and #wow.sounds == 0, "plenty of time: quiet")
    local printed = #wow.printed
    wow.enchants[16].rows[1].ms, wow.enchants[17].rows[1].ms = 150000, 148000
    wow.tick("weapons")
    check(#wow.printed == printed + 2 and #wow.screen == 2, "a warning per hand, in chat and on screen")
    local line = wow.screen[1]
    check(line.text == "Deadly Poison IV on your main hand wears off in 3 min."
        and same({ line.r, line.g, line.b }, h.ns.ui.Theme.ToneColor("warn")), "on screen in the warn tone: " .. line.text)
    check(#wow.sounds == 1, "both hands at once: one sound")
    wow.now = wow.now + 20
    wow.enchants[17].rows = {}
    wow.tick("weapons")
    wow.now = wow.now + 2
    wow.tick("weapons")
    line = wow.screen[#wow.screen]
    check(line.text == "Instant Poison VI on your off hand has worn off."
        and same({ line.r, line.g, line.b }, h.ns.ui.Theme.ToneColor("bad")), "gone, in the bad tone: " .. line.text)
    check(#wow.sounds == 2, "a later warning has its own sound")
    noErrors("screen")
end)

scenario("weapons_reminder_ready_check_and_instance", function()
    world({ choice = { [16] = "deadly", [17] = "instant" }, bags = { INSTANT, DEADLY } })
    wow.enchants[16] = { source = "item", rows = { coat(627, 8 * 60000) } }
    wow.tick("weapons")
    check(#wow.screen == 0, "8 min left: no warning yet")
    wow.fire("READY_CHECK", "Leader", 35)
    check(#wow.screen == 1 and #wow.sounds == 1, "a ready check: one warning, one sound")
    local line = wow.screen[1]
    check(line.text == "Deadly Poison IV on your main hand ends in 8 min. No poison on your off hand."
        and same({ line.r, line.g, line.b }, h.ns.ui.Theme.ToneColor("bad")), "names every coat: " .. line.text)
    check(wow.printed[#wow.printed] == "Ultimate Rogue UI: " .. line.text, "and in chat")
    wow.enchants[16].rows[1].ms = 25 * 60000
    wow.enchants[17] = { source = "item", rows = { coat(625, 25 * 60000) } }
    wow.tick("weapons")
    wow.fire("READY_CHECK", "Leader", 35)
    check(#wow.screen == 1, "every coat with 10 min or more: nothing to say")
    wow.enchants[17] = nil
    wow.tick("weapons")
    wow.now = wow.now + 5
    wow.tick("weapons")
    local warned = #wow.screen
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.now = wow.now + 10
    wow.tick("weapons")
    check(#wow.screen == warned, "the open world: no reminder")
    wow.instanceType = "party"
    wow.fire("LOADING_SCREEN_ENABLED")
    wow.fire("LOADING_SCREEN_DISABLED")
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.tick("weapons")
    check(#wow.screen == warned, "not during the quiet after the loading screen")
    wow.now = wow.now + 5
    wow.tick("weapons")
    check(#wow.screen == warned + 1 and wow.screen[#wow.screen].text == "No poison on your off hand.",
        "a dungeon: the reminder once the quiet ends")
    wow.now = wow.now + 5
    wow.tick("weapons")
    check(#wow.screen == warned + 1, "once per entry")
    noErrors("reminder")
end)

-- A press of the coat key: what the key's secure click would put on, and where.
local function press(action)
    local key = UltimateRogueUIWeaponsCoat
    key.scripts.PreClick(key, "LeftButton", false)
    local kind, resolved = wow.resolve(key, "LeftButton")
    if action then action() end
    key.scripts.PostClick(key, "LeftButton", false)
    return kind == "item" and resolved.item, resolved.targetSlot
end

scenario("weapons_coat_key", function()
    world({ choice = { [16] = "deadly", [17] = "instant" } })
    local key = UltimateRogueUIWeaponsCoat
    check(key.protected and not key.shown and key.attributes.useOnKeyDown == false, "a hidden secure button")
    check(_G["BINDING_NAME_CLICK UltimateRogueUIWeaponsCoat:LeftButton"] == "Coat weapons", "Key Bindings calls it Coat weapons")
    local item, slot = press()
    check(item == "item:" .. DEADLY and slot == 16, "first the main hand's poison")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11356)
    check(UltimateRogueUIDB.features.weapons.applied[16] == DEADLY, "the key's coat counts as Ultimate Rogue UI's")
    wow.enchants[16] = { source = "item", rows = { coat(627, 30 * 60000) } }
    wow.tick("weapons")
    item, slot = press()
    check(item == "item:" .. INSTANT and slot == 17, "then the off hand's poison")
    wow.enchants[17] = { source = "item", rows = { coat(625, 30 * 60000) } }
    wow.tick("weapons")
    item, slot = press()
    check(item == "Dense Sharpening Stone" and slot == 16, "then a stone, by name")
    wow.enchants[16].rows[2] = stone(30 * 60000)
    wow.enchants[17].rows[2] = stone(30 * 60000)
    wow.tick("weapons")
    local printed = #wow.printed
    item = press()
    check(not item and wow.printed[printed + 1] == "Ultimate Rogue UI: no weapon needs a coat you carry.", "all coated: nothing")
    -- The game's "Replace?" for the coat the key puts on, over a lower rank of the same.
    local over = { ["item:" .. INSTANT] = { "Instant Poison V", "Instant Poison VI" },
        ["item:" .. DEADLY] = { "Deadly Poison III", "Deadly Poison IV" },
        ["Dense Sharpening Stone"] = { "Sharpened (+6 Damage)", "Sharpened (+8 Damage)" } }
    local function prompt() wow.fire("REPLACE_ENCHANT", unpack(over[key.attributes.item])) end
    wow.enchants[17].rows[1].ms = 60000
    wow.tick("weapons")
    item, slot = press(prompt)
    check(item == "item:" .. INSTANT and slot == 17 and wow.replaced == 1, "a low poison: recoated, Replace? answered")
    wow.replaced = 0
    wow.combat = true
    local order = {}
    for i = 1, 5 do
        item, slot = press(prompt)
        order[i] = slot .. ":" .. item
    end
    check(table.concat(order, " ") == "17:item:8928 16:Dense Sharpening Stone 17:Dense Sharpening Stone "
        .. "16:item:8985 17:item:8928", "in combat each press goes on to the next coat: " .. table.concat(order, " "))
    check(wow.replaced == 3, "Replace? answered for each poison, never over a stone")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    item, slot = press()
    check(item == "item:" .. INSTANT and slot == 17, "after combat it points at the coat needed again")
    h.ns.platform.SetEnabled("weapons", false)
    check(next(key.attributes) == nil, "the feature off: the key carries nothing, not even what a press set")
    check(not press(), "and a press does nothing")
    noErrors("coat key")
end)

scenario("weapons_coat_key_from_the_start_in_combat", function()
    world({ choice = { [16] = "deadly" }, offHand = false })
    wow.enchants[16] = { source = "item", rows = { coat(627, 30 * 60000), stone(30 * 60000) } }
    wow.tick("weapons")
    wow.combat = true
    local first, firstSlot = press()
    local second, secondSlot = press()
    check(first == "item:" .. DEADLY and firstSlot == 16 and second == "Dense Sharpening Stone" and secondSlot == 16,
        "nothing needed at the pull: the first press recoats the main hand, then its stone; no off hand")
    noErrors("combat start")
end)

scenario("weapons_off_hand_without_weapon", function()
    world({ choice = { [17] = "deadly" }, offHand = false })
    local oh, buff = UltimateRogueUIWeaponsOffHand, UltimateRogueUIWeaponsOffHandBuff
    check(not oh.shown and not buff.shown, "no off-hand weapon: its buttons hide")
    check(wow.resolve(oh, "LeftButton") == nil and wow.resolve(buff, "LeftButton") == nil, "and bind nothing")
    wow.weapons[17] = DAGGER
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 17, false)
    local kind, resolved = wow.resolve(oh, "LeftButton")
    check(oh.shown and buff.shown and kind == "item" and resolved.item == "item:" .. DEADLY and resolved.targetSlot == 17,
        "a dagger in the off hand: the buttons come back with the saved poison")
    wow.combat = true
    wow.weapons[17] = nil
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
    check(oh.shown, "in combat the buttons wait")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not oh.shown and wow.resolve(oh, "LeftButton") == nil, "after combat they hide and unbind")
    noErrors("off hand")
end)

-- The main hand's chosen poison ran out: the key goes on to the coats the player still carries.
scenario("weapons_coat_key_skips_a_poison_run_out", function()
    world({ choice = { [16] = "deadly", [17] = "instant" }, bags = { INSTANT, STONE } })
    local item, slot = press()
    check(item == "item:" .. INSTANT and slot == 17, "no Deadly Poison left: the off hand's poison first: "
        .. tostring(item))
    wow.enchants[17] = { source = "item", rows = { coat(625, 30 * 60000) } }
    wow.tick("weapons")
    item, slot = press()
    check(item == "Dense Sharpening Stone" and slot == 16, "then the stone: " .. tostring(item))
    noErrors("a poison run out")
end)

-- With both warnings off a coat that warned low and was renewed needs nothing: no edge, and the key leaves it alone.
scenario("weapons_warnings_off_forget_a_low_coat", function()
    local ns = world({ choice = { [16] = "deadly" }, bags = { DEADLY }, offHand = false })
    wow.enchants[16] = { source = "item", rows = { coat(627, 150000) } }
    wow.tick("weapons")
    check(toneOf(UltimateRogueUIWeaponsMainHand) == "warn", "under 3 min: the warn edge")
    ns.platform.SetOption("weapons", "warnMinutes", 0)
    ns.platform.SetOption("weapons", "warnCharges", 0)
    wow.enchants[16].rows[1].ms = 30 * 60000
    wow.tick("weapons")
    check(toneOf(UltimateRogueUIWeaponsMainHand) == nil, "renewed with the warnings off: no edge")
    check(not press(), "and the key has nothing to put on")
    noErrors("warnings off")
end)

-- Out of the dungeon before its reminder came: none in the open world.
scenario("weapons_reminder_stays_in_the_instance", function()
    world({ choice = { [16] = "deadly" }, bags = { DEADLY }, offHand = false })
    wow.tick("weapons")
    local warned = #wow.screen
    local function enter(kind)
        wow.instanceType = kind
        wow.fire("LOADING_SCREEN_ENABLED")
        wow.fire("LOADING_SCREEN_DISABLED")
        wow.fire("PLAYER_ENTERING_WORLD", false, false)
    end
    enter("party")
    wow.now = wow.now + 2
    enter("none")
    wow.now = wow.now + 10
    wow.tick("weapons")
    check(#wow.screen == warned, "left the dungeon at once: no reminder outside")
    noErrors("left early")
end)
