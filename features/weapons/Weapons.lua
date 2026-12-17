-- Weapons: per hand, a button whose left click applies the chosen poison or stone and whose right click picks it
-- from the bags, an icon with the enchantment's time and charges, and a warning out of combat before it runs out.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local Weapons = platform.Feature("weapons", {
    title = "Poisons & Stones",
    icon = { spell = data.poisons[1].spellID },
    description = "A button for each hand: left-click applies the poison or stone you picked, right-click picks it from"
        .. " your bags. The icons show the time and charges left, and a warning comes before it wears off, so you never"
        .. " fight with bare weapons.",
    defaults = {
        enabled = true,
        warnMinutes = 3,
        sound = "alarm3",
        size = 36,
        -- By inventory slot: the item a left click applies, and the item RogueUI last saw applied.
        choice = {},
        applied = {},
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

-- key is the hand's name in EnchantIcon and Enum.WeaponSlot; id is its inventory slot; slotName names it for
-- GetInventorySlotInfo, which gives the character window's empty-slot picture for the hand.
local SLOTS = {
    { id = 16, key = "MainHand", slotName = "MAINHANDSLOT", hand = "main hand", buttonName = "RogueUIWeaponsMainHand" },
    { id = 17, key = "OffHand", slotName = "SECONDARYHANDSLOT", hand = "off hand", buttonName = "RogueUIWeaponsOffHand" },
}
local ICON_SIZE = 32
local GAP = 6
local CHECK_SECONDS = 10

-- Poisons first, then stones, in the order the menu lists them.
local ITEMS, POISON_SPELL = {}, {}
for _, poison in ipairs(data.poisons) do
    ITEMS[#ITEMS + 1] = poison.itemID
    POISON_SPELL[poison.itemID] = poison.spellID
end
for _, stone in ipairs(data.stones) do ITEMS[#ITEMS + 1] = stone.itemID end

local db, frame, bags, events, ticker
local buttons, icons = {}, {}
-- The hand and item of the last left click, until its cast succeeds.
local pending
-- Whether the warning for the enchantment now on a hand was given.
local warned = {}

local function spellOf(itemID)
    return POISON_SPELL[itemID] or select(2, C_Item.GetItemSpell(itemID))
end

-- With nothing chosen, or an item whose icon the client has not loaded, the button shows the hand's empty slot, as the
-- character window does, not a question mark.
local function show(slot)
    local itemID = db.choice[slot.id]
    local icon = itemID and C_Item.GetItemIconByID(itemID)
    buttons[slot.id]:SetIcon(icon or select(2, GetInventorySlotInfo(slot.slotName)))
    buttons[slot.id]:SetCount(itemID and C_Item.GetItemCount(itemID) or nil)
end

local function choose(slot, itemID)
    db.choice[slot.id] = itemID
    buttons[slot.id]:SetAttributes({ type1 = "item", item1 = "item:" .. itemID, ["target-slot1"] = slot.id })
    show(slot)
end

local function openMenu(slot)
    local inBags = {}
    for _, item in ipairs(platform.Bags.Items()) do inBags[item.itemID] = true end
    local items = {}
    for _, itemID in ipairs(ITEMS) do
        if inBags[itemID] then
            items[#items + 1] = {
                text = (C_Item.GetItemNameByID(itemID) or itemID) .. " (" .. C_Item.GetItemCount(itemID) .. ")",
                icon = C_Item.GetItemIconByID(itemID),
                checked = db.choice[slot.id] == itemID,
                onClick = function() choose(slot, itemID) end,
            }
        end
    end
    if #items == 0 then
        print("RogueUI: no poisons or stones in your bags.")
        return
    end
    ui.Menu(buttons[slot.id], items)
end

-- The template applies the item on a left click; this runs after it and never applies anything.
local function onPostClick(slot, mouse, down)
    if down then return end
    if mouse == "RightButton" then
        openMenu(slot)
    elseif mouse == "LeftButton" and db.choice[slot.id] then
        pending = { slot = slot.id, itemID = db.choice[slot.id] }
    end
end

local function onCast(_, _, spellID)
    if not pending or Secret.Is(spellID) or spellID ~= spellOf(pending.itemID) then return end
    db.applied[pending.slot] = pending.itemID
    pending = nil
end

local function plain(...)
    for i = 1, select("#", ...) do
        if Secret.Is((select(i, ...))) then return false end
    end
    return true
end

-- Milliseconds left on a hand's temporary enchantment, or nil. Like GlowingBars, reads the item API first and the
-- paper doll second, because either one may leave a poison out.
local function msLeft(slot)
    local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot[slot.key])
    if ok and plain(list) and type(list) == "table" then
        for _, enchant in ipairs(list) do
            local ms = enchant.timeLeft
            if plain(enchant.hasEnchant, enchant.enchantType, ms) and enchant.hasEnchant
                and enchant.enchantType == Enum.ItemEnchantType.Temporary and ms > 0 then
                return ms
            end
        end
    end
    local found, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, slot.id)
    if found and info and plain(info.remainingTimeMs) and info.remainingTimeMs > 0 then
        return info.remainingTimeMs
    end
end

local function checkEnchants()
    if InCombatLockdown() then return end
    for _, slot in ipairs(SLOTS) do
        local ms = msLeft(slot)
        local low = ms ~= nil and ms < db.warnMinutes * 60000
        if low and not warned[slot.id] then
            local applied = db.applied[slot.id]
            local name = applied and C_Item.GetItemNameByID(applied) or "Poison or stone"
            print(("RogueUI: %s on your %s wears off in %d min."):format(name, slot.hand, math.ceil(ms / 60000)))
            platform.Sound.Play(db.sound)
        end
        warned[slot.id] = low
    end
end

local function refreshCounts()
    for _, slot in ipairs(SLOTS) do show(slot) end
end

-- One row: main hand icon and button, then off hand button and icon.
local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    for _, slot in ipairs(SLOTS) do
        buttons[slot.id] = ui.ActionButton(frame, { name = slot.buttonName })
        buttons[slot.id]:SetScript("PostClick", function(_, mouse, down) onPostClick(slot, mouse, down) end)
        icons[slot.id] = ui.EnchantIcon(frame, { slot = slot.key })
    end
    local row = { icons[16], buttons[16], buttons[17], icons[17] }
    row[1]:SetPoint("LEFT", frame, "LEFT")
    for i = 2, #row do row[i]:SetPoint("LEFT", row[i - 1], "RIGHT", GAP, 0) end
end

function Weapons:OnEnable(saved)
    db = saved
    if not frame then build() end
    ui.anchors.Screen(frame, db.layout, self.title)
    self:OnSettings(db)
    for _, slot in ipairs(SLOTS) do
        if db.choice[slot.id] then choose(slot, db.choice[slot.id]) else show(slot) end
    end
    frame:Show()
    bags = platform.Bags.OnChange(refreshCounts)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast }, "player")
    ticker = C_Timer.NewTicker(CHECK_SECONDS, checkEnchants)
    checkEnchants()
end

function Weapons:OnSettings(saved)
    frame:SetSize(4 * saved.size + 3 * GAP, saved.size)
    for _, slot in ipairs(SLOTS) do
        buttons[slot.id]:SetSize(saved.size, saved.size)
        icons[slot.id]:SetScale(saved.size / ICON_SIZE)
    end
end

function Weapons:OnDisable()
    if bags then bags.Stop() end
    if events then events.Stop() end
    if ticker then ticker:Cancel() end
    if frame then frame:Hide() end
    pending = nil
end
