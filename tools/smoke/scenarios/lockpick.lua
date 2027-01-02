-- Scenarios for features/lockpick's bag button: pick every box, then open them; its key binding; its tooltip
-- with the Lockpicking skill. The trade button and the deletion queue are in weapons.lua.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local BOX, OTHER_BOX, CLAM, JUNK = 4632, 4634, 5523, 2589
local WHITE = { r = 1, g = 1, b = 1 }
local LOCKED = { { leftText = "Locked", leftColor = WHITE }, { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
local OPENS = { { leftText = "<Right Click to Open>", leftColor = WHITE } }

-- Pick Lock known; bag 0 holds junk, a locked box, a clam that opens and was never locked, and another locked box.
-- boxLines, if given, are the first box's tooltip lines at login instead of Locked.
local function world(boxLines)
    wow.known[1804] = true
    wow.itemNames[BOX] = "Ornate Bronze Lockbox"
    wow.itemNames[OTHER_BOX] = "Iron Lockbox"
    wow.itemNames[CLAM] = "Small Barnacled Clam"
    wow.lines[BOX] = boxLines or LOCKED
    wow.lines[OTHER_BOX] = LOCKED
    wow.lines[CLAM] = OPENS
    wow.bags[0] = { JUNK, BOX, CLAM, OTHER_BOX }
    wow.reads = 0
    local get = C_TooltipInfo.GetBagItem
    C_TooltipInfo.GetBagItem = function(...) wow.reads = wow.reads + 1; return get(...) end
    return boot()
end

-- The same world with the first box alone: once picked, it opens.
local function oneBox()
    local ns = world()
    wow.bags[0][4] = false
    wow.fire("BAG_UPDATE_DELAYED")
    return ns
end

-- The tooltip's lines as the button's OnEnter leaves them: its title, then every AddLine.
local function hover(button)
    GameTooltip.calls, GameTooltip.text = {}, nil
    button.scripts.OnEnter(button)
    local lines = { GameTooltip.text }
    for _, call in ipairs(GameTooltip.calls) do
        if call[1] == "AddLine" then lines[#lines + 1] = call[2] end
    end
    return lines
end

scenario("lockpick_pick_all_then_open", function()
    world()
    local b = UltimateRogueUILockpick
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.spell == 1804 and a.targetBag == 0 and a.targetSlot == 2 and b.count.text == 2,
        "picks the first locked box; two to handle")
    -- The pick lands: the box opens now. No bag update arrives, only the release of the box's slot.
    wow.lines[BOX] = OPENS
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.item == nil and a.targetBag == 0 and a.targetSlot == 4 and b.count.text == 2
        and b.icon.texture == 136058, "the next locked box before any opens: " .. tostring(kind))
    wow.lines[OTHER_BOX] = OPENS
    wow.fire("ITEM_LOCK_CHANGED", 0, 4)
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "0 2" and a.spell == nil and a.targetBag == nil and a.targetSlot == nil,
        "all picked: the same button opens the first: " .. tostring(kind) .. " " .. tostring(a.item))
    check(b.shown and b.icon.texture == C_Item.GetItemIconByID(BOX) and b.count.text == 2, "the box's own icon")
    wow.bags[0][2] = false
    wow.fire("BAG_UPDATE_DELAYED")
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "0 4", "then the next: " .. tostring(a.item))
    -- The clam opens but was never locked: not the button's business.
    wow.bags[0][4] = false
    wow.fire("BAG_UPDATE_DELAYED")
    kind = wow.resolve(b, "LeftButton")
    check(not b.shown and kind == nil and next(b.attributes) ~= nil and b.attributes.type == false,
        "nothing to pick or open: hidden and no action, so a key binding does nothing")
    noErrors("pick then open")
end)

