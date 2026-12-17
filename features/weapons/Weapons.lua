-- Forever keeps a class imbue and a temporary buff on each weapon independently.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local Weapons = platform.Feature("weapons", {
    title = "Poisons & Buffs",
    icon = { spell = data.poisons[1].spellID },
    description = "Left-click a weapon to apply poison or the smaller icon for a stone or oil. Right-click to choose"
        .. " from your bags. Auto picks the highest-tier matching stone. Each effect has its own warning.",
    defaults = {
        enabled = true,
        warnMinutes = 3,
        sound = "alarm3",
        size = 36,
        -- By inventory slot: the item a left click applies, and the item RogueUI last saw applied.
        choice = {},
        applied = {},
        buffChoice = {},
        buffApplied = {},
        -- Right of the energy bar.
        layout = { point = { "CENTER", "UIParent", "CENTER", 208, -88 } },
    },
    options = {
        { key = "warnMinutes", kind = "range", label = "Warn minutes before it ends (0: never)",
            min = 0, max = 15, step = 1 },
        { key = "sound", kind = "sound", label = "Warning sound" },
        { key = "size", kind = "range", label = "Button size", min = 24, max = 64, step = 2 },
    },
})

local hands = {
    { id = 16, key = "MainHand", slotName = "MAINHANDSLOT", name = "main hand" },
    { id = 17, key = "OffHand", slotName = "SECONDARYHANDSLOT", name = "off hand" },
}
local poisonSpell, poisonByEnchant, buffs, stoneKind = {}, {}, {}, {}
for _, poison in ipairs(data.poisons) do
    poisonSpell[poison.itemID] = poison.spellID
    if poison.enchantID then poisonByEnchant[poison.enchantID] = poison.itemID end
