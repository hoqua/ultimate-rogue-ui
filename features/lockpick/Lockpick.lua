-- Lockpick: a button over the backpack that picks the first locked box in the bags, and one beside the trade window
-- that picks the box the other player put in the slot for items that are not traded.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

-- _forever_/Interface/AddOns/Gargul/Data/Constants.lua, vanilla lockboxes and junkboxes only.
-- QuestieDB/support/Forever/DropTables/classicItemDrops.lua also lists Heavy Junkbox on BRD mobs.
local boxes = {
    { 16885, "Heavy Junkbox" },
    { 16884, "Sturdy Junkbox" },
    { 16883, "Worn Junkbox" },
    { 16882, "Battered Junkbox" },
    { 5760, "Eternium Lockbox" },
    { 5759, "Thorium Lockbox" },
    { 5758, "Mithril Lockbox" },
    { 4638, "Reinforced Steel Lockbox" },
    { 4637, "Steel Lockbox" },
    { 4636, "Strong Iron Lockbox" },
    { 4634, "Iron Lockbox" },
    { 4633, "Heavy Bronze Lockbox" },
    { 4632, "Ornate Bronze Lockbox" },
}
local defaults = { enabled = true, autoDelete = false, deleteSound = false }
local function queueing(db) return db.autoDelete end
local options = {
    { key = "autoDelete", kind = "toggle", label = "Queue new boxes for deletion" },
    { key = "deleteSound", kind = "sound", label = "Sound after deletion", shown = queueing },
}
-- A toggle per box type, its item's icon on the tab's picture while queueing is on.
local keyByID = {}
for _, box in ipairs(boxes) do
    local key = "delete" .. box[1]
    keyByID[box[1]] = key
    defaults[key] = false
    options[#options + 1] = { key = key, kind = "toggle", label = box[2], itemID = box[1], onPicture = true }
end

local Lockpick = platform.Feature("lockpick", {
    title = "Lockpicking",
    icon = { spell = data.spells.pickLock[1] },
    description = "Pick locks above your backpack or beside the trade window. Queue new locked boxes of the types"
        .. " you click in the picture. Click Delete above your bags to destroy all queued boxes and their contents.",
    defaults = defaults,
    options = options,
})

local TRADE_SLOT = 7
-- The client's own word for a box not picked yet; "Locked" on an English client.
local LOCKED_TEXT = LOCKED or "Locked"

local db, bagButton, tradeButton, bags, events
local running, queued, tradeBox = false, false, false

-- The client paints an unmet requirement red, such as "Requires Lockpicking (175)" above the player's skill.
local function red(color)
    return color ~= nil and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

local function lockedBox(tooltip, requireSkill)
    local locked = false
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if Secret.Is(line.leftText) or (requireSkill and red(line.leftColor)) then return false end
        locked = locked or line.leftText == LOCKED_TEXT
    end
    return locked
end

local function knownSpell()
    for _, id in ipairs(data.spells.pickLock) do
        if C_SpellBook.IsSpellKnown(id) then return id end
    end
end

-- Track instances, not slots. A sort, a reload or checking a type already in the bags must never arm old boxes.
local deleteButton
local seen, pending, submitted = nil, {}, {}

local function selected(id)
    return running and db.enabled == true and db.autoDelete == true and not Secret.Is(id)
        and keyByID[id] and db[keyByID[id]] == true
end

local function instance(item)
    local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(item.bag, item.slot))
    if not Secret.Is(guid) and guid and guid ~= "" then return guid end
end

-- isLocked means busy, not unpicked. Only the localized tooltip proves the latter. Skill is irrelevant here.
local function disposable(item)
    local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
    if not info or Secret.Is(info.itemID) or info.itemID ~= item.itemID or Secret.Is(info.stackCount)
        or info.stackCount ~= 1 or Secret.Is(info.hasLoot) or info.hasLoot ~= false
        or Secret.Is(info.isLocked) or info.isLocked ~= false then return false end
    return lockedBox(C_TooltipInfo.GetBagItem(item.bag, item.slot), false)
end

-- DeleteItem returns nothing. Report only a submitted GUID that actually left inventory. A rejected request
-- must expire, or a much later sale or trade could ring the sound.
local function confirmDeletes()
    for guid, request in pairs(submitted) do
        if not C_Item.IsItemGUIDInInventory(guid) then
            submitted[guid] = nil
            print("RogueUI: Deleted " .. request.link)
            platform.Sound.Play(db.deleteSound)
        end
    end
end

local function scanBoxes(items)
    confirmDeletes()
    if not db.autoDelete or not IsLoggedIn() then
        seen, pending = nil, {}
        deleteButton:Hide()
        return
    end
    local current, ready, count = {}, {}, 0
    for _, item in ipairs(items) do
        if not Secret.Is(item.itemID) and keyByID[item.itemID] then
            local guid = instance(item)
            if not guid then
                -- Without a complete baseline the next scan cannot distinguish a new box from an old one.
                seen, pending = nil, {}
                deleteButton:Hide()
                return
            end
            current[guid] = true
            if selected(item.itemID) and seen and (not seen[guid] or pending[guid]) and not submitted[guid]
                and disposable(item) then
                ready[guid] = item.itemID
                count = count + 1
            end
        end
    end
    seen, pending = current, ready
    deleteButton:SetText(count == 1 and "Delete 1 box" or "Delete " .. count .. " boxes")
    deleteButton:SetShown(count > 0)
