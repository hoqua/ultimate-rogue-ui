-- Forever keeps a class imbue and a temporary buff on each weapon independently.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local Weapons = platform.Feature("weapons", {
    title = "Poisons & Buffs",
    tab = "bags",
    icon = { spell = data.poisons[1].spellID },
    description = "Poisons and stones in one click, with a warning, so you never fight with bare blades.",
    defaults = {
        enabled = true,
        warnMinutes = 3,
        warnCharges = 10,
        sound = "alarm3",
        -- By inventory slot. choice: a poison family, such as "deadly", for the best rank you carry, or an item ID for
        -- that rank only. buffChoice: a stone's or oil's item ID, or nil for the best stone that fits the weapon.
        -- applied and buffApplied: the item RogueUI last saw applied.
        choice = {},
        applied = {},
        buffChoice = {},
        buffApplied = {},
    },
    options = {
        { key = "warnMinutes", kind = "range", label = "Warn minutes before it ends (0: never)",
            min = 0, max = 15, step = 1 },
        { key = "warnCharges", kind = "range", label = "Warn at charges left (0: never)", min = 0, max = 50, step = 5 },
        { key = "sound", kind = "sound", label = "Warning sound",
            shown = function(db) return db.warnMinutes > 0 or db.warnCharges > 0 end },
    },
})

-- The poison button and the smaller stone or oil button beside it, in pixels; the time left shows under each.
local SIZE, SMALL, TIME = 36, 27, 14
-- A coat that reads missing this many seconds is gone. Warnings wait this many seconds after a loading screen.
local GONE, QUIET = 2, 5
-- A poison or stone lasts 30 minutes: the bar that draws a secret time left spans that many ms.
local FULL = 1800000
-- RogueUI answers the game's "Replace?" only this many seconds after its own click.
local REPLACE = 1.5

local hands = {
    { id = 16, key = "MainHand", slotName = "MAINHANDSLOT", name = "main hand" },
    { id = 17, key = "OffHand", slotName = "SECONDARYHANDSLOT", name = "off hand" },
}
local poisonSpell, poisonByEnchant, buffByEnchant, stoneOf, topRank, buffs, sample = {}, {}, {}, {}, {}, {}, {}
for _, poison in ipairs(data.poisons) do
    poisonSpell[poison.itemID] = poison.spellID
    if poison.enchantID then poisonByEnchant[poison.enchantID] = poison.itemID end
    if not topRank[poison.kind] or poison.rank > topRank[poison.kind].rank then topRank[poison.kind] = poison end
end
for _, stone in ipairs(data.stones) do
    buffs[#buffs + 1] = stone
    stoneOf[stone.itemID] = stone
    if stone.enchantID then buffByEnchant[stone.enchantID] = stone.itemID end
    if not stone.manual then sample[stone.kind] = stone.itemID end
end
for _, oil in ipairs(data.oils) do buffs[#buffs + 1] = oil end

local db, frame, bags, events, ticker, pending, loading, quietUntil
local function weaponKind(id)
    local weapon = GetInventoryItemID("player", id)
    if Secret.Is(weapon) or not weapon then return end
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(weapon)
    if class ~= Enum.ItemClass.Weapon then return end
    local w = Enum.ItemWeaponSubclass
    if sub == w.Mace1H or sub == w.Unarmed then return "weight" end
    if sub == w.Dagger or sub == w.Sword1H or sub == w.Axe1H then return "sharpening" end
end

-- Whether the buff item goes on a weapon of this kind: oils on any, stones by their kind.
local function fits(item, weapon)
    local stone = stoneOf[item]
    return not stone or stone.kind == weapon or stone.kind == "any" and weapon ~= nil
end

local function carried()
    local items = {}
    for _, item in ipairs(platform.Bags.Items()) do items[item.itemID] = true end
    return items
end

-- The item ID of the highest rank you carry among entries that want accepts. Manual items never come by themselves.
local function best(list, items, want)
    local found
    for _, entry in ipairs(list) do
        if items[entry.itemID] and not entry.manual and want(entry) and (not found or entry.rank > found.rank) then
            found = entry
        end
    end
    return found and found.itemID
end

-- A stone or oil is used by name: SECURE_ACTIONS.item hands the name to C_Item.UseItemByName (SecureTemplates.lua:
-- 418-439), so the click still works after the bound stack runs out mid-fight while another item of that name is in
-- the bags, such as Forever's own Rough and Elemental stones. A poison is used by ID: each rank has its own name.
local function bind(slot, item)
    local use = item and (not slot.poison and C_Item.GetItemNameByID(item) or "item:" .. item)
    slot.item = item
    if use == slot.use then return end
    slot.use = use
    slot.button:SetAttributes({ type1 = item and "item" or false, item1 = use or false,
        ["target-slot1"] = item and slot.hand.id or false })
end

local function selectItems(hand, items)
    local id = hand.id
    hand.kind = weaponKind(id)
    local poison, buff = db.choice[id], db.buffChoice[id]
    if type(poison) == "string" then
        local family = poison
        poison = best(data.poisons, items, function(p) return p.kind == family end)
            or (topRank[family] and topRank[family].itemID)
    end
    if buff and not fits(buff, hand.kind) then buff = nil end
    bind(hand.poison, poison)
    bind(hand.buff, buff or best(data.stones, items, function(stone) return fits(stone.itemID, hand.kind) end))
end

local function itemIcon(item)
    if item then return C_Item.GetItemIconByID(item) end
end

-- Read both rows, even in combat when available. A read fails as a whole when it cannot tell the rows apart.
local function readHand(hand)
    local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot[hand.key])
    if ok and Secret.Is(list) then return false end
    if not ok or type(list) ~= "table" then list = {} end
    local poison, buff
    for _, e in ipairs(list) do
        if Secret.Is(e) or Secret.Is(e.hasEnchant) or Secret.Is(e.enchantType) then return false end
        if e.hasEnchant then
            if e.enchantType == Enum.ItemEnchantType.Imbue then poison = e end
            if e.enchantType == Enum.ItemEnchantType.Temporary then buff = e end
        end
    end
    -- PaperDoll returns only one effect, imbue first. A known poison ID can fill a missing imbue
    -- even alongside a stone. Never count the same effect twice.
    if not poison then
        local found, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, hand.id)
        if not found and not ok then return false end
        if found and not Secret.Is(info) and info and not Secret.Is(info.enchantID) then
            local e = { enchantID = info.enchantID, timeLeft = info.remainingTimeMs, charges = info.chargesRemaining }
            if poisonByEnchant[e.enchantID] then poison = e
            elseif not buff then buff = e end
        end
    end
    return true, poison, buff
