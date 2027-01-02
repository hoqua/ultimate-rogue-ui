-- Lockpick: a button over the backpack that picks every locked box in the bags, one a press, and then opens them,
-- and one beside the trade window that picks the box the other player put in the slot for items that are not traded.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

-- itemID -> the Lockpicking skill the box needs, and its English name, for every box in data.lockboxes.
local skillOf, nameOf = {}, {}
for _, box in ipairs(data.lockboxes) do
    skillOf[box.itemID], nameOf[box.itemID] = box.skill, box.name
end
-- Lockpicking's skill line. LockpickAtlas/Core.lua:17 reads 633, and GoldGuideRogue/Client.lua:26 notes that the
-- client's SkillLineAbility links Pick Lock (1804) to 633.
local LOCKPICKING = 633
local defaults = { enabled = true, autoDelete = false, deleteSound = false }
local function queueing(db) return db.autoDelete end
local options = {
    { key = "autoDelete", kind = "toggle", label = "Queue new boxes for deletion" },
    { key = "deleteSound", kind = "sound", label = "Sound after deletion", beside = "autoDelete", shown = queueing },
}
-- A row per lockbox and junkbox type while queueing is on: a toggle with the box's icon, name and the skill it needs.
-- Fishing chests and one-off boxes are never offered. The client marks deletion restricted
-- (HasRestrictions on C_Item.DeleteItem and DeleteCursorItem in its API documentation), and every call in its own
-- code and in the addons on this client comes from a click or a typed command: a box is deleted only on a press.
local keyByID = {}
for _, box in ipairs(data.lockboxes) do
    if box.kind == "lockbox" or box.kind == "junkbox" then
        local key = "delete" .. box.itemID
        keyByID[box.itemID] = key
        defaults[key] = false
        local icon = C_Item.GetItemIconByID(box.itemID) or "Interface\\Icons\\INV_Box_01"
        options[#options + 1] = { key = key, kind = "toggle", itemID = box.itemID, shown = queueing, half = true,
            label = "|T" .. icon .. ":16:16|t " .. box.name .. " (" .. box.skill .. ")" }
    end
end

-- The section's line on where to raise the skill, defined below with what it reads.
local status

local Lockpick = platform.Feature("lockpick", {
    title = "Lockpicking",
    tab = "bags",
    icon = { spell = data.spells.pickLock[1] },
    description = "Picks boxes in your bags or a trade in one click, so you do not open the spellbook.",
    -- Its secure buttons are placed and shown by its own code: it starts and changes only out of combat.
    protected = true,
    defaults = defaults,
    options = options,
    status = function(db) return status(db) end,
})

local TRADE_SLOT = 7
-- The client's own words for a box not picked yet and for one that opens, separate lines of its tooltip
-- (LazyLockBoxes/LazyLockBoxes.lua:188-194); "Locked" and "<Right Click to Open>" on an English client.
local LOCKED_TEXT = LOCKED or "Locked"
local OPEN_TEXT = ITEM_OPENABLE or "<Right Click to Open>"
-- What the client says when Pick Lock goes to a box picked already.
local INVALID_TARGET = SPELL_FAILED_BAD_TARGETS or "Invalid target"

local db, bagButton, tradeButton, bags, events
local running, queued, tradeBox = false, false, false
-- What the bag button does now: { bag, slot, itemID, guid, verb, opens } of its box, or nil while it does nothing.
local target
-- GUIDs of the boxes in the bags seen locked this session. Such a box that has lost its lock was picked: open it next.
-- A box from data.lockboxes opens without one, so a box picked before a reload or a login opens too.
local wasLocked = {}
-- The client releases a picked box's slot before the box's tooltip loses "Locked", and no bag event follows the
-- unlock. LazyLockBoxes/LazyLockBoxes.lua:1010-1026 scans again 0.2, 0.8 and 1.6 seconds later; so does the button.
local RECHECKS = { 0.2, 0.8, 1.6 }
-- GUIDs of the boxes picked already whose tooltip may still read Locked: one the button's cast succeeded on, or one
-- the client called an invalid target. Picking such a box again only raises "Invalid target" (2027-01-02).
local picked = {}
-- The same boxes, for the whole session: the deletion queue never takes one, whatever its tooltip reads.
local everPicked = {}
-- The button's last press on a box to pick, { guid, at }, and the box of each of its casts by castGUID.
local PRESS_WINDOW = 1
local pressed
local sent = {}
-- itemIDs of the boxes in the bags the player cannot pick yet, the lowest requirement first.
local unmet = {}
-- itemIDs whose tooltip read as no box at all. An item never becomes a box, so the bag scan reads each such item once
-- a session, not on every bag change. Boxes in data.lockboxes never land here.
local notBox = {}

