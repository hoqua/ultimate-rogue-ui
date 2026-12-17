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
local function hands() return RogueUIWeaponsMainHand, RogueUIWeaponsOffHand end
local function lastMenu() return wow.menus[#wow.menus] end

for _, theme in ipairs({ "blizzard", "minimal", "tech" }) do
    scenario("weapons_enable_" .. theme, function()
        weaponsWorld({ version = 1, theme = theme, locked = false, features = {} })
        noErrors("enable")
        local mh, oh = hands()
        check(mh and oh and mh.protected and oh.protected, "two named secure buttons")
        local frame = mh.parent
        check(frame == oh.parent and frame.parent == UIParent, "both on one frame on UIParent")
        check(frame._points[1][1] == "CENTER" and frame._points[1][4] == 208 and frame._points[1][5] == -88, "placed at the default layout")
        local overlay = overlayOf(frame)
        check(overlay and overlay.shown and overlay.title.text == "Poisons & Stones", "unlocked: titled overlay")
        check(mh.width == 36 and frame.width == 4 * 36 + 3 * 6 and frame.height == 36, "sized from db.size")
        check(mh.icon.texture == 136518 and oh.icon.texture == 136524 and mh.count.text == nil,
            "no choice: the hand's empty slot as in the character window, no question mark, no count")
        check(next(mh.attributes) == nil and next(oh.attributes) == nil, "no choice: no attributes")
        local enchants = 0
        for _, child in ipairs(frame.children) do
            if child.container and child.container.enchantments then
                for slot in pairs(child.container.enchantments) do enchants = enchants + 1; check(slot == 0 or slot == 1, "slot") end
            end
        end
        check(enchants == 2, "an EnchantIcon per hand")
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
    check(mh.icon.texture == 1000000 + INSTANT, "its icon once the client has it")
    for _, f in ipairs(wow.all()) do check(f.texture ~= 134400, "no question mark anywhere") end
    noErrors("with nothing chosen")
end)

scenario("weapons_menu_choose", function()
    weaponsWorld(nil)
    local mh, oh = hands()
    wow.click(mh, "RightButton")
    check(#wow.menus == 1, "right click opens one menu, on release only")
    local root = lastMenu().root
    check(#root.elements == 3, "only what is in the bags: " .. #root.elements)
    check(root.elements[1].text == "Instant Poison VI (2)" and root.elements[2].text == "Deadly Poison IV (1)",
        "poisons first with counts: " .. root.elements[1].text)
    check(root.elements[3].text == "Dense Sharpening Stone (1)", "then stones")
    check(root.elements[1].kind == "radio" and root.elements[1].args[1]() == false, "nothing chosen yet")
    root.elements[2].args[2]()
    check(RogueUIDB.features.weapons.choice[16] == DEADLY, "choice saved by slot")
    check(mh.attributes.type1 == "item" and mh.attributes.item1 == "item:" .. DEADLY and mh.attributes["target-slot1"] == 16,
        "left click applies the choice to slot 16")
    local leftType, left = wow.resolve(mh, "LeftButton")
    check(leftType == "item" and left.item == "item:8985" and left.targetSlot == 16, "left click resolves to the item")
    local rightType = wow.resolve(mh, "RightButton")
    check(rightType == nil, "right click resolves to no action")
    check(mh.icon.texture == 1000000 + DEADLY and mh.count.text == 1, "icon and count of the choice")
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
    check(#wow.menus == 0 and wow.printed[#wow.printed]:find("no poisons or stones"), "empty bags: a chat line, no menu")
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
    weaponsWorld(nil)
    local mh, oh = hands()
    wow.click(mh, "RightButton"); lastMenu().root.elements[2].args[2]()
    wow.click(oh, "RightButton"); lastMenu().root.elements[3].args[2]()
    local applied = RogueUIDB.features.weapons.applied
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
    check(applied[17] == STONE and applied[16] == DEADLY, "the stone's item spell counts for the off hand")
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
    check(line == "RogueUI: Deadly Poison IV on your main hand wears off in 3 min.", "line: " .. line)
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
    check(wow.printed[#wow.printed] == "RogueUI: Poison or stone on your off hand wears off in 2 min.", "paper doll fallback, unknown item")
    local n = #wow.printed
    wow.enchants[16] = { ms = 60000, source = "item" }
    wow.combat = true
    wow.tick("weapons")
    check(#wow.printed == n, "nothing in combat")
    wow.combat = false
    wow.enchantSecret = true
    wow.tick("weapons")
    check(#wow.printed == n, "secret values are skipped")
    wow.enchantSecret = false
    wow.enchants[17] = nil
    ns.platform.SetOption("weapons", "warnMinutes", 0)
    wow.tick("weapons")
    check(#wow.printed == n, "0 minutes: no warning")
    ns.platform.SetOption("weapons", "warnMinutes", 3)
    ns.platform.SetOption("weapons", "sound", false)
    local sounds = #wow.sounds
    wow.tick("weapons")
    check(#wow.printed == n + 1 and #wow.sounds == sounds, "sound off: the line only")
    noErrors("warning")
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
    check(RogueUIDB.features.weapons.applied[16] == nil, "disabled: casts not watched")
    wow.combat = true
    p.SetEnabled("weapons", true)
    p.SetOption("weapons", "size", 48)
    check(not frame.shown, "enable waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(frame.shown and wow.liveTickers("weapons") == 1, "enabled after combat, one ticker")
    check(widgets() == objects, "re-enable builds no new widgets")
    check(RogueUIWeaponsMainHand == mh and mh.attributes.item1 == "item:" .. INSTANT, "same button, choice kept")
    check(mh.width == 48 and frame.width == 4 * 48 + 18, "size applied after combat")
    p.SetEnabled("weapons", true)
    check(wow.liveTickers("weapons") == 1, "enabling twice keeps one ticker")
    wow.fire("BAG_UPDATE_DELAYED")
    noErrors("lifecycle")
end)

scenario("weapons_attributes_in_combat", function()
    local ns = weaponsWorld({ version = 1, theme = "tech", locked = true,
        features = { weapons = { enabled = false, choice = { [17] = DEADLY } } } })
    local p = ns.platform
    check(RogueUIWeaponsOffHand == nil, "disabled at login: nothing built")
    wow.combat = true
    p.SetEnabled("weapons", true)
    wow.combat = false
    check(RogueUIWeaponsOffHand == nil, "still nothing before combat ends")
    wow.fire("PLAYER_REGEN_ENABLED")
    local _, oh = hands()
    check(oh and oh.attributes.item1 == "item:" .. DEADLY and oh.attributes["target-slot1"] == 17, "attributes after combat")
    ns.ui.Theme.Set("minimal")
    noErrors("combat")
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
    local b = RogueUILockpick
    check(b and b.protected and b.parent == MainMenuBarBackpackButton, "secure button on the backpack")
    check(b.shown and b.count.text == 2 and b.icon.texture == 136058, "shown, two pickable boxes, Pick Lock icon")
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.spell == 1804 and a.targetBag == 1 and a.targetSlot == 2, "first box: bag 1 slot 2")
    wow.lines[BOX] = { { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
    wow.fire("BAG_UPDATE_DELAYED")
    check(not b.shown, "picked boxes are not locked: hidden")
    wow.lines[HARD_BOX][2].leftColor = WHITE
    wow.fire("SKILL_LINES_CHANGED")
    check(b.shown and b.count.text == 1, "skill up: the hard box counts now")
    local _, a2 = wow.resolve(b, "LeftButton")
    check(a2.targetBag == 0 and a2.targetSlot == 2, "now the first box is in the backpack")
    noErrors("bags")
end)

scenario("lockpick_unknown_spell", function()
    lockpickWorld({ unknown = true })
    local b = RogueUILockpick
    check(not b.shown and wow.reads == 0, "no Pick Lock: hidden, no tooltips read")
    wow.known[1804] = true
    wow.fire("SPELLS_CHANGED")
    check(b.shown and b.count.text == 2, "learned: shown")
    noErrors("unknown")
end)

scenario("lockpick_bags_in_combat", function()
    lockpickWorld()
    local b = RogueUILockpick
    wow.bags[1] = { JUNK }
    wow.combat = true
    local reads = wow.reads
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("SKILL_LINES_CHANGED")
    check(wow.reads == reads and b.shown, "in combat: no tooltip reads, button left alone")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not b.shown, "after combat: hidden")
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
    local t = RogueUILockpickTrade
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
    check(RogueUILockpickTrade.shown and #wow.sounds == 0, "shown, silent")
    noErrors("sound off")
end)

scenario("lockpick_lifecycle", function()
    local ns = lockpickWorld()
    local p = ns.platform
    local b, t = RogueUILockpick, RogueUILockpickTrade
    p.SetEnabled("lockpick", false)
    check(not b.shown and not t.shown, "disabled: both hidden")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.trade[7] = BOX
    wow.fire("TRADE_SHOW")
    check(not b.shown and not t.shown and #wow.sounds == 0, "disabled: events ignored")
    p.SetEnabled("lockpick", true)
    check(RogueUILockpick == b and b.shown and t.shown, "re-enabled: same buttons, state read again")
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
    return client, RogueUILockpickDelete, ns.platform
end

scenario("lockpick_delete_arrivals", function()
    local c, button = deletionWorld()
    local db = RogueUIDB.features.lockpick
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