-- On the owner's screen the button stayed on a box it had picked, whose tooltip still read Locked, and each press said
-- "Invalid target" (2027-01-02). Its own cast, or that very error, moves it on at once.
scenario("lockpick_moves_on_from_a_box_that_still_reads_locked", function()
    world()
    local b = UltimateRogueUILockpick
    local function at()
        local kind, a = wow.resolve(b, "LeftButton")
        return tostring(kind) .. " " .. tostring(a and (a.item or a.targetSlot))
    end
    local function pick(guid, pressed)
        if pressed then b.scripts.PreClick(b, "LeftButton", true) end
        wow.fire("UNIT_SPELLCAST_SENT", "player", "", guid, 1804)
        wow.advance(5)
        wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 1804)
    end
    pick("Cast-hand", false)
    check(at() == "spell 2", "a Pick Lock cast by hand went to a box the button does not know: " .. at())
    pick("Cast-1", true)
    check(at() == "spell 4", "the cast landed, the tooltip still reads Locked: the next box, not " .. at())
    b.scripts.PreClick(b, "LeftButton", true)
    wow.fire("UI_ERROR_MESSAGE", 1, "Out of range")
    check(at() == "spell 4", "another error changes nothing: " .. at())
    wow.fire("UI_ERROR_MESSAGE", 1, "Invalid target")
    check(at() == "item 0 2", "Invalid target: that box is picked too, so the first opens: " .. at())
    -- The first box was locked after all: once the press to open it is spent, it is picked again.
    b.scripts.PreClick(b, "LeftButton", true)
    wow.fire("BAG_UPDATE_DELAYED")
    check(at() == "spell 2", "still there and Locked after the press: picked again, not " .. at())
    b.scripts.PreClick(b, "LeftButton", true)
    wow.fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-2", 1804)
    wow.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-2", 1804)
    wow.fire("UI_ERROR_MESSAGE", 1, "Invalid target")
    check(at() == "spell 2", "interrupted, then another spell's error: still locked: " .. at())
    pick("Cast-3", true)
    check(at() == "item 0 2", "picked at last: " .. at())
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    b.scripts.PreClick(b, "LeftButton", true)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.fire("BAG_UPDATE_DELAYED")
    check(at() == "item 0 2", "a press in combat opens nothing and forgets nothing: " .. at())
    b.scripts.PreClick(b, "LeftButton", true)
    wow.advance(2)
    check(at() == "spell 2", "it did not open, no bag event: looked at again: " .. at())
    wow.fire("UI_ERROR_MESSAGE", 1, "Invalid target")
    check(at() == "spell 2", "the error of some other spell later changes nothing: " .. at())
    noErrors("stale tooltips")
end)

-- In game the box's slot is released before its tooltip loses "Locked", and no bag event follows the unlock. The
-- button must not stay on Pick Lock for a box picked already: a press would only raise the game's error.
scenario("lockpick_open_after_the_tooltip_lags", function()
    oneBox()
    local b = UltimateRogueUILockpick
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    check(wow.resolve(b, "LeftButton") == "spell", "released, still Locked: Pick Lock")
    wow.lines[BOX] = OPENS
    wow.advance(2)
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "0 2", "the unlock shows a moment later: Open, not "
        .. tostring(kind) .. " " .. tostring(a and (a.item or a.targetSlot)))
    check(wow.liveTimers("lockpick") == 0, "no recheck left running")
    noErrors("lag")
end)

-- A box picked before a reload or a login is open in the bags with no lock seen this session. A box from the list
-- opens; an item that only opens, such as the clam, is still not the button's business.
scenario("lockpick_opens_a_box_picked_before_reload", function()
    world(OPENS)
    local b = UltimateRogueUILockpick
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.targetSlot == 4, "the locked box first")
    wow.bags[0][4] = false
    wow.fire("BAG_UPDATE_DELAYED")
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "0 2", "then the picked box opens: " .. tostring(kind) .. " "
        .. tostring(a and (a.item or a.targetSlot)))
    check(hover(b)[1] == "Open: Ornate Bronze Lockbox", "named Open")
    noErrors("reload")
end)

scenario("lockpick_open_survives_a_move", function()
    oneBox()
    local b = UltimateRogueUILockpick
    local guids = { ["0:2"] = "box" }
    C_Item.GetItemGUID = function(loc) return guids[loc.bag .. ":" .. loc.slot] or ("other:" .. loc.bag .. loc.slot) end
    wow.fire("BAG_UPDATE_DELAYED")
    -- Picked, then sorted into bag 1 before the next scan.
    wow.bags[0][2] = false
    wow.bags[1] = { BOX }
    guids = { ["1:1"] = "box" }
    wow.lines[BOX] = OPENS
    wow.fire("BAG_UPDATE_DELAYED")
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "1 1", "the picked box opens wherever it went: " .. tostring(a.item))
    noErrors("move")
