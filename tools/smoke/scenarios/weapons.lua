-- Scenarios for features/weapons and features/lockpick.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local overlayOf = h.overlayOf

-- features/weapons --------------------------------------------------------------------------------------
local INSTANT, DEADLY, STONE = 8928, 8985, 12404
local function weaponsWorld(saved)
    wow.bags[0] = { INSTANT, INSTANT, DEADLY }
    wow.bags[1] = { STONE }
    wow.itemNames[INSTANT] = "Instant Poison VI"
    wow.itemNames[DEADLY] = "Deadly Poison IV"
    wow.itemNames[STONE] = "Dense Sharpening Stone"
    wow.itemSpells[STONE] = 16138
    return boot(saved)
end
local function hands() return UltimateRogueUIWeaponsMainHand, UltimateRogueUIWeaponsOffHand end
local function lastMenu() return wow.menus[#wow.menus] end

for _, theme in ipairs({ "blizzard", "minimal", "tech" }) do
    scenario("weapons_enable_" .. theme, function()
        weaponsWorld({ version = 1, theme = theme, locked = false, features = {} })
        noErrors("enable")
        local mh, oh = hands()
        check(mh and oh and mh.protected and oh.protected, "two named secure buttons")
        local frame = mh.parent
        local column = h.column()
        check(frame == oh.parent and frame.parent == h.box("weapons"),
            "both on one frame, unlocked in its box in the column under the character")
        local left, bottom = wow.rect(frame)
        local cl, cb, cw, ch = wow.rect(column)
        check(left > cl + cw and bottom + frame.height <= cb + ch, "right of the column, at its top")
        check(not overlayOf(frame) and h.screenFrame("Poisons & Buffs") == h.box("weapons"),
            "no mover of its own: its box carries it")
        check(mh.width == 36 and frame.width == 2 * (36 + 27) + 20 and frame.height == 36 + 14,
            "the buttons and the time under them")
        check(mh.icon.texture == 136518 and mh.count.text == nil,
            "no choice: the hand's empty slot as in the character window, no question mark, no count")
        check(next(mh.attributes) == nil and next(oh.attributes) == nil, "no choice: no attributes")
        check(not oh.shown and not UltimateRogueUIWeaponsOffHandBuff.shown, "no off-hand weapon: no off-hand buttons")
        local buttons = 0
        for _, child in ipairs(frame.children) do
            if child.protected and child.objType == "Button" and child.shown then buttons = buttons + 1 end
            check(not child.container, "no duplicate enchant display")
        end
        check(buttons == 2 and UltimateRogueUIWeaponsMainHandBuff.width == 27 and UltimateRogueUIWeaponsOffHandBuff.width == 27
            and UltimateRogueUIWeaponsCoat.parent == frame and not UltimateRogueUIWeaponsCoat.shown,
            "a large weapon and a smaller buff per hand, and the hidden coat key")
        check(wow.liveTickers("weapons") == 1, "one warning ticker")
    end)
end

-- The owner saw two red question marks under the energy bar: these buttons, with nothing chosen.
scenario("weapons_icon_never_a_question_mark", function()
    weaponsWorld(nil)
    local mh, oh = hands()
    check(mh.icon.texture == 136518 and oh.icon.texture == 136524, "nothing chosen: the empty hands")
    local icon = C_Item.GetItemIconByID
    C_Item.GetItemIconByID = function() return nil end
    wow.click(mh, "RightButton")
    lastMenu().root.elements[1].args[2]()
    check(mh.icon.texture == 136518, "an item whose icon the client has not loaded: still the empty hand")
    C_Item.GetItemIconByID = icon
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.icon.texture == 136518, "a choice alone is not an applied poison")
    for _, f in ipairs(wow.all()) do check(f.texture ~= 134400, "no question mark anywhere") end
    noErrors("with nothing chosen")
end)

scenario("weapons_menu_choose", function()
    weaponsWorld(nil)
    local mh, oh = hands()
    wow.click(mh, "RightButton")
    check(#wow.menus == 1, "right click opens one menu, on release only")
    local root = lastMenu().root
    check(#root.elements == 2, "a family per poison in the bags, one rank each: " .. #root.elements)
    check(root.elements[1].text == "Instant Poison, best rank (2)" and root.elements[2].text == "Deadly Poison, best rank (1)",
        "families with counts: " .. root.elements[1].text)
    check(root.elements[1].kind == "radio" and root.elements[1].args[1]() == false, "nothing chosen yet")
    root.elements[2].args[2]()
    check(UltimateRogueUIDB.features.weapons.choice[16] == "deadly", "the family saved by slot")
    check(mh.attributes.type1 == "item" and mh.attributes.item1 == "item:" .. DEADLY and mh.attributes["target-slot1"] == 16,
        "left click applies the choice to slot 16")
    local leftType, left = wow.resolve(mh, "LeftButton")
    check(leftType == "item" and left.item == "item:8985" and left.targetSlot == 16, "left click resolves to the item")
    local rightType = wow.resolve(mh, "RightButton")
    check(rightType == nil, "right click resolves to no action")
    check(mh.icon.texture == 136518 and mh.count.text == 1, "bare hand and bag count")
    check(next(oh.attributes) == nil, "off hand untouched")
    wow.click(mh, "RightButton")
    check(lastMenu().root.elements[2].args[1]() == true, "the menu marks the choice")
    noErrors("menu")
end)

scenario("weapons_menu_edges", function()
    weaponsWorld(nil)
    local mh = hands()
    wow.combat = true
    wow.click(mh, "RightButton")
    check(#wow.menus == 0, "no menu in combat")
    wow.combat = false
    wow.bags = {}
    wow.click(mh, "RightButton")
    check(#wow.menus == 0 and wow.printed[#wow.printed]:find("no poisons"), "empty bags: a chat line, no menu")
    noErrors("edges")
end)

scenario("weapons_bags_change", function()
    weaponsWorld({ version = 1, theme = "blizzard", locked = true, features = { weapons = { choice = { [16] = INSTANT } } } })
    local mh = hands()
    check(mh.attributes.item1 == "item:" .. INSTANT and mh.count.text == 2, "saved choice applied on login")
    wow.bags[2] = { INSTANT }
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.count.text == 3, "count follows the bags")
    wow.combat = true
    wow.bags[2] = nil
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.count.text == 2, "count follows the bags in combat too")
    noErrors("bags")
end)

scenario("weapons_applied", function()
    wow.weapons[17] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    local mh, oh = hands()
    wow.click(mh, "RightButton"); lastMenu().root.elements[2].args[2]()
    oh = UltimateRogueUIWeaponsOffHandBuff
    local applied = UltimateRogueUIDB.features.weapons.applied
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11356)
    check(applied[16] == nil, "a cast with no click before it is not ours")
    wow.click(mh, "LeftButton")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11340)
    check(applied[16] == nil, "another poison's spell does not count")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", wow.secret("spell"))
    check(applied[16] == nil, "a secret spell is ignored")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11356)
    check(applied[16] == DEADLY, "deadly remembered on the main hand")
    wow.click(oh, "LeftButton")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 16138)
    check(UltimateRogueUIDB.features.weapons.buffApplied[17] == STONE and applied[16] == DEADLY, "the stone's item spell counts for the off hand")
    noErrors("applied")
