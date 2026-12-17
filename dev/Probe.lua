-- /rui probe: reports which values this client hides from addons, in or out of combat.
-- Each result is "secret", "error: ...", or the readable value, and is kept in RogueUIDB.probe.
local _, ns = ...

local function isSecret(v)
    if not issecretvalue then return false end
    local ok, secret = pcall(issecretvalue, v)
    return not ok or secret
end

-- Runs fn protected and describes the value it returns.
local function try(fn)
    local ok, v = pcall(fn)
    if not ok then return "error: " .. tostring(v) end
    if isSecret(v) then return "secret" end
    return tostring(v)
end

local function present(v)
    return v and "present" or "missing"
end

local function firstNameplate()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, exists = pcall(UnitExists, unit)
        if ok and not isSecret(exists) and exists then return unit end
    end
end

local function targetDebuff(field)
    return try(function()
        local aura = C_UnitAuras.GetAuraDataByIndex("target", 1, "HARMFUL|PLAYER")
        if not aura then return "no debuff" end
        return aura[field]
    end)
end

local function mainHand(field)
    return try(function()
        local entry = C_Item.GetWeaponEnchantInfo(0)[1]
        if not entry then return "no entry" end
        return entry[field]
    end)
end

local function spellID(name)
    return try(function()
        local info = C_Spell.GetSpellInfo(name)
        return info and info.spellID or "unknown"
    end)
end

-- Bag items whose name mentions something a rogue uses, with the spell the item casts.
local WANTED = { "Tea", "Poison", "Stone", "Lockbox", "Box", "Chest", "Flash Powder" }

local function wanted(name)
    for _, word in ipairs(WANTED) do
        if name:find(word, 1, true) then return true end
    end
end

local function bagItems()
    local found, seen = {}, {}
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            local name = id and not seen[id] and C_Item.GetItemNameByID(id)
            if name and wanted(name) then
                seen[id] = true
                local spellName, spellID = C_Item.GetItemSpell(id)
                found[#found + 1] = { "bag item " .. name,
                    "itemID " .. id .. ", spell " .. tostring(spellName) .. " " .. tostring(spellID) }
            end
        end
    end
    return found
end

local function checks()
    local plate = firstNameplate()
    local function onPlate(fn)
        if not plate then return "no plate" end
        return try(function() return fn(plate) end)
    end
    return {
        { "in combat", try(InCombatLockdown) },
        { "issecretvalue", present(issecretvalue) },
        { "Frame:SetAlphaFromBoolean", present(UIParent.SetAlphaFromBoolean) },
        { "Texture:SetAlphaFromBoolean", try(function() return UIParent:CreateTexture().SetAlphaFromBoolean ~= nil end) },
        { "AuraContainer frame", try(function()
            return CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate") and "created"
        end) },
        { "C_UnitAuras.AddAuraSound", present(C_UnitAuras and C_UnitAuras.AddAuraSound) },
        { "C_UnitAuras.GetAuraDuration", present(C_UnitAuras and C_UnitAuras.GetAuraDuration) },
        { "target portrait frame", try(function() return TargetFrame.TargetFrameContainer.Portrait and "present" end) },
        { "energy UnitPower", try(function() return UnitPower("player", 3) end) },
        { "combo GetComboPoints", try(function() return GetComboPoints("player", "target") end) },
        { "target GUID", try(function() return UnitGUID("target") end) },
        { "target debuff duration", targetDebuff("duration") },
        { "target debuff expirationTime", targetDebuff("expirationTime") },
        { "target debuff spellId", targetDebuff("spellId") },
        { "nameplate unit", plate or "none visible" },
        { "nameplate UnitAffectingCombat", onPlate(UnitAffectingCombat) },
        { "nameplate GUID", onPlate(UnitGUID) },
        { "main hand enchantID", mainHand("enchantID") },
        { "main hand timeLeft", mainHand("timeLeft") },
        { "main hand charges", mainHand("charges") },
        { "spellID Shank", spellID("Shank") },
        { "spellID Poised", spellID("Poised") },
        { "spellID Thistle Tea", spellID("Thistle Tea") },
    }
end

function ns.Probe()
    local phase = InCombatLockdown() and "combat" or "rest"
    local lines = {}
    print("|cffffd100RogueUI probe|r (" .. phase .. ")")
    local all = checks()
    local ok, items = pcall(bagItems)
    if ok then
        for _, item in ipairs(items) do all[#all + 1] = item end
    else
        all[#all + 1] = { "bag scan", "error: " .. tostring(items) }
    end
    for _, check in ipairs(all) do
        local line = check[1] .. ": " .. check[2]
        lines[#lines + 1] = line
        print("  " .. line)
    end
    RogueUIDB.probe = RogueUIDB.probe or {}
    RogueUIDB.probe[phase] = lines
end