-- The client paints an unmet requirement red, such as "Requires Lockpicking (175)" above the player's skill.
local function red(color)
    return color ~= nil and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

-- What an item's tooltip says of it as a box: "pick", locked and nothing on it red; "locked", locked with a
-- requirement the player does not meet; "open", not locked and the client offers to open it; false, no box; nil, a
-- tooltip that cannot be read, secret or with no more than the item's name.
local function readBox(tooltip)
    local lines = tooltip and tooltip.lines
    if not lines or #lines < 2 then return nil end
    local locked, unmetLine, openable = false, false, false
    for _, line in ipairs(lines) do
        if Secret.Is(line.leftText) then return nil end
        unmetLine = unmetLine or red(line.leftColor)
        locked = locked or line.leftText == LOCKED_TEXT
        openable = openable or line.leftText == OPEN_TEXT
    end
    if locked then return unmetLine and "locked" or "pick" end
    return openable and "open" or false
end

local function knownSpell() return platform.KnownRank(data.spells.pickLock) end

-- The Lockpicking rank and its cap now, or nil. C_SkillInfo declares no secret returns; a secret value reads as nil.
local function skill()
    local info = C_SkillInfo.GetSkillLineInfoByID(LOCKPICKING)
    if not info then return end
    local rank, cap = info.rank, info.maxRank
    if Secret.Is(rank) or Secret.Is(cap) or type(rank) ~= "number" or type(cap) ~= "number" or cap <= 0 then return end
    return rank, cap
end

-- "Lockpicking 240/300", and a note while the skill sits at a cap the player can still raise. The cap grows with the
-- level (LockpickAtlas/Core.lua:100-117).
local function skillText()
    local rank, cap = skill()
    if not rank then return end
    local level, note = UnitLevel("player"), nil
    if rank >= cap and not Secret.Is(level) and level < GetMaxPlayerLevel() then
        note = "At cap: level up to raise it."
    end
    return "Lockpicking " .. rank .. "/" .. cap, note
end

-- Where to raise the skill now, while Pick Lock is known and the skill is below its cap: of the spots whose range
-- holds the skill, one in the player's zone first, then one for the player's side, then the one with the hardest
-- boxes, which raise the skill longest. nil otherwise.
local function nextSpot()
    if not knownSpell() then return end
    local rank, cap = skill()
    if not rank or rank >= cap then return end
    local here, side = C_Map.GetBestMapForUnit("player"), UnitFactionGroup("player")
    if Secret.Is(here) then here = nil end
    if Secret.Is(side) then side = nil end
    local best, bestScore
    for _, spot in ipairs(data.lockpickSpots) do
        if spot.from <= rank and rank < spot.to then
            local score = (spot.mapID == here and 2 or 0) + ((spot.faction == nil or spot.faction == side) and 1 or 0)
            if not best or score > bestScore or score == bestScore and spot.from > best.from then
                best, bestScore = spot, score
            end
        end
    end
    return best
end

local function spotLines(spot)
    return "Train at " .. spot.place .. ", " .. spot.zone, spot.boxes .. ", skill " .. spot.from .. "-" .. spot.to
end

-- The game's own waypoint on the spot's map, and the arrow that points to it (GoldGuideRogue/Client.lua:186-209).
local function waypoint(spot)
    local where = spot.place .. ", " .. spot.zone
    if C_Map.CanSetUserWaypointOnMap(spot.mapID)
        and C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(spot.mapID, spot.x, spot.y)) then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        print("Ultimate Rogue UI: waypoint set at " .. where .. ".")
    else
        print(("Ultimate Rogue UI: %s, %.0f %.0f. This map takes no waypoint."):format(where, spot.x * 100, spot.y * 100))
    end
end

function status(saved)
    local spot = saved.enabled and nextSpot()
    if not spot then return end
    local place, boxes = spotLines(spot)
    return { text = place .. "\n" .. boxes, button = "Waypoint", click = function() waypoint(spot) end }
end

local function boxName(id)
    return C_Item.GetItemNameByID(id) or nameOf[id] or "Box"
end

-- What a box that needs need means for the player now: "Lockpicking 175: can pick" in the good tone, or
-- "Lockpicking 225: needs 50 more" in the bad one. Just the requirement while the skill cannot be read; nil without
-- Pick Lock, which every other class lacks too.
local function needLine(need)
    if not knownSpell() then return end
    local head, rank = "Lockpicking " .. need, skill()
    if not rank then return head, "normal" end
    if rank >= need then return head .. ": can pick", "good" end
    return head .. ": needs " .. (need - rank) .. " more", "bad"