end

-- Everything RogueUI knows about the coat on a slot, so a new coat or weapon starts clean.
local function forget(slot)
    slot.enchant, slot.active, slot.icon, slot.ends, slot.left = nil, nil, nil, nil, nil
    slot.count, slot.charged, slot.plain, slot.warned, slot.lostAt = nil, false, false, false, nil
end

-- What one read says about the coat on a slot; e is nil when there is none. Time and charges may read secret: the own
-- countdown then goes on, and a coat with no countdown keeps the secret time for the bar. A poison that read charges
-- before is spent at 0 charges; one that never did may read 0 its whole life.
local function remember(slot, e)
    local enchant = e and not Secret.Is(e.enchantID) and e.enchantID
    if e and enchant ~= slot.enchant then forget(slot) end
    local time, charges = e and e.timeLeft, e and e.charges
    local plain = e and not Secret.Is(time)
    local spent = slot.charged and not Secret.Is(charges) and charges == 0
    if not e or plain and time <= 0 or spent then
        -- The enchant and whether it read charges stay, so a spent coat still on the blade stays spent.
        if slot.ends or slot.left then
            slot.lostAt, slot.lostName = GetTime(), slot.active and C_Item.GetItemNameByID(slot.active)
            slot.active, slot.icon, slot.ends, slot.left, slot.count, slot.warned = nil, nil, nil, nil, nil, false
        end
        return
    end
    slot.lostAt, slot.enchant, slot.plain = nil, enchant, plain
    -- The enchant ID names classic poisons and stones even after /reload or a coat put on outside RogueUI. Other
    -- effects use the live enchant texture. Ignore saved names that disagree with it.
    local icon = not Secret.Is(e.enchantIconID) and e.enchantIconID
    local item = (slot.poison and poisonByEnchant or buffByEnchant)[enchant]
    if not item then
        local applied = db[slot.applied][slot.hand.id]
        if not icon or icon == 0 or icon == itemIcon(applied) then item = applied end
    end
    slot.active = item
    slot.icon = itemIcon(item) or (icon and icon > 0 and icon)
    if plain then slot.ends, slot.left = GetTime() + time / 1000, nil else slot.left = time end
    if Secret.Is(charges) then
        slot.count = charges
    else
        slot.charged = slot.charged or (charges or 0) > 0
        slot.count = charges and charges > 0 and charges or nil
    end
end

-- name is the coat's item name, or nil when RogueUI does not know it.
local function say(slot, name, line, ...)
    name = name or (slot.poison and "Poison" or "Weapon buff")
    print(("RogueUI: %s on your %s " .. line):format(name, slot.hand.name, ...))
    platform.Sound.Play(db.sound)
end