end)

scenario("weapons_warning", function()
    local ns = weaponsWorld(nil)
    local mh = hands()
    wow.click(mh, "RightButton"); lastMenu().root.elements[2].args[2]()
    wow.click(mh, "LeftButton")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11356)
    local printed = #wow.printed
    wow.enchants[16] = { ms = 30 * 60000, source = "item" }
    wow.tick("weapons")
    check(#wow.printed == printed and #wow.sounds == 0, "plenty of time: quiet")
    wow.enchants[16].ms = 150000
    wow.tick("weapons")
    check(#wow.printed == printed + 1 and #wow.sounds == 1, "under 3 min: one line and one sound")
    local line = wow.printed[#wow.printed]
    check(line == "Ultimate Rogue UI: Deadly Poison IV on your main hand wears off in 3 min.", "line: " .. line)
    check(wow.sounds[1].file == 567458, "the chosen sound")
    wow.tick("weapons")
    check(#wow.printed == printed + 1, "once per enchantment")
    wow.enchants[16].ms = 29 * 60000
    wow.tick("weapons")
    wow.enchants[16].ms = 60000
    wow.tick("weapons")
    check(#wow.printed == printed + 2, "reapplied: warns again")
    wow.enchants[16] = nil
    wow.enchants[17] = { ms = 100000, source = "paperdoll" }
    wow.tick("weapons")
    check(wow.printed[#wow.printed] == "Ultimate Rogue UI: Instant Poison VI on your off hand wears off in 2 min.", "paper doll fallback identifies poison")
    local n = #wow.printed
    wow.enchants[16] = { ms = 60000, source = "item" }
    wow.combat = true
    wow.tick("weapons")
    check(#wow.printed == n, "nothing while the whole read is secret in combat")
    wow.combat = false
    wow.enchantSecret = true
    wow.tick("weapons")
    check(#wow.printed == n, "secret values are skipped")
    wow.enchantSecret = "combat"
    wow.enchants[17] = nil
    ns.platform.SetOption("weapons", "warnMinutes", 0)
    wow.tick("weapons")
    check(#wow.printed == n, "0 minutes: no warning")
    ns.platform.SetOption("weapons", "warnMinutes", 3)
    ns.platform.SetOption("weapons", "sound", false)
    local sounds = #wow.sounds
    -- Past the time warnings share a sound, so only the setting keeps these quiet: the main hand runs low, and the
    -- off hand's coat, gone since the paper doll read, is announced.
    wow.now = wow.now + 20
    wow.tick("weapons")
    check(#wow.printed == n + 2 and #wow.sounds == sounds, "sound off: the lines only")
    noErrors("warning")
end)

scenario("weapons_four_live_slots", function()
    wow.weapons[16], wow.weapons[17] = Enum.ItemWeaponSubclass.Dagger, Enum.ItemWeaponSubclass.Sword1H
    weaponsWorld(nil)
    local mh, oh = hands()
    local small, other = UltimateRogueUIWeaponsMainHandBuff, UltimateRogueUIWeaponsOffHandBuff
    check(mh.icon.texture == 2000016 and oh.icon.texture == 2000017, "equipped weapon art before application")
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 240, ms = 1800000 }
    local stone = { kind = Enum.ItemEnchantType.Temporary, id = 1, icon = 1000000 + STONE, ms = 60000 }
    wow.enchants[16] = { source = "item", rows = { stone, poison } }
    wow.enchants[17] = { source = "item", rows = {
        { kind = Enum.ItemEnchantType.Imbue, id = 625, charges = 80, ms = 1200000 },
        { kind = Enum.ItemEnchantType.Temporary, id = 2, icon = 1003829, ms = 900000 },
    } }
    wow.fire("WEAPON_SLOT_CHANGED")
    check(mh.icon.texture == 1000000 + DEADLY and mh.count.text == 240, "poison replaces weapon, with charges")
    check(oh.icon.texture == 1000000 + INSTANT and oh.count.text == 80, "independent off-hand poison")
    check(small.icon.texture == stone.icon and other.icon.texture == 1003829, "live buffs even without a menu click")
    local function timer(button)
        for _, child in ipairs(button.children) do
            if child.objType == "FontString" then return child.text end
        end
    end
    check(timer(mh) == "30m" and timer(small) == "60s" and timer(oh) == "20m" and timer(other) == "15m", "four timers")
    check(#wow.sounds == 1 and wow.printed[#wow.printed]:find("Weapon buff on your main hand"), "only the stone is low")
    wow.combat = true
    wow.now = wow.now + 5
    wow.tick("weapons")
    check(timer(small) == "55s" and mh.count.text == 240, "secret read keeps last charges and advances the timer")
    wow.combat = false
    poison.ms = 90000
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.tick("weapons")
    check(#wow.screen == 2 and wow.printed[#wow.printed]:find("Deadly Poison IV"), "one warning per effect")
    check(#wow.sounds == 1, "warnings 5 seconds apart share one sound")
    wow.enchants[16].rows = { stone }
    wow.tick("weapons")
    check(mh.icon.texture == 2000016 and not timer(mh) and timer(small), "poison ends independently")
    noErrors("four live slots")
end)

scenario("weapons_auto_and_oil", function()
    local elemental, weight, oil = 18262, 12643, 3829
    wow.weapons[16], wow.weapons[17] = Enum.ItemWeaponSubclass.Dagger, Enum.ItemWeaponSubclass.Mace1H
    wow.bags[2] = { weight, elemental, 2862, 3239, oil, 23122 }
    wow.itemNames[oil] = "Frost Oil"
    weaponsWorld(nil)
    local main, off = UltimateRogueUIWeaponsMainHandBuff, UltimateRogueUIWeaponsOffHandBuff
    check(main.attributes.item1 == "Dense Sharpening Stone" and off.attributes.item1 == "item:12643",
        "the strongest stone that fits, by name when the client knows it, over Elemental")
    wow.click(main, "RightButton")
    local menu = lastMenu().root.elements
    check(menu[1].args[1]() and #menu == 6, "auto, four sharp stones and oil, no weightstones")
    check(menu[4].text:find("18262") and menu[5].text:find("23122"), "Elemental and Consecrated fit a dagger")
    check(menu[6].text == "Frost Oil (1)", "available oil")
    menu[6].args[2]()
    local kind, action = wow.resolve(main, "LeftButton")
    check(kind == "item" and action.item == "Frost Oil" and action.targetSlot == 16, "oil targets main hand")
    wow.bags[2] = { 2862, oil }
    wow.fire("BAG_UPDATE_DELAYED")
    check(main.attributes.item1 == "Frost Oil" and not wow.resolve(off, "LeftButton"), "oil persists, missing stone disarmed")
    wow.click(main, "RightButton")
    lastMenu().root.elements[1].args[2]()
    check(main.attributes.item1 == "Dense Sharpening Stone", "back to auto uses Dense")
    wow.combat = true
    wow.bags[1], wow.bags[2] = nil, { elemental, weight }
    wow.fire("BAG_UPDATE_DELAYED")
    check(main.attributes.item1 == "Dense Sharpening Stone", "binding frozen through combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(main.attributes.item1 == "item:18262", "Elemental when no damage stone fits")
    wow.click(off, "RightButton")
    check(lastMenu().root.elements[3].text:find("18262"), "Elemental fits a mace too")
    wow.weapons[16] = Enum.ItemWeaponSubclass.Mace1H
    wow.fire("PLAYER_EQUIPMENT_CHANGED", 16)
    check(main.attributes.item1 == "item:12643", "switch to blunt weapon: the weightstone over Elemental")
    noErrors("stone selection")
end)

-- A stone left in the old combined field gives way to one picked later in the stone field.
scenario("weapons_old_stone_choice_keeps_a_newer_one", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Sword1H
    weaponsWorld({ version = 12, features = { weapons = { choice = { [16] = 2862 }, buffChoice = { [16] = STONE },
        applied = { [16] = 2862 }, buffApplied = { [16] = STONE } } } })
    local saved = UltimateRogueUIDB.features.weapons
    check(saved.buffChoice[16] == STONE and saved.choice[16] == nil, "the newer stone stays, the old one goes")
    check(saved.buffApplied[16] == STONE and saved.applied[16] == nil, "the same for the stone last applied")
    noErrors("a newer stone")
end)

scenario("weapons_old_stone_choice", function()
    wow.weapons[16], wow.weapons[17] = Enum.ItemWeaponSubclass.Sword1H, Enum.ItemWeaponSubclass.Dagger
    weaponsWorld({ version = 5, features = { weapons = { choice = { [16] = STONE, [17] = DEADLY } } } })
    check(not wow.resolve(UltimateRogueUIWeaponsMainHand, "LeftButton")
        and UltimateRogueUIWeaponsMainHandBuff.attributes.item1 == "Dense Sharpening Stone", "old stone moves to the smaller button")
    local saved = UltimateRogueUIDB.features.weapons
    check(saved.buffChoice[16] == STONE and saved.choice[16] == nil and saved.choice[17] == "deadly",
        "the saved stone moved, the saved poison became its family")
    check(UltimateRogueUIWeaponsOffHand.attributes.item1 == "item:8985" and UltimateRogueUIDB.version >= 13,
        "the family's best rank stays on the large button")
    noErrors("legacy choices")
end)

scenario("weapons_lifecycle", function()
    local ns = weaponsWorld(nil)
    local p = ns.platform
    local mh, oh = hands()
    wow.click(mh, "RightButton"); lastMenu().root.elements[1].args[2]()
    local frame = mh.parent
    local function widgets()
        local n = 0
        for _, o in ipairs(wow.everything) do
            if o.objType == "Button" or o.objType == "AuraContainer" or o.objType == "Cooldown" then n = n + 1 end
        end
        return n
    end
    local objects = widgets()
    p.SetEnabled("weapons", false)
    check(not frame.shown and wow.liveTickers("weapons") == 0, "disabled: hidden, ticker stopped")
    wow.click(mh, "LeftButton")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11340)
    check(UltimateRogueUIDB.features.weapons.applied[16] == nil, "disabled: casts not watched")
    wow.combat = true
    p.SetEnabled("weapons", true)
    check(not frame.shown, "enable waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(frame.shown and wow.liveTickers("weapons") == 1, "enabled after combat, one ticker")
    check(widgets() == objects, "re-enable builds no new widgets")
    check(UltimateRogueUIWeaponsMainHand == mh and mh.attributes.item1 == "item:" .. INSTANT, "same button, choice kept")
    check(mh.width == 36 and frame.width == 2 * (36 + 27) + 20, "the same size")
    p.SetEnabled("weapons", true)
    check(wow.liveTickers("weapons") == 1, "enabling twice keeps one ticker")
    wow.fire("BAG_UPDATE_DELAYED")
    noErrors("lifecycle")
end)

scenario("weapons_attributes_in_combat", function()
    wow.weapons[17] = Enum.ItemWeaponSubclass.Dagger
    local ns = weaponsWorld({ version = 1, theme = "tech", locked = true,
        features = { weapons = { enabled = false, choice = { [17] = DEADLY } } } })
    local p = ns.platform
    check(UltimateRogueUIWeaponsOffHand == nil, "disabled at login: nothing built")
    wow.combat = true
    p.SetEnabled("weapons", true)
    wow.combat = false
    check(UltimateRogueUIWeaponsOffHand == nil, "still nothing before combat ends")
    wow.fire("PLAYER_REGEN_ENABLED")
    local _, oh = hands()
    check(oh and oh.attributes.item1 == "item:" .. DEADLY and oh.attributes["target-slot1"] == 17, "attributes after combat")
    ns.ui.Theme.Set("minimal")
    noErrors("combat")
end)

-- A family's button uses the best rank you carry; a rank the player picks stays.
scenario("weapons_poison_family", function()
    local DEADLY3, INSTANT1 = 8984, 6947
    wow.itemNames[DEADLY3], wow.itemNames[INSTANT1] = "Deadly Poison III", "Instant Poison"
    wow.bags[2] = { DEADLY3, DEADLY3, INSTANT1 }
    weaponsWorld(nil)
    local mh = hands()
    wow.click(mh, "RightButton")
    local texts = {}
    for _, e in ipairs(lastMenu().root.elements) do texts[#texts + 1] = e.text end
    check(table.concat(texts, "|") == "Instant Poison, best rank (3)|Instant Poison VI (2)|Instant Poison (1)|"
        .. "Deadly Poison, best rank (3)|Deadly Poison IV (1)|Deadly Poison III (2)",
        "each family, then its ranks strongest first: " .. table.concat(texts, "|"))
    lastMenu().root.elements[4].args[2]()
    check(mh.attributes.item1 == "item:" .. DEADLY, "the family uses its best rank")
    wow.bags[0] = { INSTANT, INSTANT }
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.attributes.item1 == "item:" .. DEADLY3 and mh.count.text == 2, "the best runs out: the next rank")
    wow.click(mh, "RightButton")
    check(#lastMenu().root.elements == 4 and lastMenu().root.elements[4].args[1]() == true,
        "one Deadly rank left: the family alone, still marked")
    wow.bags[0] = { DEADLY }
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.attributes.item1 == "item:" .. DEADLY, "the better rank back: the family uses it")
    wow.click(mh, "RightButton")
    lastMenu().root.elements[4].args[2]()
    check(UltimateRogueUIDB.features.weapons.choice[16] == DEADLY3, "a rank picked on its own")
    check(mh.attributes.item1 == "item:" .. DEADLY3, "a picked rank stays while a better one is carried")
    wow.click(mh, "RightButton")
    lastMenu().root.elements[1].args[2]()
    wow.bags[0], wow.bags[2] = { DEADLY }, nil
    wow.fire("BAG_UPDATE_DELAYED")
    check(mh.attributes.item1 == "item:8928" and mh.count.text == 0, "none of the family left: its top rank, count 0")
    noErrors("families")
end)

-- The bar under a button that draws the time left, or nil.
local function barOf(button)
    for _, child in ipairs(button.children) do
        if child.status then return child end
    end
end
local function timeOf(button)
    for _, child in ipairs(button.children) do
        if child.objType == "FontString" then return child.text end
    end
end

-- Reads in combat may be plain: then low charges, low time and a coat that is gone all warn in combat too.
scenario("weapons_warn_in_combat", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    local mh = hands()
    wow.enchantSecret = false
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40, ms = 1200000 }
    wow.enchants[16] = { source = "item", rows = { poison } }
    wow.combat = true
    local printed, sounds = #wow.printed, #wow.sounds
    wow.tick("weapons")
    check(#wow.printed == printed and mh.count.text == 40 and timeOf(mh) == "20m", "plenty: quiet, charges and time")
    poison.charges = 9
    wow.tick("weapons")
    check(#wow.printed == printed + 1 and #wow.sounds == sounds + 1
        and wow.printed[#wow.printed] == "Ultimate Rogue UI: Deadly Poison IV on your main hand has 9 charges left.",
        "low charges warn in combat: " .. tostring(wow.printed[#wow.printed]))
    poison.charges = 5
    wow.tick("weapons")
    check(#wow.printed == printed + 1, "once per coat")
    poison.charges = 0
    wow.tick("weapons")
    check(#wow.printed == printed + 1 and mh.count.text == nil and timeOf(mh) == nil, "spent: off the button at once")
    wow.now = wow.now + 1
    wow.tick("weapons")
    check(#wow.printed == printed + 1, "not announced before the debounce")
    wow.now = wow.now + 1
    wow.tick("weapons")
    check(#wow.printed == printed + 2 and #wow.sounds == sounds + 1
        and wow.printed[#wow.printed] == "Ultimate Rogue UI: Deadly Poison IV on your main hand has worn off.",
        "gone after two seconds: " .. tostring(wow.printed[#wow.printed]))
    wow.now = wow.now + 5
    wow.tick("weapons")
    check(#wow.printed == printed + 2, "gone once")
    -- A coat that never read charges may read 0 its whole life: its time counts.
    wow.enchants[16].rows = { { kind = Enum.ItemEnchantType.Imbue, id = 22, charges = 0, ms = 1200000 } }
    wow.tick("weapons")
    check(timeOf(mh) == "20m" and mh.count.text == nil, "0 charges from the start is no spent poison")
    wow.enchants[16].rows = {}
    wow.tick("weapons")
    wow.now = wow.now + 1
    wow.enchants[16].rows = { { kind = Enum.ItemEnchantType.Imbue, id = 22, charges = 0, ms = 1199000 } }
    wow.tick("weapons")
    wow.now = wow.now + 3
    wow.tick("weapons")
    check(#wow.printed == printed + 2 and timeOf(mh) == "20m", "a read that misses once and comes back is not gone")
    noErrors("in combat")
end)

scenario("weapons_quiet_on_loading_and_swap", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    local mh = hands()
    wow.enchants[16] = { source = "item", rows = { { kind = Enum.ItemEnchantType.Imbue, id = 627, ms = 1200000 } } }
    wow.tick("weapons")
    local printed = #wow.printed
    wow.fire("LOADING_SCREEN_ENABLED")
    wow.enchants[16].rows = {}
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    wow.fire("LOADING_SCREEN_DISABLED")
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.printed == printed, "silent through a loading screen and the moments after")
    wow.enchants[16].rows = { { kind = Enum.ItemEnchantType.Imbue, id = 627, ms = 1200000 } }
    wow.now = wow.now + 10
    wow.tick("weapons")
    check(timeOf(mh) == "20m", "coated again")
    wow.weapons[16], wow.enchants[16] = nil, nil
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.printed == printed, "taking the weapon off is no poison wearing off")
    noErrors("quiet")
end)

-- Time and charges secret: the client draws them, nothing warns, and Ultimate Rogue UI's own countdown wins while it has one.
scenario("weapons_secret_time_and_charges", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    wow.enchantSecret = { timeLeft = true, charges = true }
    weaponsWorld(nil)
    local mh = hands()
    local bar = barOf(mh)
    check(bar and not bar.shown, "a bar per button, hidden with no coat")
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 3, ms = 60000 }
    wow.enchants[16] = { source = "item", rows = { poison } }
    local printed = #wow.printed
    wow.tick("weapons")
    check(bar.shown and issecretvalue(bar.status.value) and issecretvalue(mh.count.text) and timeOf(mh) == nil,
        "a coat first seen secret: the bar and the count from the client, no text of Ultimate Rogue UI's")
    check(mh.icon.texture == 1000000 + DEADLY, "still known by its enchant")
    check(#wow.printed == printed, "nothing warns from secret values")
    wow.enchantSecret = false
    wow.tick("weapons")
    check(not bar.shown and timeOf(mh) == "60s" and mh.count.text == 3, "plain again: the text")
    printed = #wow.printed
    wow.enchantSecret = { timeLeft = true, charges = true }
    wow.now = wow.now + 10
    wow.tick("weapons")
    check(not bar.shown and timeOf(mh) == "50s" and issecretvalue(mh.count.text), "own countdown goes on")
    check(#wow.printed == printed, "and warns of nothing new")
    poison.id = 626
    wow.tick("weapons")
    check(bar.shown and timeOf(mh) == nil, "another poison while secret: the client's bar, not the old countdown")
    noErrors("secret")
end)

-- A coat names itself by its enchant ID, with no click of Ultimate Rogue UI's before it.
scenario("weapons_coat_known_by_enchant", function()
    local MIND = 5237
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    wow.itemNames[MIND] = "Mind-numbing Poison"
    weaponsWorld(nil)
    local mh, buff = hands(), UltimateRogueUIWeaponsMainHandBuff
    wow.enchants[16] = { source = "item", rows = {
        { kind = Enum.ItemEnchantType.Imbue, id = 35, ms = 100000 },
        { kind = Enum.ItemEnchantType.Temporary, id = 1643, icon = 999, ms = 100000 },
    } }
    local printed = #wow.printed
    wow.fire("WEAPON_SLOT_CHANGED")
    check(mh.icon.texture == 1000000 + MIND, "enchant 35 is Mind-numbing Poison, rank 1")
    check(buff.icon.texture == 1000000 + STONE, "enchant 1643 is a Dense Sharpening Stone")
    check(#wow.printed == printed + 2 and wow.printed[printed + 1]:find("Mind%-numbing Poison on your main hand")
        and wow.printed[printed + 2]:find("Dense Sharpening Stone on your main hand"), "the warnings name both")
    noErrors("known by enchant")
end)

-- The game's "Replace?" gets a yes only inside Ultimate Rogue UI's own poison click, once, for the poison it chose, and only
-- poison over poison. REPLACE_ENCHANT is synchronous: it fires inside the click that targets the weapon.
scenario("weapons_replace_prompt", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    local mh, buff = hands(), UltimateRogueUIWeaponsMainHandBuff
    local function prompt(existing, replacement)
        return function() wow.fire("REPLACE_ENCHANT", existing, replacement) end
    end
    wow.click(mh, "RightButton"); lastMenu().root.elements[2].args[2]()
    prompt("Instant Poison VI", "Deadly Poison IV")()
    check(wow.replaced == 0, "no click of ours: the player answers")
    wow.click(mh, "LeftButton", prompt("Instant Poison VI", "Deadly Poison IV"))
    check(wow.replaced == 1, "inside our click: yes")
    wow.click(mh, "LeftButton")
    prompt("Instant Poison VI", "Deadly Poison IV")()
    check(wow.replaced == 1, "a click that failed or was cancelled: a prompt after it is not ours")
    wow.click(mh, "LeftButton", function()
        prompt("Instant Poison VI", "Deadly Poison IV")()
        prompt("Instant Poison VI", "Deadly Poison IV")()
    end)
    check(wow.replaced == 2, "one yes per click")
    wow.click(mh, "LeftButton", prompt("Instant Poison VI", "Crippling Poison II"))
    check(wow.replaced == 2, "never for a poison other than the chosen one")
    wow.click(mh, "LeftButton", prompt("Sharpened (+8 Damage)", "Deadly Poison IV"))
    check(wow.replaced == 2, "never over a stone")
    wow.click(mh, "LeftButton", prompt(wow.secret("existing"), "Deadly Poison IV"))
    wow.click(mh, "LeftButton", prompt("Instant Poison VI", wow.secret("replacement")))
    check(wow.replaced == 2, "never over or with a coat it cannot read")
    wow.keyDown = true
    wow.click(mh, "LeftButton", prompt("Instant Poison VI", "Deadly Poison IV"))
    check(wow.replaced == 3, "a key that acts on press: yes too")
    wow.click(buff, "LeftButton", prompt("Sharpened (+6 Damage)", "Sharpened (+8 Damage)"))
    check(wow.replaced == 3, "a stone click: the player answers")
    noErrors("replace")
end)

scenario("weapons_replace_whole_families", function()
    weaponsWorld(nil)
    local mh = hands()
    wow.click(mh, "RightButton"); lastMenu().root.elements[2].args[2]()
    local function replace(existing, replacement)
        wow.click(mh, "LeftButton", function() wow.fire("REPLACE_ENCHANT", existing, replacement) end)
    end
    replace("Instant Poison", "Deadly Poison IX")
    replace("Instant Poison VI", "Deadly Poison")
    check(wow.replaced == 2, "both families with or without a rank")
    replace("Instant Poison VI", "Deadly Poisonous Oil")
    replace("Instant Poison VI", "Deadly Poison Oil")
    replace("Instant Poison VI", "Deadly Poison IVX")
    replace("Instant Poison XXXX", "Deadly Poison XXXXXXXXXXXXX")
    check(wow.replaced == 2, "a matching prefix is not the selected family")
    replace("NonPoison", "Deadly Poison IV")
    replace("Unknown Poison", "Deadly Poison IV")
    check(wow.replaced == 2, "only over a known family")
    noErrors("replace families")
end)

-- A coat first seen with its time secret: the client's bar shows it, and Lua never compares that time, not when it
-- draws it and not when the coat goes.
scenario("weapons_secret_time_never_compared", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    wow.enchantSecret = { timeLeft = true }
    weaponsWorld(nil)
    local mh = hands()
    wow.enchants[16] = { source = "item", rows = { { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40,
        ms = 60000 } } }
    wow.tick("weapons")
    check(barOf(mh).shown and timeOf(mh) == nil and mh.count.text == 40, "the client's bar, plain charges")
    local printed = #wow.printed
    wow.enchants[16].rows = {}
    wow.tick("weapons")
    check(not barOf(mh).shown and mh.count.text == nil, "gone: the bar goes")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(#wow.printed == printed + 1 and wow.printed[#wow.printed]:find("has worn off"), "and the coat is announced gone")
    noErrors("secret time")
end)

-- A warning is once per coat. A measurement that turns secret keeps it; only a plain recovery or a new coat rearms it.
scenario("weapons_warning_survives_a_secret_read", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    wow.enchantSecret = false
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40, ms = 90000 }
    wow.enchants[16] = { source = "item", rows = { poison } }
    local printed = #wow.printed
    wow.tick("weapons")
    check(#wow.printed == printed + 1 and wow.printed[#wow.printed]:find("wears off in 2 min"), "low time warns")
    wow.enchantSecret = { timeLeft = true }
    wow.tick("weapons")
    wow.enchantSecret = false
    poison.ms = 85000
    wow.tick("weapons")
    check(#wow.printed == printed + 1, "time secret for a moment, charges plain: no second warning")
    wow.enchants[16].rows = { { kind = Enum.ItemEnchantType.Imbue, id = 625, charges = 9, ms = 1200000 } }
    wow.tick("weapons")
    check(#wow.printed == printed + 2 and wow.printed[#wow.printed]:find("has 9 charges left"), "a new coat warns")
    wow.enchantSecret = { charges = true }
    wow.tick("weapons")
    wow.enchantSecret = false
    wow.enchants[16].rows[1].charges = 8
    wow.tick("weapons")
    check(#wow.printed == printed + 2, "charges secret for a moment, time plain: no second warning")
    wow.enchants[16].rows[1].charges = 60
    wow.tick("weapons")
    wow.enchants[16].rows[1].charges = 7
    wow.tick("weapons")
    check(#wow.printed == printed + 3, "recovered in plain numbers, then low again: warns again")
    noErrors("warning once")
end)

scenario("weapons_warning_survives_secret_identity", function()
    weaponsWorld(nil)
    local mh = hands()
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40, ms = 90000 }
    wow.enchants[16] = { source = "item", rows = { poison } }
    wow.tick("weapons")
    check(#wow.sounds == 1, "low time warns")
    wow.enchantSecret = { enchantID = true }
    wow.tick("weapons")
    local icon = mh.icon.texture
    wow.enchantSecret = false
    wow.tick("weapons")
    check(#wow.screen == 1 and icon == 1000000 + DEADLY, "same coat throughout: one warning and the same icon")
    poison.id = 625
    wow.tick("weapons")
    check(#wow.screen == 2 and mh.icon.texture == 1000000 + INSTANT, "a confirmed change warns again")
    noErrors("secret identity")
end)

scenario("weapons_missing_poison_needs_paperdoll", function()
    weaponsWorld(nil)
    local mh, buff = hands(), UltimateRogueUIWeaponsMainHandBuff
    wow.enchants[16] = { source = "item", ms = 1200000, id = 627, charges = 40 }
    wow.tick("weapons")
    local paper = C_PaperDollInfo.GetTemporaryEnchantmentInfo
    C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() error("unavailable") end
    wow.enchants[16].rows = { { kind = Enum.ItemEnchantType.Temporary, id = 1643, ms = 600000 } }
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.sounds == 0 and mh.count.text == 40 and timeOf(buff) == "10m", "keep poison and read the stone")
    C_PaperDollInfo.GetTemporaryEnchantmentInfo = paper
    wow.tick("weapons")
    check(#wow.sounds == 0 and timeOf(mh) == nil, "only now does the grace period start")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(#wow.sounds == 1 and wow.printed[#wow.printed]:find("has worn off"), "confirmed absence warns")
    noErrors("missing poison")
end)

scenario("weapons_unknown_paperdoll_keeps_both_coats", function()
    weaponsWorld(nil)
    local mh, buff = hands(), UltimateRogueUIWeaponsMainHandBuff
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 999999, ms = 1200000, charges = 40 }
    wow.enchants[16] = { source = "item", rows = { poison,
        { kind = Enum.ItemEnchantType.Temporary, id = 1643, ms = 600000 } } }
    wow.tick("weapons")
    wow.enchants[16].fails = true
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.sounds == 0 and mh.count.text == 40, "unmapped imbue still present")
    check(buff.icon.texture == 1000000 + STONE and timeOf(buff) == "10m", "the imbue never becomes a stone")
    noErrors("unknown PaperDoll coat")
end)

-- A failed GetWeaponEnchantInfo falls back to PaperDoll, which names one coat, the poison first. The stone behind it
-- is unknown then, not gone.
scenario("weapons_failed_read_keeps_the_stone", function()
    wow.weapons[16] = Enum.ItemWeaponSubclass.Dagger
    weaponsWorld(nil)
    local mh, buff = hands(), UltimateRogueUIWeaponsMainHandBuff
    wow.enchantSecret = false
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 100, ms = 1200000 }
    local stone = { kind = Enum.ItemEnchantType.Temporary, id = 1643, ms = 1200000 }
    wow.enchants[16] = { source = "item", rows = { poison, stone } }
    wow.tick("weapons")
    local printed = #wow.printed
    wow.enchants[16].fails = true
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.printed == printed, "no wear-off from a read that could not see the stone")
    check(buff.icon.texture == 1000000 + STONE and timeOf(buff) == "20m" and timeOf(mh) == "20m",
        "both coats stay on their buttons")
    wow.enchants[16].rows = { poison }
    for _ = 1, 3 do wow.now = wow.now + 1; wow.tick("weapons") end
    check(#wow.printed == printed, "the stone really gone, still unseen: quiet")
    wow.enchants[16].fails = nil
    wow.tick("weapons")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(#wow.printed == printed + 1
        and wow.printed[#wow.printed] == "Ultimate Rogue UI: Dense Sharpening Stone on your main hand has worn off.",
        "a full read again: the stone is gone")
    wow.enchants[16].rows, wow.enchants[16].fails = { stone }, true
    wow.tick("weapons")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(#wow.printed == printed + 2 and wow.printed[#wow.printed]:find("Deadly Poison IV on your main hand has worn off"),
        "PaperDoll names the stone: no poison is in front of it")
    noErrors("failed read")
end)

-- features/lockpick --------------------------------------------------------------------------------------
local BOX, HARD_BOX, OPEN_BOX, JUNK = 4632, 16882, 4633, 2589
local WHITE, RED = { r = 1, g = 1, b = 1 }, { r = 1, g = 0.125, b = 0.125 }
local function lockpickWorld(opts)
    opts = opts or {}
    wow.known[1804] = opts.unknown == nil
    wow.itemNames[BOX] = "Ornate Bronze Lockbox"
    wow.itemNames[HARD_BOX] = "Battered Junkbox"
    wow.lines[BOX] = { { leftText = "Locked", leftColor = WHITE }, { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
    wow.lines[HARD_BOX] = { { leftText = "Locked", leftColor = WHITE }, { leftText = "Requires Lockpicking (175)", leftColor = RED } }
    wow.lines[OPEN_BOX] = { { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
    wow.bags[0] = { JUNK, HARD_BOX }
    wow.bags[1] = { JUNK, BOX, OPEN_BOX, BOX }
    wow.reads = 0
    local get = C_TooltipInfo.GetBagItem
    C_TooltipInfo.GetBagItem = function(...) wow.reads = wow.reads + 1; return get(...) end
    return boot(opts.saved)
end

scenario("lockpick_bags", function()
    lockpickWorld()
    local b = UltimateRogueUILockpick
    check(b and b.protected and b.parent == MainMenuBarBackpackButton, "secure button on the backpack")
    check(b.shown and b.count.text == 2 and b.icon.texture == 136058, "shown, two pickable boxes, Pick Lock icon")
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.spell == 1804 and a.targetBag == 1 and a.targetSlot == 2, "first box: bag 1 slot 2")
    wow.lines[BOX] = { { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
    wow.fire("BAG_UPDATE_DELAYED")
    check(b.shown and wow.resolve(b, "LeftButton") == nil and b.attributes.type == false
        and b.icon.texture == C_Item.GetItemIconByID(HARD_BOX),
        "picked boxes are not locked: only the box the skill misses, its icon, no action")
    wow.lines[HARD_BOX][2].leftColor = WHITE
    wow.fire("SKILL_LINES_CHANGED")
    check(b.shown and b.count.text == 1, "skill up: the hard box counts now")
    local _, a2 = wow.resolve(b, "LeftButton")
    check(a2.targetBag == 0 and a2.targetSlot == 2, "now the first box is in the backpack")
    noErrors("bags")
end)

scenario("lockpick_unknown_spell", function()
    lockpickWorld({ unknown = true })
    local b = UltimateRogueUILockpick
    check(not b.shown and wow.reads == 0, "no Pick Lock: hidden, no tooltips read")
    wow.known[1804] = true
    wow.fire("SPELLS_CHANGED")
    check(b.shown and b.count.text == 2, "learned: shown")
    noErrors("unknown")
end)

scenario("lockpick_bags_in_combat", function()
    lockpickWorld()
    local b = UltimateRogueUILockpick
    wow.bags[1] = { JUNK }
    wow.combat = true
    local reads = wow.reads
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("SKILL_LINES_CHANGED")
    check(wow.reads == reads and b.shown, "in combat: no tooltip reads, button left alone")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(b.shown and wow.resolve(b, "LeftButton") == nil, "after combat: no action, the hard box keeps it in sight")
    check(wow.reads == reads + 3, "one scan for the whole fight: " .. (wow.reads - reads))
    wow.bags[1] = { BOX }
    wow.combat = true
    wow.fire("BAG_UPDATE_DELAYED")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    local _, a = wow.resolve(b, "LeftButton")
    check(b.shown and a.targetBag == 1 and a.targetSlot == 1, "attributes set after combat")
    noErrors("combat")
end)

scenario("lockpick_trade", function()
    lockpickWorld()
    local t = UltimateRogueUILockpickTrade
    check(t.parent == TradeFrame and t._points[1][2] == TradeRecipientItem7, "beside trade slot 7")
    check(not t.shown, "hidden with no trade")
    local kind, a = wow.resolve(t, "LeftButton")
    check(kind == "macro" and a.macrotext == "/cast Pick Lock\n/click TradeRecipientItem7ItemButton", "macro: " .. tostring(a.macrotext))
    TradeFrame:Show()
    wow.trade[1] = BOX
    wow.fire("TRADE_SHOW")
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 1)
    check(not t.shown and #wow.sounds == 0, "a box in a traded slot does not count")
    wow.trade[7] = JUNK
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 7)
    check(not t.shown, "no lock in slot 7: hidden")
    wow.trade[7] = BOX
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 7)
    check(t.shown and t:IsVisible() and #wow.sounds == 0, "box in slot 7: shown silently")
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 2)
    check(t.shown and #wow.sounds == 0, "same box: silent")
    wow.trade[7] = HARD_BOX
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 7)
    check(not t.shown, "a box above the skill: hidden")
    wow.trade[7] = BOX
    wow.fire("TRADE_TARGET_ITEM_CHANGED", 7)
    check(t.shown and #wow.sounds == 0, "a new box: still silent")
    wow.fire("TRADE_CLOSED")
    TradeFrame:Hide()
    check(not t.shown, "closed: hidden")
    noErrors("trade")
end)

scenario("lockpick_trade_sound_removed", function()
    local old = { enabled = false, tradeSound = "bell" }
    local ns = lockpickWorld({ saved = { version = 5, features = { lockpick = old } } })
    check(old.tradeSound == nil and not old.enabled, "old key removed even when disabled")
    ns.platform.SetEnabled("lockpick", true)
    wow.trade[7] = BOX
    wow.fire("TRADE_SHOW")
    check(UltimateRogueUILockpickTrade.shown and #wow.sounds == 0, "shown, silent")
    noErrors("sound off")
end)

scenario("lockpick_lifecycle", function()
    local ns = lockpickWorld()
    local p = ns.platform
    local b, t = UltimateRogueUILockpick, UltimateRogueUILockpickTrade
    p.SetEnabled("lockpick", false)
    check(not b.shown and not t.shown, "disabled: both hidden")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.trade[7] = BOX
    wow.fire("TRADE_SHOW")
    check(not b.shown and not t.shown and #wow.sounds == 0, "disabled: events ignored")
    p.SetEnabled("lockpick", true)
    check(UltimateRogueUILockpick == b and b.shown and t.shown, "re-enabled: same buttons, state read again")
    wow.trade[7] = nil
    wow.fire("TRADE_CLOSED")
    -- Disabled in combat, then the bags change before the fight ends: the scan queued after the disable must not
    -- bring the button back.
    wow.combat = true
    p.SetEnabled("lockpick", false)
    wow.fire("BAG_UPDATE_DELAYED")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not b.shown, "a scan queued after disable keeps the button hidden")
    p.SetEnabled("lockpick", true)
    check(b.shown, "enabled again")
    noErrors("lifecycle")
end)

-- Real bag slots can change between BAG_UPDATE_DELAYED and the hardware click. Give even identical boxes
-- distinct GUIDs and let the client refuse a request or delay its reply.
local function deletionWorld(saved)
    local client = { ids = {}, flags = {}, requests = {} }
    ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
    C_Item.GetItemGUID = function(loc)
        return client.ids[loc.bag .. ":" .. loc.slot] or ("old:" .. loc.bag .. ":" .. loc.slot)
    end
    local function locate(guid)
        for bag, slots in pairs(wow.bags) do
            for slot, id in pairs(slots) do
                if id and C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot)) == guid then
                    return slots, slot
                end
            end
        end
    end
    C_Item.IsItemGUIDInInventory = function(guid) return locate(guid) ~= nil end
    C_Item.DeleteItem = function(guid)
        check(not wow.combat and not client.cursor, "deletion needs a free cursor outside combat")
        client.requests[#client.requests + 1] = guid
        local slots, slot = locate(guid)
        if not client.refuse then slots[slot] = false end
    end
    GetCursorInfo = function() if client.cursor then return "item", client.cursor end end
    local info = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, slot)
        local item = info(bag, slot)
        if item then
            item.isLocked, item.hasLoot, item.stackCount = false, false, 1
            for key, value in pairs(client.flags[slot] or {}) do item[key] = value end
        end
        return item
    end
    local ns = lockpickWorld({ saved = saved })
    function client.put(slot, id, guid)
        wow.bags[0][slot], client.ids["0:" .. slot] = id, guid
    end
    function client.set(key, value) ns.platform.SetOption("lockpick", key, value) end
    return client, UltimateRogueUILockpickDelete, ns.platform
end

scenario("lockpick_delete_arrivals", function()
    local c, button = deletionWorld()
    local db = UltimateRogueUIDB.features.lockpick
    check(not db.autoDelete and not db.deleteSound and not db.delete4632, "off, silent and nothing selected")
    c.set("delete4632", true)
    c.put(3, BOX, "before")
    wow.fire("BAG_UPDATE_DELAYED")
    button:Click()
    check(not button.shown and #c.requests == 0, "ticked with queue off: nothing happens")
    c.set("autoDelete", true)
    c.put(4, BOX, "new")
    c.put(5, HARD_BOX, "unticked")
    wow.fire("BAG_UPDATE_DELAYED")
    check(button.shown and button.text == "Delete 1 box" and #c.requests == 0, "only the new ticked instance waits")
    c.put(3, BOX, "new")
    c.put(4, BOX, "before")
    local lines = #wow.printed
    button:Click()
    check(#c.requests == 1 and c.requests[1] == "new" and not button.shown, "followed the GUID across a sort")
    check(#wow.printed == lines + 1 and wow.printed[lines + 1]:find("item:4632") and #wow.sounds == 0,
        "one chat line, silent by default")
    c.set("deleteSound", "bell")
    c.set("delete16882", true)
    c.put(6, HARD_BOX, "hard")
    c.put(7, BOX, "easy")
    wow.fire("BAG_UPDATE_DELAYED")
    check(button.text == "Delete 2 boxes", "skill requirement does not protect a still locked box")
    button:Click()
    wow.fire("BAG_UPDATE_DELAYED")
    wow.advance(2.1)
    check(#c.requests == 3 and #wow.printed == lines + 3 and #wow.sounds == 2 and wow.sounds[1].file == 566558,
        "one line and one selected sound per box, no repeats")
    noErrors("delete arrivals")
end)

scenario("lockpick_delete_safety", function()
    local c, button, p = deletionWorld({ features = { lockpick = { autoDelete = true, delete4632 = true,
        delete4633 = true, deleteSound = "bell" } } })
    check(not button.shown, "login ignores existing boxes")
    c.put(3, BOX, "replace")
    c.put(4, OPEN_BOX, "unlocked")
    c.put(5, BOX, "loot")
    c.flags[5] = { hasLoot = true }
    wow.fire("BAG_UPDATE_DELAYED")
    check(button.text == "Delete 1 box", "unlocked and lootable boxes stay")
    c.put(3, BOX, "replacement")
    button:Click()
    check(#c.requests == 0, "same type in stale slot is not the queued box")
    c.set("delete4632", false)
    button:Click()
    check(not button.shown and #c.requests == 0, "unticking cancels")
    c.set("delete4632", true)
    c.put(6, BOX, "busy")
    wow.fire("BAG_UPDATE_DELAYED")
    c.cursor = JUNK
    button:Click()
    c.cursor = nil
    c.flags[6] = { isLocked = true }
    button:Click()
    check(#c.requests == 0, "occupied cursor and busy slot block deletion")
    c.put(7, BOX, "picked")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.lines[BOX] = {}
    button:Click()
    check(#c.requests == 0 and #wow.sounds == 0, "lock must still be present at click")
    wow.lines[BOX] = { { leftText = "Locked", leftColor = WHITE } }
    -- Picked while it waits in the queue, its tooltip still Locked: what is inside is the player's now.
    for slot = 3, 7 do c.put(slot, false) end
    wow.fire("BAG_UPDATE_DELAYED")
    c.put(3, BOX, "lagging")
    wow.fire("BAG_UPDATE_DELAYED")
    check(button.shown and button.text == "Delete 1 box", "a new box waits: " .. tostring(button.text))
    local pick = UltimateRogueUILockpick
    while pick.attributes["target-slot"] ~= 3 do
        local slot = pick.attributes["target-slot"]
        check(slot, "the button reaches the new box")
        c.put(slot, false)
        wow.fire("BAG_UPDATE_DELAYED")
    end
    pick.scripts.PreClick(pick, "LeftButton", true)
    wow.fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-p", 1804)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-p", 1804)
    check(not button.shown, "picked: out of the queue")
    button:Click()
    pick.scripts.PreClick(pick, "LeftButton", true)
    wow.advance(2)
    button:Click()
    check(#c.requests == 0, "a picked box is never deleted, tried to open or not")
    c.put(8, BOX, "disabled")
    wow.fire("BAG_UPDATE_DELAYED")
    p.SetEnabled("lockpick", false)
    button:Click()
    check(not button.shown and #c.requests == 0, "a key press after disable cannot destroy anything")
    noErrors("delete safety")
end)

scenario("lockpick_delete_combat_and_refusal", function()
    local c, button = deletionWorld()
    c.set("autoDelete", true)
    c.set("delete4632", true)
    c.set("deleteSound", "bell")
    wow.combat = true
    c.put(3, BOX, "combat")
    wow.fire("BAG_UPDATE_DELAYED")
    button:Click()
    check(not button.shown and #c.requests == 0, "no queue changes during combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(button.shown and #c.requests == 0, "after combat still requires a click")
    wow.combat = true
    button:Click()
    check(#c.requests == 0, "existing queue cannot fire in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    c.refuse = true
    local lines = #wow.printed
    button:Click()
    wow.combat = true
    wow.advance(2.1)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#c.requests == 1 and #wow.printed == lines and #wow.sounds == 0 and button.shown, "refusal: no success feedback")
    c.refuse = false
    button:Click()
    check(#c.requests == 2 and #wow.sounds == 1 and not button.shown, "fresh click retries")
    noErrors("combat and refusal")
end)

-- Reads that never settle keep a coat, but out of combat not past the time it must have ended by: a coat first seen
-- with a secret time lasts 30 minutes at most.
scenario("weapons_unsettled_reads_end_with_the_coat", function()
    wow.enchantSecret = { timeLeft = true }
    weaponsWorld(nil)
    local mh = hands()
    wow.enchants[16] = { source = "item", rows = { { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40,
        ms = 600000 } } }
    wow.tick("weapons")
    check(barOf(mh).shown and mh.count.text == 40, "a coat with a secret time")
    C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() error("unavailable") end
    wow.enchants[16].rows = {}
    wow.now = wow.now + 100
    wow.tick("weapons")
    check(barOf(mh).shown and mh.count.text == 40 and #wow.sounds == 0, "an unsettled read keeps it")
    wow.now = wow.now + 1800
    wow.tick("weapons")
    check(not barOf(mh).shown and mh.count.text == nil, "past 30 minutes it is gone")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(#wow.sounds == 1 and wow.printed[#wow.printed]:find("has worn off"), "and announced gone")
    noErrors("unsettled reads")
end)

-- Zero charges under a secret enchant ID may be a new coat, not the old one spent.
scenario("weapons_secret_id_zero_charges_not_spent", function()
    weaponsWorld(nil)
    local mh = hands()
    local poison = { kind = Enum.ItemEnchantType.Imbue, id = 627, charges = 40, ms = 1200000 }
    wow.enchants[16] = { source = "item", rows = { poison } }
    wow.tick("weapons")
    wow.enchantSecret = { enchantID = true }
    poison.id, poison.charges = 22, 0
    wow.tick("weapons")
    wow.now = wow.now + 2
    wow.tick("weapons")
    check(timeOf(mh) == "20m", "the coat stays on its button")
    check(#wow.sounds == 0, "no wear-off for a coat that is there")
    noErrors("secret ID with zero charges")
end)