end

local function addLine(tooltip, text, tone)
    tooltip:AddLine(text, ui.Theme.ToneColor(tone))
end

-- Every item tooltip the client draws from its data, in the bags, a link, the loot window or a trade, runs this after
-- it drew the item. A box from data.lockboxes gets its line; one picked already says it opens and gets none. A
-- post-call cannot be removed, so it asks running. The item can be secret in combat.
local function boxTooltip(tooltip, tooltipData)
    if not running or not tooltipData then return end
    local id = tooltipData.id
    if Secret.Is(id) or not skillOf[id] or readBox(tooltipData) == "open" then return end
    local text, tone = needLine(skillOf[id])
    if text then addLine(tooltip, text, tone) end
end

local function tip(button)
    if not target and not unmet[1] then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(target and target.verb .. ": " .. boxName(target.itemID) or "Cannot pick yet", 1, 1, 1)
    local line, note = skillText()
    if line then GameTooltip:AddLine(line) end
    if note then GameTooltip:AddLine(note) end
    local rank = skill()
    for _, id in ipairs(unmet) do
        local need = skillOf[id]
        local gap = need and rank and need > rank and " (" .. (need - rank) .. " more)" or ""
        addLine(GameTooltip, boxName(id) .. ": needs " .. (need and need .. gap or "more skill"), "bad")
    end
    local spot = nextSpot()
    if spot then
        local place, boxes = spotLines(spot)
        GameTooltip:AddLine(place)
        GameTooltip:AddLine(boxes)
    end
    GameTooltip:Show()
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
local function disposable(item, guid)
    if everPicked[guid] then return false end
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
            print("Ultimate Rogue UI: Deleted " .. request.link)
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
                and disposable(item, guid) then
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
            if guid and pending[guid] == item.itemID and disposable(item, guid) and C_Item.IsItemGUIDInInventory(guid) then
                submit(guid, item)
            end
        end
    end
    scanBoxes(platform.Bags.Items())
end