-- After a read that succeeded: once per coat when it runs low by time or charges, and once when it is gone. Charges
-- and time warn only from plain reads. Loading screens and the moments after them stay silent.
local function warn(slot, seconds)
    local minutes, charges = db.warnMinutes, db.warnCharges
    if loading or GetTime() < quietUntil or minutes == 0 and charges == 0 then
        slot.lostAt = nil
        return
    end
    if slot.lostAt then
        if GetTime() - slot.lostAt >= GONE then
            say(slot, slot.lostName, "has worn off.")
            slot.lostAt = nil
        end
        return
    end
    local count = not Secret.Is(slot.count) and slot.count
    -- Nothing plain to judge by: the coat keeps whether it was warned.
    if not slot.plain and not count then return end
    local name = slot.active and C_Item.GetItemNameByID(slot.active)
    local lowCharges = charges > 0 and count and count <= charges
    local lowTime = minutes > 0 and slot.plain and seconds > 0 and seconds < minutes * 60
    if (lowCharges or lowTime) and not slot.warned then
        if lowCharges then say(slot, name, "has %d charges left.", count)
        else say(slot, name, "wears off in %d min.", math.ceil(seconds / 60)) end
    end
    slot.warned = lowCharges or lowTime
end

local function update(slot, readable, e)
    local hand, button = slot.hand, slot.button
    if readable then remember(slot, e) end
    local seconds = slot.ends and math.ceil(slot.ends - GetTime()) or 0
    local active = seconds > 0 or slot.left ~= nil
    local icon = active and slot.icon
    if not icon then
        if slot.poison then icon = GetInventoryItemTexture("player", hand.id)
        else icon = itemIcon(slot.item or sample[hand.kind or "sharpening"]) end
    end
    button:SetIcon(icon or select(2, GetInventorySlotInfo(hand.slotName)))
    local count
    if active then
        if slot.poison then count = slot.count end
    elseif slot.item then
        count = C_Item.GetItemCount(slot.item)
    end
    button:SetCount(count)
    button.icon:SetAlpha((active or slot.poison) and 1 or (slot.item and 0.6 or 0.25))
    slot.time:SetText(seconds > 0 and (seconds > 60 and math.ceil(seconds / 60) .. "m" or seconds .. "s") or nil)
    -- The client draws a secret time left that no countdown of RogueUI's covers.
    local drawn = seconds <= 0 and slot.left ~= nil
    if drawn then slot.bar:SetValue(slot.left) end
    slot.bar:SetShown(drawn)
    if readable then warn(slot, seconds) end
end

local function refresh()
    for _, hand in ipairs(hands) do
        -- A coat leaves with its weapon: a swap is not a poison wearing off.
        local weapon = GetInventoryItemID("player", hand.id)
        if not Secret.Is(weapon) and weapon ~= hand.weapon then
            hand.weapon = weapon
            forget(hand.poison)
            forget(hand.buff)
        end
        local readable, poison, buff = readHand(hand)
        update(hand.poison, readable, poison)
        update(hand.buff, readable, buff)
    end
end

local function refreshItems()
    if not InCombatLockdown() then
        local items = carried()
        for _, hand in ipairs(hands) do selectItems(hand, items) end
    end
    refresh()
end