end)

-- The button cannot change its attributes in combat, so the slot it opens may hold something else by then. The
-- review's case: the picked box is moved in combat and Thistle Tea takes its slot; the key binding must use nothing.
scenario("lockpick_does_nothing_in_combat", function()
    local ns = oneBox()
    local b = UltimateRogueUILockpick
    local guids = { ["0:2"] = "box" }
    C_Item.GetItemGUID = function(loc) return guids[loc.bag .. ":" .. loc.slot] or ("other:" .. loc.bag .. loc.slot) end
    wow.fire("BAG_UPDATE_DELAYED")
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    check(wow.resolve(b, "LeftButton") == nil, "Pick Lock in combat: nothing")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.lines[BOX] = OPENS
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    check(wow.resolve(b, "LeftButton") == "item", "picked out of combat: Open")
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.bags[0][2] = ns.data.items.thistleTea
    wow.bags[1] = { BOX }
    guids = { ["1:1"] = "box" }
    wow.fire("BAG_UPDATE_DELAYED")
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == nil, "the box moved in combat, Thistle Tea in its slot: the binding uses nothing, not "
        .. tostring(kind) .. " " .. tostring(a and a.item))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "1 1", "after combat: opens the box where it went: " .. tostring(a.item))
    noErrors("combat")
end)

scenario("lockpick_refresh_on_release", function()
    oneBox()
    local b = UltimateRogueUILockpick
    local reads = wow.reads
    wow.fire("ITEM_LOCK_CHANGED", 0, 3)
    wow.fire("ITEM_LOCK_CHANGED", 1, 2)
    check(wow.reads == reads, "another slot's lock: no scan")
    wow.fire("ITEM_LOCK_CHANGED", wow.secret("bag"), wow.secret("slot"))
    check(wow.reads == reads, "a secret slot: no scan, no error")
    -- Pick Lock landed on slot 2 in combat: the scan waits for the end of the fight.
    wow.lines[BOX] = OPENS
    wow.combat = true
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    check(wow.reads == reads and b.attributes.type == "spell", "in combat: nothing read, nothing changed")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(wow.resolve(b, "LeftButton") == "item", "after combat: opens the picked box")
    noErrors("release")
end)

