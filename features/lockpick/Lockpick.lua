-- Lockpick: a button over the backpack that picks the first locked box in the bags and then opens the box it picked,
-- and one beside the trade window that picks the box the other player put in the slot for items that are not traded.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

-- _forever_/Interface/AddOns/Gargul/Data/Constants.lua, vanilla lockboxes and junkboxes only.
-- QuestieDB/support/Forever/DropTables/classicItemDrops.lua also lists Heavy Junkbox on BRD mobs.
-- The skill each needs: LazyLockBoxes/LazyLockBoxes.lua:83-113 (from nexus-devs/wow-classic-items) and
-- GoldGuideRogue/Data.lua (built from the Forever 1.60.1 client) agree on all thirteen.
local boxes = {
    { 16885, "Heavy Junkbox", 250 },
    { 16884, "Sturdy Junkbox", 175 },
    { 16883, "Worn Junkbox", 70 },
    { 16882, "Battered Junkbox", 1 },
    { 5760, "Eternium Lockbox", 225 },
    { 5759, "Thorium Lockbox", 225 },
    { 5758, "Mithril Lockbox", 225 },
    { 4638, "Reinforced Steel Lockbox", 225 },
    { 4637, "Steel Lockbox", 175 },
    { 4636, "Strong Iron Lockbox", 125 },
    { 4634, "Iron Lockbox", 70 },
    { 4633, "Heavy Bronze Lockbox", 25 },
    { 4632, "Ornate Bronze Lockbox", 1 },
}
-- Lockpicking's skill line. LockpickAtlas/Core.lua:17 reads 633, and GoldGuideRogue/Client.lua:26 notes that the
-- client's SkillLineAbility links Pick Lock (1804) to 633.
local LOCKPICKING = 633
local defaults = { enabled = true, autoDelete = false, deleteSound = false }
local function queueing(db) return db.autoDelete end
local options = {
    { key = "autoDelete", kind = "toggle", label = "Queue new boxes for deletion" },
    { key = "deleteSound", kind = "sound", label = "Sound after deletion", shown = queueing },
}
-- A row per box type while queueing is on: a toggle with the box's icon, name and the skill it needs. The client marks deletion restricted
-- (HasRestrictions on C_Item.DeleteItem and DeleteCursorItem in its API documentation), and every call in its own
-- code and in the addons on this client comes from a click or a typed command: a box is deleted only on a press.
local keyByID = {}
for _, box in ipairs(boxes) do
    local key = "delete" .. box[1]
    keyByID[box[1]] = key
    defaults[key] = false
    local icon = C_Item.GetItemIconByID(box[1]) or "Interface\\Icons\\INV_Box_01"
    options[#options + 1] = { key = key, kind = "toggle", itemID = box[1], shown = queueing, half = true,
        label = "|T" .. icon .. ":16:16|t " .. box[2] .. " (" .. box[3] .. ")" }
end

local Lockpick = platform.Feature("lockpick", {
    title = "Lockpicking",
    tab = "bags",
    icon = { spell = data.spells.pickLock[1] },
    description = "Picks boxes in your bags or a trade in one click, so you do not open the spellbook.",
    -- Its secure buttons are placed and shown by its own code: it starts and changes only out of combat.
    protected = true,
    defaults = defaults,
    options = options,
})

local TRADE_SLOT = 7
-- The client's own words for a box not picked yet and for one that opens, separate lines of its tooltip
-- (LazyLockBoxes/LazyLockBoxes.lua:188-194); "Locked" and "<Right Click to Open>" on an English client.
local LOCKED_TEXT = LOCKED or "Locked"
local OPEN_TEXT = ITEM_OPENABLE or "<Right Click to Open>"

local db, bagButton, tradeButton, bags, events
local running, queued, tradeBox = false, false, false
-- What the bag button does now: { bag, slot, itemID, verb } of its box, or nil while it does nothing.
local target
-- GUIDs of the boxes in the bags seen locked this session. Such a box that has lost its lock was picked: open it next.
local wasLocked = {}

-- The client paints an unmet requirement red, such as "Requires Lockpicking (175)" above the player's skill.
local function red(color)
    return color ~= nil and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

-- What an item's tooltip says of it as a box: "pick", locked and nothing on it red; "locked", locked with a
-- requirement the player does not meet; "open", not locked and the client offers to open it; nil, anything else or a
-- tooltip that cannot be read.
local function readBox(tooltip)
    local locked, unmet, openable = false, false, false
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if Secret.Is(line.leftText) then return nil end
        unmet = unmet or red(line.leftColor)
        locked = locked or line.leftText == LOCKED_TEXT
        openable = openable or line.leftText == OPEN_TEXT
    end
    if locked then return unmet and "locked" or "pick" end
    if openable then return "open" end
end