-- Each poison family you carry: its best rank, and when you carry more than one rank, each rank on its own.
local function poisonMenu(selected, items, choose)
    local menu, ranks, order = {}, {}, {}
    for _, poison in ipairs(data.poisons) do
        if items[poison.itemID] then
            if not ranks[poison.kind] then ranks[poison.kind], order[#order + 1] = {}, poison.kind end
            table.insert(ranks[poison.kind], 1, poison.itemID)
        end
    end
    for _, kind in ipairs(order) do
        local list, total = ranks[kind], 0
        for _, id in ipairs(list) do total = total + C_Item.GetItemCount(id) end
        local family = (C_Item.GetItemNameByID(list[1]) or "Poison"):gsub(" [IVX]+$", "")
        menu[#menu + 1] = { text = family .. ", best rank (" .. total .. ")", icon = itemIcon(list[1]),
            checked = selected == kind, onClick = function() choose(kind) end }
        for i = 1, #list > 1 and #list or 0 do
            local id = list[i]
            menu[#menu + 1] = {
                text = (C_Item.GetItemNameByID(id) or id) .. " (" .. C_Item.GetItemCount(id) .. ")",
                icon = itemIcon(id), checked = selected == id, onClick = function() choose(id) end,
            }
        end
    end
    return menu
end

local function buffMenu(hand, selected, items, choose)
    if selected and not fits(selected, hand.kind) then selected = nil end
    local menu = { { text = "Auto (best stone)", checked = not selected, onClick = function() choose(nil) end } }
    for _, entry in ipairs(buffs) do
        local id = entry.itemID
        if items[id] and fits(id, hand.kind) then
            menu[#menu + 1] = {
                text = (C_Item.GetItemNameByID(id) or id) .. " (" .. C_Item.GetItemCount(id) .. ")",
                icon = itemIcon(id), checked = selected == id, onClick = function() choose(id) end,
            }
        end
    end
    return menu
end

local function openMenu(slot)
    local hand, items = slot.hand, carried()
    local function choose(value)
        if InCombatLockdown() then return end
        db[slot.choice][hand.id] = value
        refreshItems()
    end
    local selected = db[slot.choice][hand.id]
    local menu = slot.poison and poisonMenu(selected, items, choose) or buffMenu(hand, selected, items, choose)
    if #menu == 0 then
        print("RogueUI: no poisons in your bags.")
    elseif not slot.poison and #menu == 1 and not db[slot.choice][hand.id] then
        print("RogueUI: no matching stones or oils in your bags.")
    else
        ui.Menu(slot.button, menu)
    end
end

local function onCast(_, _, spellID)
    if not pending or Secret.Is(spellID) then return end
    local item, slot = pending.item, pending.slot
    local spell = poisonSpell[item] or select(2, C_Item.GetItemSpell(item))
    if spell and spellID == spell then
        db[slot.applied][slot.hand.id] = item
        pending = nil
        refresh()
    end
end

-- Recoating a poisoned weapon makes the game ask "Replace?" (GameDialogDefs.lua:2163-2168). RogueUI says yes with the
-- game's own call, only a moment after its own poison click and only when the coat it replaces is a poison, never a
-- stone or an oil. The click makes the replacement a poison. The game hides its dialog once the cast starts
-- (Blizzard_Game/Classic/EventImplementation.lua:41-45).
local function onReplace(existing)
    if not pending or not pending.slot.poison or GetTime() - pending.at > REPLACE or Secret.Is(existing) then return end
    if type(existing) == "string" and existing:find("Poison", 1, true) then C_Item.ReplaceEnchant() end
end

local function newSlot(hand, poison)
    local button = ui.ActionButton(frame, { name = "RogueUIWeapons" .. hand.key .. (poison and "" or "Buff") })
    local slot = { hand = hand, button = button, poison = poison, choice = poison and "choice" or "buffChoice",
        applied = poison and "applied" or "buffApplied" }
    forget(slot)
    slot.time = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slot.time:SetPoint("TOP", button, "BOTTOM", 0, -2)
    -- In the time's place, shown only while the time reads secret and RogueUI has no countdown of its own.
    slot.bar = ui.Bar(button, { kind = "duration" })
    slot.bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    slot.bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
    slot.bar:SetHeight(4)
    slot.bar:SetRange(0, FULL)
    slot.bar:Hide()
    button:SetScript("PostClick", function(_, mouse, down)
        if down then return end
        if mouse == "RightButton" and not InCombatLockdown() then openMenu(slot)
        elseif mouse == "LeftButton" and slot.item then pending = { slot = slot, item = slot.item, at = GetTime() } end
    end)
    return slot
end

-- As tall as the buttons and the time under them, so the part below in the column clears the time.
local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(2 * (SIZE + SMALL) + 20, SIZE + TIME)
    local previous
    for _, hand in ipairs(hands) do
        hand.poison, hand.buff = newSlot(hand, true), newSlot(hand, false)
        hand.poison.button:SetSize(SIZE, SIZE)
        hand.buff.button:SetSize(SMALL, SMALL)
        if previous then hand.poison.button:SetPoint("LEFT", previous, "RIGHT", 12, 0)
        else hand.poison.button:SetPoint("TOPLEFT", frame, "TOPLEFT") end
        hand.buff.button:SetPoint("LEFT", hand.poison.button, "RIGHT", 4, 0)
        previous = hand.buff.button
    end
end

function Weapons:OnEnable(saved)
    db = saved
    if not frame then build() end
    -- Right of the column under the character, beside the energy.
    ui.anchors.Column.Dock(frame, "weapons")
    frame:Show()
    loading, quietUntil = false, 0
    bags = platform.Bags.OnChange(refreshItems)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast, WEAPON_SLOT_CHANGED = refresh,
        PLAYER_EQUIPMENT_CHANGED = refreshItems, PLAYER_REGEN_ENABLED = refreshItems,
        PLAYER_ENTERING_WORLD = refreshItems, REPLACE_ENCHANT = onReplace,
        LOADING_SCREEN_ENABLED = function() loading = true end,
        LOADING_SCREEN_DISABLED = function() loading, quietUntil = false, GetTime() + QUIET end }, "player")
    ticker = C_Timer.NewTicker(1, refresh)
    refreshItems()
end

-- The warning reads its options as it goes.
function Weapons:OnSettings() end

function Weapons:OnDisable()
    if bags then bags.Stop() end
    if events then events.Stop() end
    if ticker then ticker:Cancel() end
    if frame then frame:Hide() end
    pending = nil
end