scenario("lockpick_tooltip_skill", function()
    oneBox()
    local b = UltimateRogueUILockpick
    wow.skills[633], wow.level = { 240, 300 }, 60
    local lines = hover(b)
    check(lines[1] == "Pick Lock: Ornate Bronze Lockbox" and lines[2] == "Lockpicking 240/300"
        and lines[3] == "Train at the Slag Pit barracks, Searing Gorge" and lines[4] == "Dented Footlockers, skill 225-300"
        and #lines == 4, "names the action, the box, the skill and where to raise it: " .. table.concat(lines, " | "))
    wow.skills[633], wow.level = { 240, 240 }, 48
    lines = hover(b)
    check(lines[2] == "Lockpicking 240/240" and lines[3] == "At cap: level up to raise it.", "at cap below the top level")
    wow.skills[633], wow.level = { 300, 300 }, 60
    lines = hover(b)
    check(#lines == 2 and lines[2] == "Lockpicking 300/300", "at the top level: no note")
    wow.skills[633] = { wow.secret("rank"), 300 }
    lines = hover(b)
    check(#lines == 1, "a secret rank: no skill line, no error")
    wow.skills[633] = nil
    check(#hover(b) == 1, "no skill line known: the action only")
    wow.skills[633] = { 240, 300 }
    wow.lines[BOX] = OPENS
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    check(hover(b)[1] == "Open: Ornate Bronze Lockbox", "after the pick: Open")
    noErrors("tooltip")
end)

-- Every CLICK binding in Bindings.xml presses a button Ultimate Rogue UI made, and the bag button has one.
scenario("lockpick_bindings_name_real_buttons", function()
    world()
    local file = assert(io.open(h.repo .. "/Bindings.xml"))
    local xml = file:read("a")
    file:close()
    local names = {}
    for name in xml:gmatch('name="CLICK ([%w_]+):LeftButton"') do
        names[#names + 1] = name
        check(_G[name] ~= nil, name .. " exists")
    end
    local bag = false
    for _, name in ipairs(names) do bag = bag or name == "UltimateRogueUILockpick" end
    check(bag, "the pick button has a binding")
    noErrors("bindings")
end)

-- Any item tooltip of a box (bags, links, loot, trade) gets one line: the skill it needs, and whether the player has
-- it now, in the theme's good or bad tone. A box picked already, any other item, a secret item and a player without
-- Pick Lock get nothing.
scenario("lockpick_item_tooltip_names_the_skill", function()
    local ns = world()
    wow.skills[633] = { 175, 300 }
    local STEEL, MITHRIL, CHEST = 4637, 5758, 13918
    local function line(itemID, data)
        local added = wow.itemTooltip(itemID, data)
        check(#added <= 1, "one line at most for " .. tostring(itemID))
        return added[1]
    end
    local function tone(added, name)
        local c = { ns.ui.Theme.ToneColor(name) }
        return added[2] == c[1] and added[3] == c[2] and added[4] == c[3]
    end
    local steel = line(STEEL)
    check(steel and steel[1] == "Lockpicking 175: can pick" and tone(steel, "good"), "met: can pick, good tone")
    local mithril = line(MITHRIL)
    check(mithril and mithril[1] == "Lockpicking 225: needs 50 more" and tone(mithril, "bad"), "unmet: the gap, bad tone")
    check(not tone(mithril, "good"), "the two tones differ")
    local chest = line(CHEST)
    check(chest and chest[1] == "Lockpicking 250: needs 75 more", "a fishing chest too")
    wow.lines[BOX] = OPENS
    check(line(BOX) == nil, "a box picked already: nothing")
    check(line(JUNK) == nil, "not a box: nothing")
    check(line(nil, { type = 0, id = wow.secret("id"), lines = {} }) == nil, "a secret item: nothing, no error")
    wow.skills[633] = { wow.secret("rank"), 300 }
    local plain = line(STEEL)
    check(plain and plain[1] == "Lockpicking 175" and tone(plain, "normal"), "a secret skill: the requirement alone")
    wow.known[1804] = nil
    check(line(STEEL) == nil, "no Pick Lock: nothing")
    wow.known[1804] = true
    ns.platform.SetEnabled("lockpick", false)
    check(line(STEEL) == nil, "lockpicking off: nothing")
    noErrors("item tooltip")
end)

-- A box the skill does not reach yet keeps the button in sight, grey and with no action, and its tooltip names each
-- such box with the skill it needs and where to raise the skill.
scenario("lockpick_lists_boxes_it_cannot_pick", function()
    world()
    local HEAVY, MITHRIL = 16885, 5758
    local RED = { r = 1, g = 0.125, b = 0.125 }
    local function unmet(need) return { { leftText = "Locked", leftColor = WHITE }, { leftText = "Requires Lockpicking (" .. need .. ")", leftColor = RED } } end
    wow.itemNames[HEAVY], wow.itemNames[MITHRIL] = "Heavy Junkbox", "Mithril Lockbox"
    wow.lines[HEAVY], wow.lines[MITHRIL] = unmet(250), unmet(225)
    wow.skills[633], wow.level = { 210, 300 }, 60
    wow.bags[0] = { JUNK, HEAVY, MITHRIL, HEAVY }
    wow.bags[1] = nil
    wow.fire("BAG_UPDATE_DELAYED")
    local b = UltimateRogueUILockpick
    check(b.shown and wow.resolve(b, "LeftButton") == nil and b.attributes.type == false,
        "shown, but a press does nothing")
    local grey = nil
    for _, call in ipairs(b.icon.calls) do if call[1] == "SetDesaturated" then grey = call[2] end end
    check(grey == true and b.icon.texture == C_Item.GetItemIconByID(MITHRIL), "grey, the nearest box's icon")
    local lines = hover(b)
    check(lines[1] == "Cannot pick yet" and lines[2] == "Lockpicking 210/300"
        and lines[3] == "Mithril Lockbox: needs 225 (15 more)" and lines[4] == "Heavy Junkbox: needs 250 (40 more)"
        and lines[5] == "Train at the Slag Pit tunnels, Searing Gorge" and lines[6] == "Dented Footlockers, skill 200-225"
        and #lines == 6, "each box once, nearest first, then where to train: " .. table.concat(lines, " | "))
    -- Skill up: Mithril is in reach now and the button picks it, still naming the Heavy Junkbox.
    wow.skills[633] = { 225, 300 }
    wow.lines[MITHRIL] = LOCKED
    wow.fire("SKILL_LINES_CHANGED")
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.targetBag == 0 and a.targetSlot == 3, "the box in reach is picked")
    grey = nil
    for _, call in ipairs(b.icon.calls) do if call[1] == "SetDesaturated" then grey = call[2] end end
    check(grey == false, "in colour while it acts")
    lines = hover(b)
    check(lines[1] == "Pick Lock: Mithril Lockbox" and lines[3] == "Heavy Junkbox: needs 250 (25 more)",
        "the action, then the box still out of reach: " .. table.concat(lines, " | "))
    noErrors("unmet")
end)

-- The bag scan reads the tooltip of an item that is no box once, not on every bag change; boxes are read every time.
scenario("lockpick_reads_each_item_once", function()
    world()
    local SELL = { { leftText = "Sell Price: 1", leftColor = WHITE } }
    wow.bags[0], wow.bags[1] = {}, nil
    for i = 1, 10 do
        wow.bags[0][i] = 3000 + i
        wow.lines[3000 + i] = SELL
    end
    wow.bags[0][11] = BOX
    local reads = wow.reads
    wow.fire("BAG_UPDATE_DELAYED")
    check(wow.reads - reads == 11, "the first scan reads every item: " .. (wow.reads - reads))
    reads = wow.reads
    wow.fire("BAG_UPDATE_DELAYED")
    check(wow.reads - reads == 1, "the next reads the box only: " .. (wow.reads - reads))
    check(wow.resolve(UltimateRogueUILockpick, "LeftButton") == "spell", "still picks the box")
    noErrors("reads")
end)

-- Where to raise the skill: the spot whose range holds it, one in the player's zone first, then one for the player's
-- side, then the hardest boxes. None at the cap, nor without Pick Lock.
scenario("lockpick_next_spot", function()
    world()
    local b = UltimateRogueUILockpick
    local function spot()
        local lines = hover(b)
        return lines[#lines - 1], lines[#lines]
    end
    wow.level = 60
    wow.skills[633], wow.faction = { 1, 300 }, "Horde"
    check(spot() == "Train at the Ratchet pirate ship, The Barrens", "Horde from 1: the Barrens ship")
    wow.faction = "Alliance"
    check(spot() == "Train at Alther's Mill, Redridge Mountains", "Alliance from 1: the mill")
    wow.skills[633] = { 100, 300 }
    check(spot() == "Train at Lake Everstill, Redridge Mountains", "Alliance at 100: Lake Everstill")
    wow.mapID = 1442
    check(spot() == "Train at Windshear Crag, Stonetalon Mountains", "in Stonetalon: the spot there")
    wow.mapID = nil
    wow.skills[633] = { 120, 300 }
    local place, boxes = spot()
    check(place == "Train at Durnholde Keep, Hillsbrad Foothills" and boxes == "Battered Footlockers, skill 110-175",
        "at 120: the hardest boxes in range")
    wow.skills[633], wow.level = { 120, 120 }, 24
    local lines = hover(b)
    check(lines[#lines] == "At cap: level up to raise it.", "at the cap: no spot")
    noErrors("spot")
end)

-- The data behind the lines: every box once with a skill the client could ask; for either side, a spot for every skill
-- from 1 to 299, each a point on a zone map.
scenario("lockpick_data_covers_every_skill", function()
    local ns = boot(nil)
    local seen = {}
    for _, box in ipairs(ns.data.lockboxes) do
        check(not seen[box.itemID] and box.skill >= 1 and box.skill <= 300 and box.name ~= "", box.name .. ": once, 1-300")
        seen[box.itemID] = true
    end
    for _, side in ipairs({ "Alliance", "Horde" }) do
        for rank = 1, 299 do
            local found = false
            for _, spot in ipairs(ns.data.lockpickSpots) do
                found = found or spot.from <= rank and rank < spot.to and (spot.faction == nil or spot.faction == side)
            end
            check(found, side .. ": a spot at " .. rank)
        end
    end
    for _, spot in ipairs(ns.data.lockpickSpots) do
        check(spot.x > 0 and spot.x < 1 and spot.y > 0 and spot.y < 1 and spot.mapID > 0, spot.place .. ": a map point")
    end
    noErrors("data")
end)