-- "Lockpicking 240/300", and a note while the skill sits at a cap the player can still raise. The cap grows with the
-- level (LockpickAtlas/Core.lua:100-117). C_SkillInfo declares no secret returns; a secret value shows nothing.
local function skillText()
    local info = C_SkillInfo.GetSkillLineInfoByID(LOCKPICKING)
    if not info then return end
    local rank, cap, level = info.rank, info.maxRank, UnitLevel("player")
    if Secret.Is(rank) or Secret.Is(cap) or type(rank) ~= "number" or type(cap) ~= "number" or cap <= 0 then return end
    local note
    if rank >= cap and not Secret.Is(level) and level < GetMaxPlayerLevel() then
        note = "At cap: level up to raise it."
    end
    return "Lockpicking " .. rank .. "/" .. cap, note
end

local function tip(button)
    if not target then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(target.verb .. ": " .. (C_Item.GetItemNameByID(target.itemID) or "box"), 1, 1, 1)
    local line, note = skillText()
    if line then GameTooltip:AddLine(line) end
    if note then GameTooltip:AddLine(note) end
    GameTooltip:Show()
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
    local state = readBox(C_TooltipInfo.GetBagItem(item.bag, item.slot))
    return state == "pick" or state == "locked"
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

-- The button opens a box it saw locked and that has lost its lock, else picks the first box the player can pick.
-- With neither it carries no action: a key binding presses a hidden button too.
local function updateBags()
    queued = false
    if not running then return end
    local spell, open, pick, count, locked = knownSpell(), nil, nil, 0, {}
    local items = (spell or db.autoDelete) and platform.Bags.Items() or {}
    scanBoxes(items)
    if spell then
        for _, item in ipairs(items) do
            local state = readBox(C_TooltipInfo.GetBagItem(item.bag, item.slot))
            local guid = state and instance(item)
            if guid and (state ~= "open" or wasLocked[guid]) then locked[guid] = true end
            if state == "pick" or state == "open" and guid and wasLocked[guid] then
                count = count + 1
                if state == "open" then open = open or item else pick = pick or item end
            end
        end
    end
    wasLocked = locked
    local box = open or pick
    if open then
        bagButton:SetAttributes({ type = "item", item = open.bag .. " " .. open.slot, spell = false,
            ["target-bag"] = false, ["target-slot"] = false })
        bagButton:SetIcon(C_Item.GetItemIconByID(open.itemID))
    elseif pick then
        bagButton:SetAttributes({ type = "spell", spell = spell, item = false, ["target-bag"] = pick.bag,
            ["target-slot"] = pick.slot })
        bagButton:SetIcon(C_Spell.GetSpellTexture(spell))
    else
        bagButton:SetAttributes({ type = false, spell = false, item = false, ["target-bag"] = false,
            ["target-slot"] = false })
    end
    target = box and { bag = box.bag, slot = box.slot, itemID = box.itemID,
        verb = open and "Open" or C_Spell.GetSpellName(spell) or "Pick Lock" }
    bagButton:SetCount(box and count or nil)
    bagButton:SetShown(box ~= nil)
    if GameTooltip:IsOwned(bagButton) then
        if box then tip(bagButton) else GameTooltip:Hide() end
    end
end

-- Bag tooltips are read out of combat; every change in combat folds into one scan after it.
local function refreshBags()
    if queued then return end
    queued = true
    platform.Gate.When("protected", updateBags)
end

local function updateTrade(closed)
    local box = not closed and knownSpell() ~= nil and readBox(C_TooltipInfo.GetTradeTargetItem(TRADE_SLOT)) == "pick"
    tradeBox = box
    platform.Gate.When("protected", function() tradeButton:SetShown(running and tradeBox) end)
end

local function build()
    local spell = data.spells.pickLock[1]
    bagButton = ui.ActionButton(UIParent, { name = "RogueUILockpick" })
    bagButton:SetIcon(C_Spell.GetSpellTexture(spell))
    bagButton:SetScript("OnEnter", tip)
    bagButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.anchors.Bags(bagButton)
    -- The attributes wait for the end of combat, so the slot they name may hold another item by then. In combat the
    -- client checks the click before the button acts, and the button does nothing; Pick Lock is out of combat anyway.
    -- Nightlock/Coat.lua on this client wraps its button the same way.
    local guard = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    SecureHandlerWrapScript(bagButton, "OnClick", guard, [[if SecureCmdOptionParse("[combat] 1") then return false end]])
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
        -- The client locks and releases the slot a cast targets, so a pick of the button's box ends on this event
        -- for its slot; the scan then moves the button on. LazyLockBoxes/LazyLockBoxes.lua:1010-1031 and
        -- GoldGuideRogue/Core.lua:36 refresh on it too, and a bag update still refreshes as before.
        ITEM_LOCK_CHANGED = function(bag, slot)
            if target and not Secret.Is(bag) and not Secret.Is(slot) and bag == target.bag and slot == target.slot then
                refreshBags()
            end
        end,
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
    target, wasLocked = nil, {}
    if deleteButton then deleteButton:Hide() end
    if bags then bags.Stop() end
    if events then events.Stop() end
    if bagButton then bagButton:Hide() end
    if tradeButton then tradeButton:Hide() end
end
