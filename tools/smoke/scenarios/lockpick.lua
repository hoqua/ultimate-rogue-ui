-- Scenarios for features/lockpick's bag button: pick a box, then open the box it picked; its key binding; its tooltip
-- with the Lockpicking skill. The trade button and the deletion queue are in weapons.lua.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local BOX, OTHER_BOX, CLAM, JUNK = 4632, 4634, 5523, 2589
local WHITE = { r = 1, g = 1, b = 1 }
local LOCKED = { { leftText = "Locked", leftColor = WHITE }, { leftText = "Requires Lockpicking (1)", leftColor = WHITE } }
local OPENS = { { leftText = "<Right Click to Open>", leftColor = WHITE } }

-- Pick Lock known; bag 0 holds junk, a locked box, a clam that opens and was never locked, and another locked box.
local function world()
    wow.known[1804] = true
    wow.itemNames[BOX] = "Ornate Bronze Lockbox"
    wow.itemNames[OTHER_BOX] = "Iron Lockbox"
    wow.itemNames[CLAM] = "Small Barnacled Clam"
    wow.lines[BOX] = LOCKED
    wow.lines[OTHER_BOX] = LOCKED
    wow.lines[CLAM] = OPENS
    wow.bags[0] = { JUNK, BOX, CLAM, OTHER_BOX }
    wow.reads = 0
    local get = C_TooltipInfo.GetBagItem
    C_TooltipInfo.GetBagItem = function(...) wow.reads = wow.reads + 1; return get(...) end
    return boot()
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

scenario("lockpick_pick_then_open", function()
    world()
    local b = RogueUILockpick
    local kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.spell == 1804 and a.targetBag == 0 and a.targetSlot == 2 and b.count.text == 2,
        "picks the first locked box; two to handle")
    -- The pick lands: the box opens now. No bag update arrives, only the release of the box's slot.
    wow.lines[BOX] = OPENS
    wow.fire("ITEM_LOCK_CHANGED", 0, 2)
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "item" and a.item == "0 2" and a.spell == nil and a.targetBag == nil and a.targetSlot == nil,
        "the same button opens the picked box: " .. tostring(kind) .. " " .. tostring(a.item))
    check(b.shown and b.icon.texture == C_Item.GetItemIconByID(BOX) and b.count.text == 2, "the box's own icon")
    -- Looted: the box leaves the bags, the button picks the next one.
    wow.bags[0][2] = false
    wow.fire("BAG_UPDATE_DELAYED")
    kind, a = wow.resolve(b, "LeftButton")
    check(kind == "spell" and a.item == nil and a.targetBag == 0 and a.targetSlot == 4 and b.icon.texture == 136058,
        "next box: Pick Lock again")
    -- The clam opens but was never locked: not the button's business.
    wow.lines[OTHER_BOX] = {}
    wow.fire("BAG_UPDATE_DELAYED")
    kind = wow.resolve(b, "LeftButton")
    check(not b.shown and kind == nil and next(b.attributes) ~= nil and b.attributes.type == false,
        "nothing to pick or open: hidden and no action, so a key binding does nothing")
    noErrors("pick then open")
end)

scenario("lockpick_open_survives_a_move", function()
    world()
    local b = RogueUILockpick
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
    local ns = world()
    local b = RogueUILockpick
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
    world()
    local b = RogueUILockpick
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
    world()
    local b = RogueUILockpick
    wow.skills[633], wow.level = { 240, 300 }, 60
    local lines = hover(b)
    check(lines[1] == "Pick Lock: Ornate Bronze Lockbox" and lines[2] == "Lockpicking 240/300" and #lines == 2,
        "names the action, the box and the skill: " .. table.concat(lines, " | "))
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

-- Every CLICK binding in Bindings.xml presses a button RogueUI made, and the bag button has one.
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
    for _, name in ipairs(names) do bag = bag or name == "RogueUILockpick" end
    check(bag, "the pick button has a binding")
    noErrors("bindings")
end)