-- The button picks the first box the player can pick; with none left it opens a box from data.lockboxes or one it saw
-- locked that reads open. A box it picked counts as open even while its tooltip lags.
-- With neither it carries no action: a key binding presses a hidden button too. Boxes the skill does not reach yet
-- keep it in sight without an action, grey, so its tooltip can list them.
local function updateBags()
    queued = false
    if not running then return end
    local spell, open, pick, count, locked, listed = knownSpell(), nil, nil, 0, {}, {}
    unmet = {}
    local items = (spell or db.autoDelete) and platform.Bags.Items() or {}
    scanBoxes(items)
    for _, item in ipairs(spell and items or {}) do
        local id = item.itemID
        if Secret.Is(id) then id = nil end
        if not notBox[id] then
            local state = readBox(C_TooltipInfo.GetBagItem(item.bag, item.slot))
            if state == false and id and not skillOf[id] then notBox[id] = true end
            local guid = state and instance(item)
            if state == "pick" and guid and picked[guid] then state = "open" end
            if guid and (state ~= "open" or wasLocked[guid]) then locked[guid] = true end
            if state == "pick" or state == "open" and (skillOf[id] or guid and wasLocked[guid]) then
                count = count + 1
                item.guid = guid
                if state == "open" then open = open or item else pick = pick or item end
            elseif state == "locked" and id and not listed[id] then
                listed[id] = true
                unmet[#unmet + 1] = id
            end
        end
    end
    table.sort(unmet, function(a, b) return (skillOf[a] or math.huge) < (skillOf[b] or math.huge) end)
    wasLocked = locked
    local box = pick or open
    if box and box == open then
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
        if unmet[1] then bagButton:SetIcon(C_Item.GetItemIconByID(unmet[1])) end
    end
    bagButton.icon:SetDesaturated(box == nil)
    target = box and { bag = box.bag, slot = box.slot, itemID = box.itemID, guid = box.guid,
        verb = box == open and "Open" or C_Spell.GetSpellName(spell) or "Pick Lock", opens = box == open }
    bagButton:SetCount(box and count or nil)
    bagButton:SetShown(box ~= nil or unmet[1] ~= nil)
    if GameTooltip:IsOwned(bagButton) then
        if bagButton:IsShown() then tip(bagButton) else GameTooltip:Hide() end
    end
end

-- Bag tooltips are read out of combat; every change in combat folds into one scan after it.
local function refreshBags()
    if queued then return end
    queued = true
    platform.Gate.When("protected", updateBags)
end

-- Runs before each press of the bag button acts. A press that opens a box trusts its mark once: a box still locked
-- after all goes back to being picked.
local function press()
    pressed = nil
    -- In combat the secure wrapper stops the press, so nothing opens or is picked.
    if not target or not target.guid or not platform.Gate.Allows("protected") then return end
    if not target.opens then
        pressed = { guid = target.guid, at = GetTime() }
    elseif picked[target.guid] then
        picked[target.guid] = nil
        -- No bag event follows a box that refuses to open.
        C_Timer.After(RECHECKS[#RECHECKS], refreshBags)
    end
end

-- The box the button was pressed on a moment ago, or nil: a Pick Lock cast by hand goes to a box of the player's choice.
local function pressedBox()
    return pressed and GetTime() - pressed.at <= PRESS_WINDOW and pressed.guid or nil
end

local function markPicked(guid)
    picked[guid], everPicked[guid] = true, true
    refreshBags()
end

local function updateTrade(closed)
    local box = not closed and knownSpell() ~= nil and readBox(C_TooltipInfo.GetTradeTargetItem(TRADE_SLOT)) == "pick"
    tradeBox = box
    platform.Gate.When("protected", function() tradeButton:SetShown(running and tradeBox) end)
end

local function build()
    local spell = data.spells.pickLock[1]
    bagButton = ui.ActionButton(UIParent, { name = "UltimateRogueUILockpick" })
    bagButton:SetIcon(C_Spell.GetSpellTexture(spell))
    bagButton:SetScript("PreClick", press)
    bagButton:SetScript("OnEnter", tip)
    bagButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.anchors.Bags(bagButton)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, boxTooltip)
    -- The attributes wait for the end of combat, so the slot they name may hold another item by then. In combat the
    -- client checks the click before the button acts, and the button does nothing; Pick Lock is out of combat anyway.
    -- Nightlock/Coat.lua on this client wraps its button the same way.
    local guard = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    SecureHandlerWrapScript(bagButton, "OnClick", guard, [[if SecureCmdOptionParse("[combat] 1") then return false end]])
    deleteButton = CreateFrame("Button", "UltimateRogueUILockpickDelete", MainMenuBarBackpackButton, "UIPanelButtonTemplate")
    deleteButton:SetSize(122, 24)
    deleteButton:SetPoint("BOTTOMRIGHT", MainMenuBarBackpackButton, "TOPRIGHT", 0, 50)
    deleteButton:SetScript("OnClick", deleteBoxes)
    deleteButton:Hide()
    tradeButton = ui.ActionButton(UIParent, { name = "UltimateRogueUILockpickTrade" })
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
        -- for its slot; the scan then moves the button on, and scans again while the tooltip may still read Locked.
        -- LazyLockBoxes/LazyLockBoxes.lua:1010-1031 and GoldGuideRogue/Core.lua:36 refresh on it too, and a bag
        -- update still refreshes as before.
        ITEM_LOCK_CHANGED = function(bag, slot)
            if target and not Secret.Is(bag) and not Secret.Is(slot) and bag == target.bag and slot == target.slot then
                refreshBags()
                if not target.opens then
                    for _, delay in ipairs(RECHECKS) do C_Timer.After(delay, refreshBags) end
                end
            end
        end,
        UNIT_SPELLCAST_SENT = function(unit, _, castGUID, spellID)
            if unit ~= "player" or Secret.Is(castGUID) or Secret.Is(spellID) or spellID ~= knownSpell() then return end
            sent[castGUID] = pressedBox()
        end,
        UNIT_SPELLCAST_SUCCEEDED = function(unit, castGUID)
            if unit ~= "player" or Secret.Is(castGUID) then return end
            local guid = sent[castGUID]
            if not guid then return end
            sent = {}
            markPicked(guid)
        end,
        -- A pick cut short: another spell's "Invalid target" right after says nothing of the box.
        UNIT_SPELLCAST_INTERRUPTED = function(unit, castGUID)
            if unit ~= "player" or Secret.Is(castGUID) or not sent[castGUID] then return end
            sent, pressed = {}, nil
        end,
        UI_ERROR_MESSAGE = function(_, message)
            if Secret.Is(message) or message ~= INVALID_TARGET then return end
            local guid = pressedBox()
            if guid then markPicked(guid) end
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
    target, wasLocked, unmet = nil, {}, {}
    picked, sent, pressed = {}, {}, nil
    if deleteButton then deleteButton:Hide() end
    if bags then bags.Stop() end
    if events then events.Stop() end
    if bagButton then bagButton:Hide() end
    if tradeButton then tradeButton:Hide() end
end
