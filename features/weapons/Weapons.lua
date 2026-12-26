-- Forever keeps a class imbue and a temporary buff on each weapon independently.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local Weapons = platform.Feature("weapons", {
    title = "Poisons & Buffs",
    tab = "bags",
    icon = { spell = data.poisons[1].spellID },
    description = "Poisons and stones in one click, with a warning, so you never fight with bare blades.",
    -- Its secure buttons are placed and shown by its own code: it starts and changes only out of combat.
    protected = true,
    defaults = {
        enabled = true,
        warnMinutes = 3,
        warnCharges = 10,
        sound = "alarm3",
        -- By inventory slot. choice: a poison family, such as "deadly", for the best rank you carry, or an item ID for
        -- that rank only. buffChoice: a stone's or oil's item ID, or nil for the best stone that fits the weapon.
        -- applied and buffApplied: the item Ultimate Rogue UI last saw applied.
        choice = {},
        applied = {},
        buffChoice = {},
        buffApplied = {},
    },
    options = {
        { key = "warnMinutes", kind = "range", label = "Warn before it ends (min, 0: never)",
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
-- Warnings this many seconds apart share one sound: both hands coated together run low together.
local TOGETHER = 15
-- A ready check, or a loading screen into a dungeon, a raid or a battleground, names every coat that is missing or has
-- less than this many minutes left.
local REMIND = 10
local GROUP = { party = true, raid = true, pvp = true, arena = true }
-- A poison or stone lasts 30 minutes: the bar that draws a secret time left spans that many ms.
local FULL = 1800000

local hands = {
    { id = 16, key = "MainHand", slotName = "MAINHANDSLOT", name = "main hand" },
    { id = 17, key = "OffHand", slotName = "SECONDARYHANDSLOT", name = "off hand", offHand = true },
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

local db, running, frame, coat, bags, events, ticker, pending, confirming, loading, quietUntil, remindAt
-- The time of the last warning sound.
local heard = -math.huge
-- The coat key's steps, in the order a press puts them on: both poisons, then both stones or oils.
local steps = {}
local function armed(id)
    local weapon = GetInventoryItemID("player", id)
    if Secret.Is(weapon) or not weapon then return false end
    return select(6, C_Item.GetItemInfoInstant(weapon)) == Enum.ItemClass.Weapon
end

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
    -- An off hand with no weapon, before Dual Wield or beside a two-hander, has no buttons and binds nothing.
    local shown = armed(id) or not hand.offHand
    local poison, buff = db.choice[id], db.buffChoice[id]
    if type(poison) == "string" then
        local family = poison
        poison = best(data.poisons, items, function(p) return p.kind == family end)
            or (topRank[family] and topRank[family].itemID)
    end
    if buff and not fits(buff, hand.kind) then buff = nil end
    buff = buff or best(data.stones, items, function(stone) return fits(stone.itemID, hand.kind) end)
    bind(hand.poison, shown and poison or nil)
    bind(hand.buff, shown and buff or nil)
    -- A bare weapon asks for a poison once the player has one, before choosing; a stone or oil only when one is bound.
    hand.poison.wanted = hand.poison.item ~= nil or best(data.poisons, items, function() return true end) ~= nil
    hand.buff.wanted = hand.buff.item ~= nil
    platform.Gate.When("protected", function()
        hand.poison.button:SetShown(shown)
        hand.buff.button:SetShown(shown)
    end)
end

local function itemIcon(item)
    if item then return C_Item.GetItemIconByID(item) end
end

-- Read both rows, even in combat when available: whether the poison row read, the poison, whether the buff row
-- read, the buff. A row that did not read keeps what Ultimate Rogue UI knew; one that read and found nothing is gone.
local function readHand(hand)
    local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot[hand.key])
    local listed = ok and not Secret.Is(list) and type(list) == "table"
    if ok and not listed then return false, nil, false, nil end
    local poison, buff
    for _, e in ipairs(listed and list or {}) do
        if Secret.Is(e) or Secret.Is(e.hasEnchant) or Secret.Is(e.enchantType) then return false, nil, false, nil end
        if e.hasEnchant then
            if e.enchantType == Enum.ItemEnchantType.Imbue then poison = e end
            if e.enchantType == Enum.ItemEnchantType.Temporary then buff = e end
        end
    end
    if poison then return true, poison, true, buff end
    -- The list sometimes omits a poison. Only an empty PaperDoll or a known stone rules it out.
    -- PaperDoll shows the imbue first, so a poison there tells us nothing about a stone behind it.
    local found, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, hand.id)
    if found and not Secret.Is(info) then
        if not info then return true, nil, true, buff end
        if not Secret.Is(info.enchantID) then
            local e = { enchantID = info.enchantID, timeLeft = info.remainingTimeMs, charges = info.chargesRemaining }
            if poisonByEnchant[e.enchantID] then return true, e, listed, buff end
            if buffByEnchant[e.enchantID] then return true, nil, true, buff or e end
        end
    end
    -- An unknown ID could belong to either row. Trust only the list's buff row.
    return false, nil, listed, buff
end

-- Everything Ultimate Rogue UI knows about the coat on a slot, so a new coat or weapon starts clean.
-- left is the time left when it reads secret: Lua only hands it to the bar, and hasSecretTime says whether it is there.
-- latest is the latest a coat first seen with a secret time can last, so reads that never settle cannot keep it.
local function forget(slot)
    slot.enchant, slot.active, slot.icon, slot.ends, slot.left, slot.hasSecretTime = nil, nil, nil, nil, nil, false
    slot.latest = nil
    slot.count, slot.charged, slot.plain, slot.warned, slot.lostAt = nil, false, false, false, nil
end

-- What one read says about the coat on a slot; e is nil when there is none. Time and charges may read secret: the own
-- countdown then goes on, and a coat with no countdown keeps the secret time for the bar. A poison that read charges
-- before is spent at 0 charges; one that never did may read 0 its whole life.
local function remember(slot, e)
    local enchant = slot.enchant
    local named = e and not Secret.Is(e.enchantID) and e.enchantID ~= nil
    if named then
        enchant = e.enchantID
        if slot.enchant and enchant ~= slot.enchant then forget(slot) end
    end
    local time, charges = e and e.timeLeft, e and e.charges
    local plain = e and not Secret.Is(time)
    -- Zero charges say spent only of the coat Ultimate Rogue UI knows: under a secret ID it may be a new one.
    local spent = named and slot.charged and not Secret.Is(charges) and charges == 0
    if not e or plain and time <= 0 or spent then
        -- The enchant and whether it read charges stay, so a spent coat still on the blade stays spent.
        if slot.ends or slot.hasSecretTime then
            slot.lostAt, slot.lostName = GetTime(), slot.active and C_Item.GetItemNameByID(slot.active)
            slot.active, slot.icon, slot.ends, slot.count, slot.warned = nil, nil, nil, nil, false
            slot.left, slot.hasSecretTime, slot.latest = nil, false, nil
        end
        return
    end
    slot.lostAt, slot.enchant, slot.plain = nil, enchant, plain
    -- The enchant ID names classic poisons and stones even after /reload or a coat put on outside Ultimate Rogue UI. Other
    -- effects use the live enchant texture. Ignore saved names that disagree with it.
    local icon = not Secret.Is(e.enchantIconID) and e.enchantIconID
    local item = (slot.poison and poisonByEnchant or buffByEnchant)[enchant]
    if not item then
        local applied = db[slot.applied][slot.hand.id]
        if not icon or icon == 0 or icon == itemIcon(applied) then item = applied end
    end
    slot.active = item
    slot.icon = itemIcon(item) or (icon and icon > 0 and icon)
    if plain then
        slot.ends, slot.left, slot.hasSecretTime, slot.latest = GetTime() + time / 1000, nil, false, nil
    else
        slot.left, slot.hasSecretTime = time, true
        slot.latest = slot.latest or GetTime() + FULL / 1000
    end
    if Secret.Is(charges) then
        slot.count = charges
    else
        slot.charged = slot.charged or (charges or 0) > 0
        slot.count = charges and charges > 0 and charges or nil
    end
end

-- A warning in chat and on screen in the theme's color of tone. Warnings close together share one sound.
local function alert(text, tone)
    print("Ultimate Rogue UI: " .. text)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(text, ui.Theme.ToneColor(tone)) end
    if GetTime() - heard >= TOGETHER then
        heard = GetTime()
        platform.Sound.Play(db.sound)
    end
end

-- name is the coat's item name, or nil when Ultimate Rogue UI does not know it.
local function say(slot, name, tone, line, ...)
    name = name or (slot.poison and "Poison" or "Weapon buff")
    alert(("%s on your %s " .. line):format(name, slot.hand.name, ...), tone)
end

-- After a read that succeeded: once per coat when it runs low by time or charges, and once when it is gone. Charges
-- and time warn only from plain reads. A warned coat warns again only once every measurement reads plain and none is
-- low: one that turns secret keeps the warning. Loading screens and the moments after them stay silent.
local function warn(slot, seconds)
    local minutes, charges = db.warnMinutes, db.warnCharges
    -- With both warnings off no coat is low.
    if minutes == 0 and charges == 0 then slot.warned = false end
    if loading or GetTime() < quietUntil or minutes == 0 and charges == 0 then
        slot.lostAt = nil
        return
    end
    if slot.lostAt then
        if GetTime() - slot.lostAt >= GONE then
            say(slot, slot.lostName, "bad", "has worn off.")
            slot.lostAt = nil
        end
        return
    end
    -- Each is true when low, false when not, nil when it reads secret.
    local lowTime, lowCharges = false, false
    if minutes > 0 then
        if slot.plain then lowTime = seconds > 0 and seconds < minutes * 60 else lowTime = nil end
    end
    if charges > 0 then
        if Secret.Is(slot.count) then lowCharges = nil else lowCharges = slot.count ~= nil and slot.count <= charges end
    end
    if (lowTime or lowCharges) and not slot.warned then
        local name = slot.active and C_Item.GetItemNameByID(slot.active)
        if lowCharges then say(slot, name, "warn", "has %d charges left.", slot.count)
        else say(slot, name, "warn", "wears off in %d min.", math.ceil(seconds / 60)) end
        slot.warned = true
    elseif lowTime == false and lowCharges == false then
        slot.warned = false
    end
end

-- What a coat needs, as the tone of its button's edge: "bad" while a weapon lacks a coat the player has, "warn" once
-- it ran low, nil while it is fine or there is nothing to put on.
local function need(slot)
    if not slot.hand.armed or not slot.wanted then return nil end
    if not slot.on then return "bad" end
    if slot.warned then return "warn" end
end

-- A bare weapon's poison button pulses while the theme animates; every other need holds a still edge.
local function paint(slot)
    local tone = need(slot)
    slot.edge:SetShown(tone ~= nil)
    if tone then slot.edge:SetTone(tone) end
    local pulse = tone == "bad" and slot.poison and ui.Theme.Animated()
    if pulse and not slot.pulse:IsPlaying() then slot.pulse:Play()
    elseif not pulse and slot.pulse:IsPlaying() then slot.pulse:Stop() end
end

local function update(slot, readable, e)
    local hand, button = slot.hand, slot.button
    -- A read that cannot tell keeps the coat. Out of combat, where reads are plain, only until the coat must have
    -- ended, or once its loss was seen.
    local bound = slot.ends or slot.latest
    if not readable and not InCombatLockdown() and (slot.lostAt or bound and GetTime() > bound) then
        readable, e = true, nil
    end
    if readable then remember(slot, e) end
    local seconds = slot.ends and math.ceil(slot.ends - GetTime()) or 0
    local active = seconds > 0 or slot.hasSecretTime
    slot.on = active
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
    -- The client draws a secret time left that no countdown of Ultimate Rogue UI's covers.
    local drawn = seconds <= 0 and slot.hasSecretTime
    if drawn then slot.bar:SetValue(slot.left) end
    slot.bar:SetShown(drawn)
    if readable then warn(slot, seconds) end
    paint(slot)
end

-- One warning naming every coat that is missing or ends within REMIND minutes. A time that reads secret says nothing.
local function remind()
    local lines, tone = {}, "warn"
    for _, slot in ipairs(steps) do
        local wanted = slot.hand.armed and slot.wanted
        local seconds = slot.ends and math.ceil(slot.ends - GetTime()) or 0
        if wanted and not slot.on then
            lines[#lines + 1] = ("No %s on your %s"):format(slot.poison and "poison" or "stone or oil", slot.hand.name)
            tone = "bad"
        elseif wanted and seconds > 0 and seconds < REMIND * 60 then
            local name = slot.active and C_Item.GetItemNameByID(slot.active) or (slot.poison and "Poison" or "Weapon buff")
            lines[#lines + 1] = ("%s on your %s ends in %d min"):format(name, slot.hand.name, math.ceil(seconds / 60))
        end
    end
    if #lines > 0 then alert(table.concat(lines, ". ") .. ".", tone) end
end

-- Out of combat the coat key points at the first step that needs its coat, or at none: 0. It holds only items in the
-- bags: a button keeps a chosen poison that ran out, and the key would stop on it. Only changes are written, and the
-- snippet's own steps in combat read as changes after it.
local function updateCoat()
    local attributes, first = {}, 0
    for i, slot in ipairs(steps) do
        local use = slot.hand.armed and slot.item and C_Item.GetItemCount(slot.item) > 0 and slot.use or false
        attributes["rui-item" .. i] = use
        if first == 0 and use and need(slot) then first = i end
    end
    attributes["rui-next"] = first
    for name, value in pairs(attributes) do
        if (coat:GetAttribute(name) or nil) ~= (value or nil) then
            coat:SetAttributes(attributes)
            return
        end
    end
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
        hand.armed = armed(hand.id)
        local readPoison, poison, readBuff, buff = readHand(hand)
        update(hand.poison, readPoison, poison)
        update(hand.buff, readBuff, buff)
    end
    if not InCombatLockdown() then updateCoat() end
    if remindAt and not loading and GetTime() >= math.max(remindAt, quietUntil) then
        remindAt = nil
        remind()
    end
end

local function refreshItems()
    if not InCombatLockdown() then
        local items = carried()
        for _, hand in ipairs(hands) do selectItems(hand, items) end
    end
    refresh()
end

local RANKS = {}
for _, rank in ipairs({ "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }) do
    RANKS[rank] = true
end
local function poisonFamily(name)
    if Secret.Is(name) or type(name) ~= "string" or name == "" then return end
    local family, rank = name:match("^(.+) ([IVX]+)$")
    if rank and RANKS[rank] then return family end
    return name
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
        local family = poisonFamily(C_Item.GetItemNameByID(list[1])) or "Poison"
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
        print("Ultimate Rogue UI: no poisons in your bags.")
    elseif not slot.poison and #menu == 1 and not db[slot.choice][hand.id] then
        print("Ultimate Rogue UI: no matching stones or oils in your bags.")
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

-- Recoating a poisoned weapon makes the game ask "Replace?" (GameDialogDefs.lua:2163-2168). REPLACE_ENCHANT is a
-- synchronous event (ItemDocumentation.lua): it fires inside the click whose UseInventoryItem targets the weapon
-- (SecureTemplates.lua, OnActionButtonClick). So Ultimate Rogue UI says yes with the game's own call only while its own poison
-- click runs, once, when the incoming coat is the chosen poison's family and the coat it replaces is a poison, never
-- a stone or an oil. The game hides its dialog once the cast starts (Blizzard_Game/Classic/EventImplementation.lua:41-45).
local function onReplace(existing, replacement)
    local slot = confirming
    confirming = nil
    if slot == coat then slot = steps[coat:GetAttribute("rui-used")] end
    if not slot or not poisonSpell[slot.item] then return end
    local old, chosen = poisonFamily(existing), poisonFamily(C_Item.GetItemNameByID(slot.item))
    if not old or not chosen or poisonFamily(replacement) ~= chosen then return end
    for _, poison in ipairs(data.poisons) do
        if poisonFamily(C_Item.GetItemNameByID(poison.itemID)) == old then
            C_Item.ReplaceEnchant()
            return
        end
    end
end

local function newSlot(hand, poison)
    local button = ui.ActionButton(frame, { name = "UltimateRogueUIWeapons" .. hand.key .. (poison and "" or "Buff") })
    local slot = { hand = hand, button = button, poison = poison, choice = poison and "choice" or "buffChoice",
        applied = poison and "applied" or "buffApplied" }
    forget(slot)
    slot.time = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slot.time:SetPoint("TOP", button, "BOTTOM", 0, -2)
    -- In the time's place, shown only while the time reads secret and Ultimate Rogue UI has no countdown of its own.
    slot.bar = ui.Bar(button, { kind = "duration" })
    slot.bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    slot.bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
    slot.bar:SetHeight(4)
    slot.bar:SetRange(0, FULL)
    slot.bar:Hide()
    -- The edge in a tone says what the coat needs; see need.
    slot.edge = ui.IconEdge(button)
    slot.edge:Hide()
    slot.pulse = slot.edge:CreateAnimationGroup()
    slot.pulse:SetLooping("BOUNCE")
    local fade = slot.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.2)
    fade:SetDuration(0.6)
    -- The template acts on press or on release, inside the OnClick between these two.
    button:SetScript("PreClick", function(_, mouse)
        confirming = slot.poison and mouse == "LeftButton" and slot.item and slot or nil
    end)
    button:SetScript("PostClick", function(_, mouse, down)
        confirming = nil
        if down then return end
        if mouse == "RightButton" and not InCombatLockdown() then openMenu(slot)
        elseif mouse == "LeftButton" and slot.item then pending = { slot = slot, item = slot.item } end
    end)
    return slot
end

-- The coat key: a hidden button that Bindings.xml binds. Out of combat updateCoat points it at the first coat needed.
-- In combat, where Lua cannot touch it, this snippet steps each press to the next coat it holds an item for, from
-- that first one or from the first poison. Every coat is its own cast, so it is one press per coat. Nightlock/Coat.lua
-- on this client does the same.
local COAT = [[
    local step = self:GetAttribute("rui-next") or 0
    local fight = SecureCmdOptionParse("[combat] 1; 0") == "1"
    local used
    if step > 0 or fight then
        if step == 0 then step = 1 end
        for k = 0, 3 do
            local s = (step + k - 1) % 4 + 1
            if self:GetAttribute("rui-item" .. s) then
                used = s
                break
            end
        end
    end
    self:SetAttribute("rui-used", used)
    self:SetAttribute("item", used and self:GetAttribute("rui-item" .. used))
    self:SetAttribute("target-slot", used and self:GetAttribute("rui-slot" .. used))
    if fight and used then self:SetAttribute("rui-next", used % 4 + 1) end
]]

local function buildCoat()
    coat = ui.ActionButton(frame, { name = "UltimateRogueUIWeaponsCoat" })
    coat:Hide()
    -- One click per key press, on its release: the snippet must step once. Nightlock registers its key the same way.
    -- useOnKeyDown is set to false, not cleared: unset, the template follows ActionButtonUseKeyDown and acts on the
    -- press it never hears. What the snippet sets is listed too, so a stopped feature's key carries nothing.
    coat:RegisterForClicks("AnyUp")
    local attributes = { type = "item", useOnKeyDown = false, item = false, ["target-slot"] = false, ["rui-used"] = false }
    for i, slot in ipairs(steps) do attributes["rui-slot" .. i] = slot.hand.id end
    coat:SetAttributes(attributes)
    SecureHandlerWrapScript(coat, "OnClick", CreateFrame("Frame", nil, frame, "SecureHandlerBaseTemplate"), COAT)
    coat:SetScript("PreClick", function() confirming = coat end)
    coat:SetScript("PostClick", function()
        confirming = nil
        if not running then return end
        local slot = steps[coat:GetAttribute("rui-used")]
        if slot then pending = { slot = slot, item = slot.item }
        elseif not InCombatLockdown() then print("Ultimate Rogue UI: no weapon needs a coat you carry.") end
    end)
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
    steps = { hands[1].poison, hands[2].poison, hands[1].buff, hands[2].buff }
    buildCoat()
end

-- A loading screen into a dungeon, a raid or a battleground reminds once the quiet after it ends; any other drops a
-- reminder still waiting.
local function entered()
    local inside, kind = IsInInstance()
    remindAt = inside and GROUP[kind] and GetTime() + QUIET or nil
    refreshItems()
end

local function readyCheck()
    refresh()
    remind()
end

function Weapons:OnEnable(saved)
    db, running = saved, true
    if not frame then build() end
    -- Right of the column under the character, under the Stealth frame.
    ui.anchors.Column.Dock(frame, "weapons")
    frame:Show()
    loading, quietUntil = false, 0
    bags = platform.Bags.OnChange(refreshItems)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast, WEAPON_SLOT_CHANGED = refresh,
        PLAYER_EQUIPMENT_CHANGED = refreshItems, PLAYER_REGEN_ENABLED = refreshItems,
        PLAYER_ENTERING_WORLD = entered, READY_CHECK = readyCheck, REPLACE_ENCHANT = onReplace,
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
    pending, confirming, remindAt, running = nil, nil, nil, false
end
