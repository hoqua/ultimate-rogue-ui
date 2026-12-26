-- Restock: at a vendor, buys what the player keeps short of the counts he set: Flash Powder, Blinding Powder, ready
-- poisons and the reagents to brew the rest. With the Poisons window open, a button brews each poison up to its count.
-- The technique is Nightlock's (Restock.lua:143-425 buys, Brewing.lua:67-100 brews); the code is Ultimate Rogue UI's.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- The Poisons skill line (Nightlock/Bench.lua:842; SkillUpForever's recipes give it as skillLine 40).
local POISONS = 40
-- Waits for the vendor's list to arrive: MERCHANT_SHOW comes before its items do (Nightlock/Restock.lua:401-405).
local SETTLE = 0.5

-- The poison families in the order of their rows. seasonal families show a row only to a player who knows one of
-- their recipes or carries one of their poisons.
local FAMILIES = {
    { kind = "instant", name = "Instant Poison" },
    { kind = "deadly", name = "Deadly Poison" },
    { kind = "crippling", name = "Crippling Poison" },
    { kind = "wound", name = "Wound Poison" },
    { kind = "mindNumbing", name = "Mind-numbing Poison" },
    { kind = "sebacious", name = "Sebacious Poison", seasonal = true },
    { kind = "numbing", name = "Numbing Poison", seasonal = true },
    { kind = "atrophic", name = "Atrophic Poison", seasonal = true },
    { kind = "occult", name = "Occult Poison", seasonal = true },
}

-- A row is one thing Restock keeps, with a count of its own: key (its option), name and ranks, weakest first. A rank
-- is { itemID, recipe, makes, reagents } as in shared/data/Items.lua; a supply bought only from vendors has no recipe.
local function rank(entry)
    local reagents = {}
    for i, pair in ipairs(entry.reagents or {}) do reagents[i] = { pair[1], pair[2] } end
    return { itemID = entry.itemID, recipe = entry.recipe, makes = entry.makes or 1, reagents = reagents }
end
local rows = {
    { key = "flashPowder", name = "Flash Powder", ranks = { rank({ itemID = data.items.flashPowder }) } },
    { key = "blindingPowder", name = "Blinding Powder", ranks = { rank(data.blindingPowder) } },
}
for _, family in ipairs(FAMILIES) do
    local ranks = {}
    for _, poison in ipairs(data.poisons) do
        if poison.kind == family.kind then ranks[#ranks + 1] = { order = poison.rank, entry = rank(poison) } end
    end
    table.sort(ranks, function(a, b) return a.order < b.order end)
    for i, r in ipairs(ranks) do ranks[i] = r.entry end
    rows[#rows + 1] = { key = family.kind, name = family.name, ranks = ranks, seasonal = family.seasonal }
end

-- Recipes the open Poisons window said the player has learned this session. The spellbook answers the rest.
local learned = {}
local function knows(recipe)
    return recipe ~= nil and (learned[recipe] or C_SpellBook.IsSpellKnown(recipe))
end
-- The rank the player brews, the highest whose recipe he knows, and its place in ranks; nil while he knows none.
local function brewed(row)
    for i = #row.ranks, 1, -1 do
        if knows(row.ranks[i].recipe) then return row.ranks[i], i end
    end
end
-- What counts toward the row's count: the rank he brews and better ones, so a new rank stocks up anew; every rank
-- while he knows no recipe.
local function carried(row, from)
    local n = 0
    for i = from or 1, #row.ranks do n = n + C_Item.GetItemCount(row.ranks[i].itemID) end
    return n
end
local function seasonalShown(row)
    return function()
        for _, r in ipairs(row.ranks) do
            if knows(r.recipe) or C_Item.GetItemCount(r.itemID) > 0 then return true end
        end
        return false
    end
end

-- Off until the player turns it on: it spends his gold at every vendor.
local defaults = { enabled = false, goldLimit = 5 }
local options = {}
for _, row in ipairs(rows) do
    defaults[row.key] = 0
    local itemID = row.ranks[#row.ranks].itemID
    local icon = C_Item.GetItemIconByID(itemID) or 134400
    options[#options + 1] = { key = row.key, kind = "range", min = 0, max = 60, step = 1, itemID = itemID,
        label = "|T" .. icon .. ":16:16|t Keep " .. row.name, shown = row.seasonal and seasonalShown(row) or nil }
end
-- Only the powders are bought unasked, a few at a time; poisons wait for the player to set a count.
defaults.flashPowder, defaults.blindingPowder = 5, 5
options[#options + 1] = { key = "goldLimit", kind = "range", label = "Spend at most, gold per visit",
    min = 1, max = 100, step = 1 }

local Restock = platform.Feature("restock", {
    title = "Restock",
    -- A tab of its own: a row per count does not fit under Bags & Weapons without a scroll bar.
    icon = { spell = data.spells.poisons[1] },
    description = "Buys powders and poison reagents at vendors and brews poisons, so you never run dry.",
    defaults = defaults,
    options = options,
})

local db, events, bags, brewButton, settle
-- The vendor visit: open while a vendor's window is, done once this visit bought or said why it could not.
local visit = { open = false, done = false }
local poisonsOpen = false
-- What the brew button does on its next click: { recipe, itemID, n, name, count }, or nil.
local job

local function money(copper)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

-- Buying ----------------------------------------------------------------------------------------------------------

-- What the vendor sells for plain money, by itemID: { index, name, price of a bundle of per items, per, left (bundles,
-- or -1 for no limit), usable, chunk (the most items one purchase takes, whole bundles), stack }.
-- Mainline/MerchantFrame.lua:286-373 reads the same. A vendor sells only whole bundles: BuyMerchantItem takes a count
-- of items, and the game's own split frame steps it by stackCount (MerchantItemButton_BuyMultipleStacks,
-- StackSplitFrame.lua minSplit).
local function vendorStock()
    local stock = {}
    for index = 1, GetMerchantNumItems() do
        local itemID, info = GetMerchantItemID(index), C_MerchantFrame.GetItemInfo(index)
        if itemID and info and info.price > 0 and info.isPurchasable and not info.hasExtendedCost
            and info.currencyID == nil and info.numAvailable ~= 0 then
            local per = math.max(1, info.stackCount)
            local chunk = math.max(1, math.floor((GetMerchantItemMaxStack(index) or 1) / per)) * per
            stock[itemID] = { index = index, name = info.name or C_Item.GetItemNameByID(itemID) or ("item " .. itemID),
                price = info.price, per = per, left = info.numAvailable < 0 and -1 or info.numAvailable,
                usable = info.isUsable, chunk = chunk, stack = C_Item.GetItemMaxStackSizeByID(itemID) or chunk }
        end
    end
    return stock
end

-- Free slots in the bags that take anything (bag family 0).
local function freeSlots()
    local free = 0
    for bag = 0, NUM_BAG_SLOTS do
        local n, family = C_Container.GetContainerNumFreeSlots(bag)
        if family == nil or family == 0 then free = free + n end
    end
    return free
end

-- How many of each item to reach the counts, in the rows' order: a ready poison the vendor sells covers its row, else
-- the reagents of the rank the player brews do. Reagents add up over rows and count what he carries once.
local function wanted(stock)
    local order, direct, reagents = {}, {}, {}
    local function add(itemID)
        if direct[itemID] == nil and reagents[itemID] == nil then order[#order + 1] = itemID end
    end
    for _, row in ipairs(rows) do
        local count = db[row.key]
        local brew, from = brewed(row)
        local short = count - carried(row, from)
        if count > 0 and short > 0 then
            local ready
            for i = #row.ranks, from or 1, -1 do
                local sold = stock[row.ranks[i].itemID]
                if sold and sold.usable then ready = row.ranks[i]; break end
            end
            if ready then
                add(ready.itemID)
                direct[ready.itemID] = (direct[ready.itemID] or 0) + short
            elseif brew and brew.recipe then
                local brews = math.ceil(short / brew.makes)
                for _, pair in ipairs(brew.reagents) do
                    add(pair[1])
                    reagents[pair[1]] = (reagents[pair[1]] or 0) + brews * pair[2]
                end
            end
        end
    end
    local list = {}
    for _, itemID in ipairs(order) do
        local n = direct[itemID] or reagents[itemID] - C_Item.GetItemCount(itemID)
        if n > 0 then list[#list + 1] = { itemID = itemID, n = n } end
    end
    return list
end

-- The purchases within the gold limit, the money and the bags, in whole bundles: a list of { itemID, n (items), cost,
-- sold }, their total, and "gold" or "bags" when one of them cut a purchase short.
local function shopping(stock)
    local limit = db.goldLimit * 10000
    local budget = math.min(GetMoney(), limit)
    local slots = freeSlots()
    local buys, spent, short = {}, 0, nil
    for _, want in ipairs(wanted(stock)) do
        local sold = stock[want.itemID]
        if sold then
            local bundles = math.ceil(want.n / sold.per)
            if sold.left >= 0 then bundles = math.min(bundles, sold.left) end
            local afford = math.floor((budget - spent) / sold.price)
            if afford < bundles then bundles, short = afford, "gold" end
            local top = (sold.stack - C_Item.GetItemCount(want.itemID) % sold.stack) % sold.stack
            local room = math.floor((top + slots * sold.stack) / sold.per)
            if room < bundles then bundles, short = room, "bags" end
            if bundles > 0 then
                local n, cost = bundles * sold.per, bundles * sold.price
                spent = spent + cost
                slots = slots - math.ceil(math.max(0, n - top) / sold.stack)
                buys[#buys + 1] = { itemID = want.itemID, n = n, cost = cost, sold = sold }
            end
        end
    end
    return buys, spent, short
end

local function restock()
    settle = nil
    if not visit.open or visit.done or GetMerchantNumItems() == 0 then return end
    local buys, spent, short = shopping(vendorStock())
    if #buys == 0 and not short then return end
    visit.done = true
    local why
    if short == "gold" then
        why = GetMoney() < db.goldLimit * 10000 and "not enough gold" or ("your " .. db.goldLimit .. "g limit")
    elseif short == "bags" then
        why = "full bags"
    end
    if #buys == 0 then
        print("Ultimate Rogue UI Restock: bought nothing, stopped by " .. why .. ".")
        return
    end
    local parts = {}
    for _, buy in ipairs(buys) do
        local left = buy.n
        while left > 0 do
            local chunk = math.min(left, buy.sold.chunk)
            BuyMerchantItem(buy.sold.index, chunk)
            left = left - chunk
        end
        parts[#parts + 1] = buy.n .. " " .. buy.sold.name
    end
    print("Ultimate Rogue UI Restock: bought " .. table.concat(parts, ", ") .. " for " .. money(spent)
        .. (why and (", stopped by " .. why) or "") .. ".")
end

local function waitForList()
    if not visit.open or visit.done or settle then return end
    settle = C_Timer.NewTimer(SETTLE, restock)
end

-- Brewing ---------------------------------------------------------------------------------------------------------

-- The first row short of its count that the player can brew now, as many brews as the count needs and the reagents
-- allow.
local function nextBrew()
    for _, row in ipairs(rows) do
        local count = db[row.key]
        local brew, from = brewed(row)
        if count > 0 and brew and brew.recipe then
            local short = count - carried(row, from)
            if short > 0 then
                local n = math.min(math.ceil(short / brew.makes), C_TradeSkillUI.GetCraftableCount(brew.recipe))
                if n > 0 then
                    return { recipe = brew.recipe, itemID = brew.itemID, n = n, count = count,
                        name = C_Item.GetItemNameByID(brew.itemID) or row.name }
                end
            end
        end
    end
end

local function tip(button)
    if not job then return end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(job.name, 1, 1, 1)
    GameTooltip:AddLine("Brews up to " .. job.count .. " in your bags, the count Restock keeps.")
    GameTooltip:Show()
end

local function refreshBrew()
    if poisonsOpen then
        for _, row in ipairs(rows) do
            for _, r in ipairs(row.ranks) do
                local info = r.recipe and C_TradeSkillUI.GetRecipeInfo(r.recipe)
                if info and info.learned then learned[r.recipe] = true end
            end
        end
    end
    job = db and poisonsOpen and ProfessionsFrame and nextBrew() or nil
    if not brewButton then return end
    if job then
        brewButton:SetParent(ProfessionsFrame)
        brewButton:ClearAllPoints()
        brewButton:SetPoint("BOTTOMRIGHT", ProfessionsFrame, "TOPRIGHT", -4, 2)
        brewButton:SetText(("Brew %d %s"):format(job.n, job.name))
        if GameTooltip:IsOwned(brewButton) then tip(brewButton) end
    elseif GameTooltip:IsOwned(brewButton) then
        GameTooltip:Hide()
    end
    brewButton:SetShown(job ~= nil)
end

-- The window may show another profession, or Poisons after another one, without closing. Only the player's own list,
-- once it has loaded, says what he knows: not another rogue's linked one, a guild's or an NPC's
-- (Professions.InLocalCraftingMode, Blizzard_Professions.lua:377-383), nor one still changing
-- (Blizzard_ProfessionsFrame.lua waits out IsDataSourceChanging; Blizzard_Professions.lua:285 IsTradeSkillReady).
-- The next TRADE_SKILL_LIST_UPDATE looks again.
local function tradeSkill(open)
    local skill = C_TradeSkillUI
    poisonsOpen = open and skill.GetBaseProfessionInfo().professionID == POISONS and skill.IsTradeSkillReady()
        and not skill.IsDataSourceChanging() and not (skill.IsNPCCrafting() or skill.IsTradeSkillGuild()
        or skill.IsTradeSkillGuildMember() or skill.IsTradeSkillLinked())
    refreshBrew()
end

-- One batch per click, as the game wants a click for each (Nightlock/Brewing.lua:67-100). The game refuses a batch
-- while one brews, in its own words.
local function brew(_, _, down)
    if down or not job then return end
    C_TradeSkillUI.CraftRecipe(job.recipe, job.n)
end

local function build()
    brewButton = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
    brewButton:SetSize(230, 24)
    brewButton:SetScript("OnClick", brew)
    brewButton:SetScript("OnEnter", tip)
    brewButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    brewButton:Hide()
end

function Restock:OnEnable(saved)
    db = saved
    if not brewButton then build() end
    visit.open, visit.done = false, false
    bags = platform.Bags.OnChange(refreshBrew)
    events = platform.Events.Listen({
        MERCHANT_SHOW = function()
            visit.open, visit.done = true, false
            waitForList()
        end,
        MERCHANT_UPDATE = waitForList,
        MERCHANT_CLOSED = function()
            visit.open = false
            if settle then settle:Cancel(); settle = nil end
        end,
        TRADE_SKILL_SHOW = function() tradeSkill(true) end,
        TRADE_SKILL_LIST_UPDATE = function() tradeSkill(true) end,
        TRADE_SKILL_DATA_SOURCE_CHANGED = function() tradeSkill(true) end,
        TRADE_SKILL_CLOSE = function() tradeSkill(false) end,
    })
    refreshBrew()
end

function Restock:OnSettings()
    refreshBrew()
end

function Restock:OnDisable()
    db, job = nil, nil
    visit.open, visit.done = false, false
    if settle then settle:Cancel(); settle = nil end
    if bags then bags.Stop() end
    if events then events.Stop() end
    if brewButton then brewButton:Hide() end
end