end
for _, stone in ipairs(data.stones) do
    buffs[#buffs + 1] = stone
    stoneKind[stone.itemID] = stone.kind
end
for _, oil in ipairs(data.oils) do buffs[#buffs + 1] = oil end

local db, frame, bags, events, ticker, pending
local function weaponKind(id)
    local weapon = GetInventoryItemID("player", id)
    if Secret.Is(weapon) or not weapon then return end
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(weapon)
    if class ~= Enum.ItemClass.Weapon then return end
    local w = Enum.ItemWeaponSubclass
    if sub == w.Mace1H or sub == w.Unarmed then return "weight" end
    if sub == w.Dagger or sub == w.Sword1H or sub == w.Axe1H then return "sharpening" end
end

local function carried()
    local items = {}
    for _, item in ipairs(platform.Bags.Items()) do items[item.itemID] = true end
    return items
end

local function bestStone(kind, items)
    if not kind then return end
    for i = #data.stones, 1, -1 do
        local stone = data.stones[i]
        if stone.kind == kind and not stone.manual and items[stone.itemID] then return stone.itemID end
    end
end

local function bind(slot, item)
    if item == slot.item then return end
    slot.item = item
    slot.button:SetAttributes({ type1 = item and "item" or false, item1 = item and "item:" .. item or false,
        ["target-slot1"] = item and slot.hand.id or false })
end

local function selectItems(hand, items)
    if InCombatLockdown() then return end
    local id = hand.id
    hand.kind = weaponKind(id)
    local choice = db.buffChoice[id]
    if choice and stoneKind[choice] and stoneKind[choice] ~= hand.kind then choice = nil end
    bind(hand.poison, db.choice[id])
    bind(hand.buff, choice or bestStone(hand.kind, items))
end

local function itemIcon(item)
    if item then return C_Item.GetItemIconByID(item) end
end

-- Read both rows, even in combat when available. Do not replace a known timer with a secret or a failed read.
local function readHand(hand)
    local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot[hand.key])
    if not ok or Secret.Is(list) or type(list) ~= "table" then return false end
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
        if found and not Secret.Is(info) and info and not Secret.Is(info.enchantID) then
            local e = { enchantID = info.enchantID, timeLeft = info.remainingTimeMs, charges = info.chargesRemaining }
            if poisonByEnchant[e.enchantID] then poison = e
            elseif not buff then buff = e end
        end
    end
    return true, poison, buff
end

local function update(slot, readable, e)
    local hand, button = slot.hand, slot.button
    local id, now = hand.id, GetTime()
    if readable and (not e or not Secret.Is(e.timeLeft)) then
        slot.ends = e and e.timeLeft > 0 and now + e.timeLeft / 1000 or nil
        if e then
            local enchant = not Secret.Is(e.enchantID) and e.enchantID
            local icon = not Secret.Is(e.enchantIconID) and e.enchantIconID
            local item = slot.poison and poisonByEnchant[enchant]
            if not item then
                local applied = db[slot.applied][id]
                if not icon or icon == 0 or icon == itemIcon(applied) then item = applied end
            end
            slot.active = item
            slot.icon = itemIcon(item) or (icon and icon > 0 and icon)
            slot.charges = not Secret.Is(e.charges) and e.charges and e.charges > 0 and e.charges
            if slot.enchant ~= enchant then slot.warned = false end
            slot.enchant = enchant
        end
    end
    local seconds = slot.ends and math.ceil(slot.ends - now) or 0
    local active = seconds > 0
    local weapon = GetInventoryItemTexture("player", id)
    local bare = slot.poison and weapon or nil
    if not slot.poison then bare = itemIcon(slot.item) or itemIcon(data.stones[1].itemID) end
    button:SetIcon(active and slot.icon or bare or select(2, GetInventorySlotInfo(hand.slotName)))
    local count
    if active then
        if slot.poison then count = slot.charges or nil end
    elseif slot.item then
        count = C_Item.GetItemCount(slot.item)
    end
    button:SetCount(count)
    button.icon:SetAlpha((active or slot.poison) and 1 or (slot.item and 0.6 or 0.25))
    slot.time:SetText(active and (seconds > 60 and math.ceil(seconds / 60) .. "m" or seconds .. "s") or nil)
    if InCombatLockdown() or not readable or (e and Secret.Is(e.timeLeft)) then return end
    local low = active and seconds < db.warnMinutes * 60
    if low and not slot.warned then
        local name = slot.active and C_Item.GetItemNameByID(slot.active) or (slot.poison and "Poison" or "Weapon buff")
        print(("RogueUI: %s on your %s wears off in %d min."):format(name, hand.name, math.ceil(seconds / 60)))
        platform.Sound.Play(db.sound)
    end
    slot.warned = low
end

local function refresh()
    for _, hand in ipairs(hands) do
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

local function openMenu(slot)
    local hand, items, menu = slot.hand, carried(), {}
    local function choose(item)
        if InCombatLockdown() then return end
        db[slot.choice][hand.id] = item
        refreshItems()
    end
    local selected = db[slot.choice][hand.id]
    if not slot.poison then
        menu[1] = { text = "Auto (best stone)", checked = not selected, onClick = function() choose(nil) end }
    end
    for _, entry in ipairs(slot.poison and data.poisons or buffs) do
        local id = entry.itemID
        if items[id] and (not stoneKind[id] or stoneKind[id] == hand.kind) then
            menu[#menu + 1] = {
                text = (C_Item.GetItemNameByID(id) or id) .. " (" .. C_Item.GetItemCount(id) .. ")",
                icon = itemIcon(id), checked = selected == id, onClick = function() choose(id) end,
            }
        end
    end
    if #menu == 0 then print("RogueUI: no poisons in your bags.") else ui.Menu(slot.button, menu) end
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

local function newSlot(hand, poison)
    local button = ui.ActionButton(frame, { name = "RogueUIWeapons" .. hand.key .. (poison and "" or "Buff") })
    local slot = { hand = hand, button = button, poison = poison, choice = poison and "choice" or "buffChoice",
        applied = poison and "applied" or "buffApplied" }
    slot.time = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slot.time:SetPoint("TOP", button, "BOTTOM", 0, -2)
    button:SetScript("PostClick", function(_, mouse, down)
        if down then return end
        if mouse == "RightButton" and not InCombatLockdown() then openMenu(slot)
        elseif mouse == "LeftButton" and slot.item then pending = { slot = slot, item = slot.item } end
    end)
    return slot
end

local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    local previous
    for _, hand in ipairs(hands) do
        hand.poison, hand.buff = newSlot(hand, true), newSlot(hand, false)
        if previous then hand.poison.button:SetPoint("LEFT", previous, "RIGHT", 12, 0)
        else hand.poison.button:SetPoint("LEFT", frame, "LEFT") end
        hand.buff.button:SetPoint("LEFT", hand.poison.button, "RIGHT", 4, 0)
        previous = hand.buff.button
    end
end

function Weapons:OnEnable(saved)
    db = saved
    if not frame then build() end
    ui.anchors.Screen(frame, db.layout, self.title)
    self:OnSettings(db)
    for _, hand in ipairs(hands) do
        -- The previous single menu could save a stone in either poison field.
        local id = hand.id
        if stoneKind[db.choice[id]] then db.buffChoice[id], db.choice[id] = db.choice[id], nil end
        if stoneKind[db.applied[id]] then db.buffApplied[id], db.applied[id] = db.applied[id], nil end
    end
    frame:Show()
    bags = platform.Bags.OnChange(refreshItems)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast, WEAPON_SLOT_CHANGED = refresh,
        PLAYER_EQUIPMENT_CHANGED = refreshItems, PLAYER_REGEN_ENABLED = refreshItems,
        PLAYER_ENTERING_WORLD = refreshItems }, "player")
    ticker = C_Timer.NewTicker(1, refresh)
    refreshItems()
end

function Weapons:OnSettings(saved)
    local small = math.floor(saved.size * 0.75)
    frame:SetSize(2 * (saved.size + small) + 20, saved.size)
    for _, hand in ipairs(hands) do
        hand.poison.button:SetSize(saved.size, saved.size)
        hand.buff.button:SetSize(small, small)
    end
end

function Weapons:OnDisable()
    if bags then bags.Stop() end
    if events then events.Stop() end
    if ticker then ticker:Cancel() end
    if frame then frame:Hide() end
    pending = nil
end