end

local function submit(guid, item)
    pending[guid] = nil
    local request = { link = item.link or tostring(item.itemID) }
    submitted[guid] = request
    C_Timer.After(2, function()
        if submitted[guid] ~= request then return end
        confirmDeletes()
        if submitted[guid] then
            submitted[guid] = nil
            if not selected(item.itemID) then return end
            pending[guid] = item.itemID
            platform.Gate.When("protected", function()
                if running then scanBoxes(platform.Bags.Items()) end
            end)
        end
    end)
    C_Item.DeleteItem(guid)
end

-- GameDialogDefs.lua uses the restricted GUID form on acceptance. Keep the hardware click and avoid the
-- cursor altogether. Re-read the slot, selection, lock and GUID now, even if no bag event has arrived yet.
local function deleteBoxes()
    if not running or not platform.Gate.Allows("protected") or not next(pending) or GetCursorInfo() then return end
    for _, item in ipairs(platform.Bags.Items()) do
        if selected(item.itemID) then
            local guid = instance(item)
            if guid and pending[guid] == item.itemID and disposable(item) and C_Item.IsItemGUIDInInventory(guid) then
                submit(guid, item)
            end
        end
    end
    scanBoxes(platform.Bags.Items())
end

local function updateBags()
    queued = false
    if not running then return end
    local spell, first, count = knownSpell(), nil, 0
    local items = (spell or db.autoDelete) and platform.Bags.Items() or {}
    scanBoxes(items)
    if spell then
        for _, item in ipairs(items) do
            if lockedBox(C_TooltipInfo.GetBagItem(item.bag, item.slot), true) then
                first = first or item
                count = count + 1
            end
        end
    end
    if first then
        bagButton:SetAttributes({ type = "spell", spell = spell, ["target-bag"] = first.bag, ["target-slot"] = first.slot })
        bagButton:SetCount(count)
    end
    bagButton:SetShown(first ~= nil)
end

-- Bag tooltips are read out of combat; every change in combat folds into one scan after it.
local function refreshBags()
    if queued then return end
    queued = true
    platform.Gate.When("protected", updateBags)
end

local function updateTrade(closed)
    local box = not closed and knownSpell() ~= nil and lockedBox(C_TooltipInfo.GetTradeTargetItem(TRADE_SLOT), true)
    tradeBox = box
    platform.Gate.When("protected", function() tradeButton:SetShown(running and tradeBox) end)
end

local function build()
    local spell = data.spells.pickLock[1]
    bagButton = ui.ActionButton(UIParent, { name = "RogueUILockpick" })
    bagButton:SetIcon(C_Spell.GetSpellTexture(spell))
    ui.anchors.Bags(bagButton)
    deleteButton = CreateFrame("Button", "RogueUILockpickDelete", MainMenuBarBackpackButton, "UIPanelButtonTemplate")
    deleteButton:SetSize(122, 24)
    deleteButton:SetPoint("BOTTOMRIGHT", MainMenuBarBackpackButton, "TOPRIGHT", 0, 50)
    deleteButton:SetScript("OnClick", deleteBoxes)
    deleteButton:Hide()
    tradeButton = ui.ActionButton(UIParent, { name = "RogueUILockpickTrade" })
    tradeButton:SetIcon(C_Spell.GetSpellTexture(spell))
    tradeButton:SetAttributes({
        type = "macro",
        -- /click presses the game's own slot button, whose OnClick calls ClickTargetTradeButton, so no /run is needed.
        macrotext = "/cast " .. C_Spell.GetSpellName(spell) .. "\n/click TradeRecipientItem" .. TRADE_SLOT .. "ItemButton",
    })
    ui.anchors.Trade(tradeButton)
end

function Lockpick:OnEnable(saved)
    db = saved
    running = true
    if not bagButton then build() end
    bags = platform.Bags.OnChange(refreshBags)
    events = platform.Events.Listen({
        PLAYER_ENTERING_WORLD = function()
            if db.autoDelete then refreshBags() end
        end,
        SPELLS_CHANGED = refreshBags,
        SKILL_LINES_CHANGED = refreshBags,
        TRADE_SHOW = function() updateTrade(false) end,
        TRADE_TARGET_ITEM_CHANGED = function() updateTrade(false) end,
        TRADE_CLOSED = function() updateTrade(true) end,
    })
    refreshBags()
    updateTrade(false)
end

function Lockpick:OnSettings()
    scanBoxes(platform.Bags.Items())
end

function Lockpick:OnDisable()
    running = false
    seen, pending, submitted = nil, {}, {}
    if deleteButton then deleteButton:Hide() end
    if bags then bags.Stop() end
    if events then events.Stop() end
    if bagButton then bagButton:Hide() end
    if tradeButton then tradeButton:Hide() end
end
