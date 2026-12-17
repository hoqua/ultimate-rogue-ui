-- Lockpick: a button over the backpack that picks the first locked box in the bags, and one beside the trade window
-- that picks the box the other player put in the slot for items that are not traded.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local Lockpick = platform.Feature("lockpick", {
    title = "Lockpicking",
    icon = { spell = data.spells.pickLock[1] },
    description = "A button over your backpack picks the first locked box in your bags, and one beside the trade window"
        .. " picks the box another player hands you, with a sound when it arrives. No digging through bags for boxes.",
    defaults = { enabled = true, tradeSound = "bell" },
    options = {
        { key = "tradeSound", kind = "sound", label = "Sound when a locked box is in trade" },
    },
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

local function pickable(tooltip)
    local locked = false
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if Secret.Is(line.leftText) or red(line.leftColor) then return false end
        locked = locked or line.leftText == LOCKED_TEXT
    end
    return locked
end

local function knownSpell()
    for _, id in ipairs(data.spells.pickLock) do
        if C_SpellBook.IsSpellKnown(id) then return id end
    end
end

local function updateBags()
    queued = false
    if not running then return end
    local spell, first, count = knownSpell(), nil, 0
    if spell then
        for _, item in ipairs(platform.Bags.Items()) do
            if pickable(C_TooltipInfo.GetBagItem(item.bag, item.slot)) then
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
    local box = not closed and knownSpell() ~= nil and pickable(C_TooltipInfo.GetTradeTargetItem(TRADE_SLOT))
    if box and not tradeBox then platform.Sound.Play(db.tradeSound) end
    tradeBox = box
    platform.Gate.When("protected", function() tradeButton:SetShown(running and tradeBox) end)
end

local function build()
    local spell = data.spells.pickLock[1]
    bagButton = ui.ActionButton(UIParent, { name = "RogueUILockpick" })
    bagButton:SetIcon(C_Spell.GetSpellTexture(spell))
    ui.anchors.Bags(bagButton)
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
        SPELLS_CHANGED = refreshBags,
        SKILL_LINES_CHANGED = refreshBags,
        TRADE_SHOW = function() updateTrade(false) end,
        TRADE_TARGET_ITEM_CHANGED = function() updateTrade(false) end,
        TRADE_CLOSED = function() updateTrade(true) end,
    })
    refreshBags()
    updateTrade(false)
end

function Lockpick:OnSettings() end

function Lockpick:OnDisable()
    running = false
    if bags then bags.Stop() end
    if events then events.Stop() end
    if bagButton then bagButton:Hide() end
    if tradeButton then tradeButton:Hide() end
end
