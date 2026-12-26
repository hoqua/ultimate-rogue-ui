-- Scenarios for features/restock: what a vendor visit buys toward the counts, within the gold limit and the bags, the
-- chat line that says so, and the brew button in the Poisons window.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local FLASH, BLINDING, FADELEAF = 5140, 5530, 3818
local INSTANT_5, INSTANT_6, CRYSTAL_VIAL, DUST = 8927, 8928, 8925, 8924
local INSTANT_6_RECIPE, BLINDING_RECIPE = 11343, 6510
local SILVER, GOLD = 100, 10000

-- Bag 0 holds count of each { itemID, count } and free empty slots.
local function carry(items, free)
    local bag = {}
    for _, item in ipairs(items) do
        for _ = 1, item[2] do bag[#bag + 1] = item[1] end
    end
    for _ = 1, free do bag[#bag + 1] = false end
    wow.bags[0] = bag
end

-- A poison vendor: Flash Powder at 25s, Crystal Vial at 2s, Dust of Deterioration at 1s, Fadeleaf none.
local function vendor(extra)
    wow.merchant = {
        { itemID = FLASH, name = "Flash Powder", price = 25 * SILVER },
        { itemID = CRYSTAL_VIAL, name = "Crystal Vial", price = 2 * SILVER },
        { itemID = DUST, name = "Dust of Deterioration", price = SILVER },
    }
    for _, item in ipairs(extra or {}) do wow.merchant[#wow.merchant + 1] = item end
end

-- Opens the vendor and lets its list settle. Returns what was bought, { [itemID] = count }, and the calls.
local function visit()
    wow.bought, wow.printed = {}, {}
    wow.fire("MERCHANT_SHOW")
    wow.advance(1)
    local got = {}
    for _, buy in ipairs(wow.bought) do
        local id = wow.merchant[buy.index].itemID
        got[id] = (got[id] or 0) + buy.quantity
    end
    return got, wow.bought
end

local function said() return wow.printed[#wow.printed] or "" end

-- Boots a new player and turns Restock on, as he must.
local function bootOn()
    local ns = boot(nil)
    ns.platform.SetEnabled("restock", true)
    return ns
end

scenario("restock_buys_flash_powder_to_the_default_count", function()
    wow.money = 10 * GOLD
    wow.known[INSTANT_6_RECIPE] = true
    carry({ { FLASH, 2 } }, 10)
    vendor()
    bootOn()
    local got = visit()
    check(got[FLASH] == 3 and got[CRYSTAL_VIAL] == nil and got[DUST] == nil,
        "up to the default five Flash Powder, and no poison reagent unasked")
    check(said() == "Ultimate Rogue UI Restock: bought 3 Flash Powder for 75s.", "one chat line: " .. said())
    wow.fire("MERCHANT_UPDATE")
    wow.advance(1)
    check(#wow.bought == 1, "one round per visit: the list changing after the purchase buys nothing more")
    wow.fire("MERCHANT_CLOSED")
    carry({ { FLASH, 5 } }, 10)
    got = visit()
    check(next(got) == nil and #wow.printed == 0, "stocked up: the next visit buys and says nothing")
    noErrors("flash powder")
end)

-- Instant Poison VI to 20: 5 of it in the bags, 3 of rank V that do not count, 10 dust already carried. 15 brews take
-- 15 vials and 60 dust; a purchase takes at most a stack, 20.
scenario("restock_buys_reagents_for_a_poison_count", function()
    wow.money = 10 * GOLD
    wow.known[INSTANT_6_RECIPE] = true
    carry({ { INSTANT_6, 5 }, { INSTANT_5, 3 }, { DUST, 10 } }, 10)
    vendor()
    local ns = bootOn()
    ns.platform.SetOption("restock", "instant", 20)
    local got, calls = visit()
    check(got[CRYSTAL_VIAL] == 15 and got[DUST] == 50, "reagents for 15 brews: " .. tostring(got[CRYSTAL_VIAL])
        .. " vials, " .. tostring(got[DUST]) .. " dust")
    local most = 0
    for _, call in ipairs(calls) do most = math.max(most, call.quantity) end
    check(most == 20, "no purchase above a stack")
    check(said() == "Ultimate Rogue UI Restock: bought 5 Flash Powder, 50 Dust of Deterioration, 15 Crystal Vial for 2g 5s.",
        "the chat line: " .. said())
    noErrors("reagents")
end)

scenario("restock_prefers_a_ready_poison", function()
    wow.money = 50 * GOLD
    wow.known[INSTANT_6_RECIPE] = true
    carry({ { INSTANT_6, 5 }, { FLASH, 5 } }, 10)
    vendor({ { itemID = INSTANT_5, name = "Instant Poison V", price = 50 * SILVER },
        { itemID = INSTANT_6, name = "Instant Poison VI", price = 80 * SILVER } })
    local ns = bootOn()
    ns.platform.SetOption("restock", "instant", 20)
    ns.platform.SetOption("restock", "goldLimit", 20)
    local got = visit()
    check(got[INSTANT_6] == 15 and got[INSTANT_5] == nil and got[CRYSTAL_VIAL] == nil and got[DUST] == nil,
        "the rank brewed, ready, and no reagents")
    -- A rank the player cannot use yet is not bought.
    wow.fire("MERCHANT_CLOSED")
    wow.merchant[5].isUsable = false
    got = visit()
    check(got[INSTANT_6] == nil and got[INSTANT_5] == nil and got[CRYSTAL_VIAL] == 15, "unusable: reagents instead")
    noErrors("ready poison")
end)

scenario("restock_stops_at_the_gold_limit_and_full_bags", function()
    wow.money = 10 * GOLD
    carry({}, 10)
    vendor()
    local ns = bootOn()
    ns.platform.SetOption("restock", "goldLimit", 1)
    local got = visit()
    check(got[FLASH] == 4, "four at 25s fit the 1g limit: " .. tostring(got[FLASH]))
    check(said() == "Ultimate Rogue UI Restock: bought 4 Flash Powder for 1g, stopped by your 1g limit.", said())
    wow.fire("MERCHANT_CLOSED")
    wow.money = 10 * SILVER
    got = visit()
    check(next(got) == nil and said() == "Ultimate Rogue UI Restock: bought nothing, stopped by not enough gold.", said())
    wow.fire("MERCHANT_CLOSED")
    -- One Flash Powder to a slot: two free slots take two.
    wow.money = 10 * GOLD
    wow.stackSizes[FLASH] = 1
    carry({}, 2)
    ns.platform.SetOption("restock", "goldLimit", 5)
    got = visit()
    check(got[FLASH] == 2 and said():find("stopped by full bags", 1, true), "full bags: " .. said())
    noErrors("limits")
end)

-- Restock spends the player's gold, so it waits for him to turn it on: a new player's vendor visit buys nothing.
scenario("restock_is_off_until_turned_on", function()
    wow.money = 10 * GOLD
    carry({}, 10)
    vendor()
    local ns = boot(nil)
    check(UltimateRogueUIDB.features.restock.enabled == false, "off by default")
    local got = visit()
    check(next(got) == nil and #wow.printed == 0, "off: nothing bought or said")
    ns.platform.SetEnabled("restock", true)
    wow.fire("MERCHANT_CLOSED")
    got = visit()
    check(got[FLASH] == 5, "turned on: the next visit buys")
    ns.platform.SetEnabled("restock", false)
    wow.fire("MERCHANT_CLOSED")
    carry({}, 10)
    got = visit()
    check(next(got) == nil, "turned off again: nothing")
    noErrors("off")
end)

-- Saved settings from the hour Restock shipped on hold enabled = true filled from the old default, not the player's
-- choice: it turns off once. Turned on after that, it stays on.
scenario("restock_migrates_the_old_default_off", function()
    boot({ version = 18, theme = "blizzard", locked = true,
        features = { restock = { enabled = true, goldLimit = 5, flashPowder = 5 } } })
    check(UltimateRogueUIDB.features.restock.enabled == false and UltimateRogueUIDB.features.restock.flashPowder == 5,
        "the old default turns off, the counts stay")
    boot({ version = 18, theme = "blizzard", locked = true, features = {} })
    check(UltimateRogueUIDB.features.restock.enabled == false, "no saved Restock: off")
    boot({ version = 19, theme = "blizzard", locked = true, features = { restock = { enabled = true } } })
    check(UltimateRogueUIDB.features.restock.enabled == true, "turned on after the migration: stays on")
    noErrors("migrating")
end)

-- The Poisons window learns the recipes the spellbook does not tell; the button brews the first row short of its
-- count, as many as the reagents allow, one batch per click.
scenario("restock_brews_to_the_count", function()
    wow.itemNames[INSTANT_6] = "Instant Poison VI"
    wow.recipes[INSTANT_6_RECIPE] = { learned = true, craftable = 7 }
    carry({ { INSTANT_6, 5 } }, 10)
    local ns = bootOn()
    ns.platform.SetOption("restock", "instant", 20)
    local button
    local function find()
        for _, f in ipairs(wow.all()) do
            if f.parent == ProfessionsFrame and f.objType == "Button" then return f end
        end
    end
    check(find() == nil, "no button before the window opens")
    wow.profession = 40
    ProfessionsFrame.shown = true
    wow.fire("TRADE_SKILL_SHOW")
    button = find()
    check(button and button.shown and button.text == "Brew 7 Instant Poison VI",
        "seven brews, all the reagents allow: " .. tostring(button and button.text))
    button:Click()
    check(#wow.crafted == 1 and wow.crafted[1].recipe == INSTANT_6_RECIPE and wow.crafted[1].count == 7, "one batch")
    -- Brewed to the count: nothing left to brew.
    carry({ { INSTANT_6, 20 } }, 10)
    wow.fire("BAG_UPDATE_DELAYED")
    check(not button.shown, "at the count: no button")
    carry({ { INSTANT_6, 5 } }, 10)
    wow.fire("BAG_UPDATE_DELAYED")
    check(button.shown, "short again: the button again")
    -- Blinding Powder: three a brew, five by default, so two brews; it comes before the poisons.
    wow.recipes[BLINDING_RECIPE] = { learned = true, craftable = 4 }
    wow.itemNames[BLINDING] = "Blinding Powder"
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    check(button.shown and button.text == "Brew 2 Blinding Powder", "blinding powder: " .. tostring(button.text))
    -- Another profession in the same window, then the window closing.
    wow.profession = 164
    wow.fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
    check(not button.shown, "another profession: no button")
    wow.profession = 40
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    check(button.shown, "poisons again")
    wow.fire("TRADE_SKILL_CLOSE")
    check(not button.shown, "closed: no button")
    noErrors("brewing")
end)

-- The window taught the recipe: the next vendor buys reagents for it though the spellbook says nothing.
scenario("restock_remembers_recipes_from_the_window", function()
    wow.money = 10 * GOLD
    wow.recipes[INSTANT_6_RECIPE] = { learned = true, craftable = 0 }
    carry({ { FLASH, 5 } }, 10)
    vendor()
    local ns = bootOn()
    ns.platform.SetOption("restock", "instant", 2)
    local got = visit()
    check(next(got) == nil, "no known recipe: nothing to buy for it")
    wow.fire("MERCHANT_CLOSED")
    wow.profession = 40
    wow.fire("TRADE_SKILL_SHOW")
    wow.fire("TRADE_SKILL_CLOSE")
    got = visit()
    check(got[CRYSTAL_VIAL] == 2 and got[DUST] == 8, "reagents for two brews after the window opened once")
    noErrors("remembered")
end)

-- A vendor that sells Flash Powder five to a bundle at 60s a bundle: whole bundles only, priced as bundles. Eight
-- short and a 1g limit afford one bundle, not eight powders at 12s each.
scenario("restock_buys_whole_bundles", function()
    wow.money = 10 * GOLD
    carry({ { FLASH, 2 } }, 10)
    wow.merchant = { { itemID = FLASH, name = "Flash Powder", price = 60 * SILVER, stackCount = 5 } }
    local ns = bootOn()
    ns.platform.SetOption("restock", "flashPowder", 10)
    ns.platform.SetOption("restock", "goldLimit", 1)
    local got, calls = visit()
    for _, call in ipairs(calls) do check(call.quantity % 5 == 0, "a whole bundle a purchase: " .. call.quantity) end
    check(got[FLASH] == 5, "one bundle: " .. tostring(got[FLASH]))
    check(said() == "Ultimate Rogue UI Restock: bought 5 Flash Powder for 60s, stopped by your 1g limit.", said())
    wow.fire("MERCHANT_CLOSED")
    ns.platform.SetOption("restock", "goldLimit", 5)
    carry({ { FLASH, 7 } }, 10)
    got = visit()
    check(got[FLASH] == 5 and said() == "Ultimate Rogue UI Restock: bought 5 Flash Powder for 60s.",
        "three short: a whole bundle: " .. said())
    noErrors("bundles")
end)

-- Another rogue's linked Poisons are not the player's recipes: no brew button and nothing learned from them. A list
-- still loading teaches nothing until it settles.
scenario("restock_learns_only_his_own_poisons", function()
    wow.money = 10 * GOLD
    wow.itemNames[INSTANT_6] = "Instant Poison VI"
    wow.recipes[INSTANT_6_RECIPE] = { learned = true, craftable = 3 }
    carry({ { FLASH, 5 } }, 10)
    vendor()
    local ns = bootOn()
    ns.platform.SetOption("restock", "instant", 2)
    local function button()
        for _, f in ipairs(wow.all()) do
            if f.parent == ProfessionsFrame and f.objType == "Button" and f.shown then return f end
        end
    end
    wow.profession = 40
    ProfessionsFrame.shown = true
    wow.tradeSkillLinked = true
    wow.fire("TRADE_SKILL_SHOW")
    check(button() == nil, "a linked list: no brew button")
    wow.fire("TRADE_SKILL_CLOSE")
    local got = visit()
    check(next(got) == nil, "his recipes are not the player's: nothing bought for them")
    wow.fire("MERCHANT_CLOSED")
    wow.tradeSkillLinked = false
    wow.tradeSkillReady = false
    wow.fire("TRADE_SKILL_SHOW")
    check(button() == nil, "his own list still loading: no button yet")
    wow.tradeSkillReady = true
    wow.fire("TRADE_SKILL_LIST_UPDATE")
    check(button() and button().text == "Brew 2 Instant Poison VI", "settled: the button")
    wow.fire("TRADE_SKILL_CLOSE")
    got = visit()
    check(got[CRYSTAL_VIAL] == 2 and got[DUST] == 8, "and reagents for the recipe it taught")
    noErrors("linked")
end)
