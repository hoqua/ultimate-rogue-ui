-- /rui probe: reports which values this client hides from addons, in or out of combat.
-- Each result is "secret", "error: ...", "skipped: ...", or the readable value, and is kept in RogueUIDB.probe.
-- Aura data is read only while the gate allows "auraRead": a read while auras are secret throws and taints RogueUI.
local _, ns = ...

local isSecret = ns.platform.Secret.Is
local Gate = ns.platform.Gate

local SKIPPED = "skipped: auras are secret now (combat, encounter, key or PvP match)"
local RESTRICTIONS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }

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

-- Every value fn returns, each described as try describes one.
local function tryAll(fn)
    local function collect(...) return select("#", ...), { ... } end
    local n, results = collect(pcall(fn))
    if not results[1] then return "error: " .. tostring(results[2]) end
    local parts = {}
    for i = 2, n do parts[#parts + 1] = isSecret(results[i]) and "secret" or tostring(results[i]) end
    return n > 1 and table.concat(parts, ", ") or "nothing"
end

-- Diminishing Returns keys every enemy player's plate as Diminish.Key does: by GUID, by name where the GUID is secret,
-- as in a battleground, or not at all. One count of each over the player plates on screen.
local function drPlates()
    local counts = { GUID = 0, name = 0, none = 0 }
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, player = pcall(UnitIsPlayer, unit)
        if ok and not isSecret(player) and player then
            local okKey, key = pcall(ns.platform.Diminish.Key, unit)
            local kind = not okKey and "none" or not key and "none" or key:find("^name:") and "name" or "GUID"
            counts[kind] = counts[kind] + 1
        end
    end
    return ("GUID %d, name %d, none %d"):format(counts.GUID, counts.name, counts.none)
end

local function firstNameplate()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, exists = pcall(UnitExists, unit)
        if ok and not isSecret(exists) and exists then return unit end
    end
end

local function targetDebuff(field)
    if not Gate.Allows("auraRead") then return SKIPPED end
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

-- What the gate and the client say about restrictions now, to check the gate's needs against the game.
local function restrictions()
    local found = {
        { "gate protected", tostring(Gate.Allows("protected")) },
        { "gate auraFrames", tostring(Gate.Allows("auraFrames")) },
        { "gate auraRead", tostring(Gate.Allows("auraRead")) },
        { "IsLoggedIn", try(IsLoggedIn) },
        { "C_Secrets.ShouldAurasBeSecret", try(function() return C_Secrets.ShouldAurasBeSecret() end) },
    }
    for _, name in ipairs(RESTRICTIONS) do
        found[#found + 1] = { "restriction " .. name, try(function()
            return C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType[name])
        end) }
    end
    return found
end

-- Verify the actual Forever rules and English text on this character's highest known rank.
local function spellTooltip(ranks)
    return try(function()
        local id = ns.platform.KnownRank(ranks) or ranks[1]
        local tooltip = C_TooltipInfo.GetSpellByID(id)
        if not tooltip then return "missing " .. id end
        local lines = { tostring(id) }
        for _, line in ipairs(tooltip.lines) do
            for _, field in ipairs({ "leftText", "rightText" }) do
                local value = line[field]
                if isSecret(value) then return "secret" end
                if value then lines[#lines + 1] = value end
            end
        end
        return table.concat(lines, " / ")
    end)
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
        { "combo UnitPower", try(function() return UnitPower("player", Enum.PowerType.ComboPoints) end) },
        -- Whether an Immediate value a bar already eases toward ends the ease; the pips finish it with SetToTargetValue.
        { "StatusBar Immediate to its own target", try(function()
            local bar = CreateFrame("StatusBar", nil, UIParent)
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar:SetValue(1, Enum.StatusBarInterpolation.ExponentialEaseOut)
            bar:SetValue(1, Enum.StatusBarInterpolation.Immediate)
            local drawn, easing = bar:GetInterpolatedValue(), bar:IsInterpolating()
            bar:SetToTargetValue()
            local after = bar:GetInterpolatedValue()
            bar:Hide()
            return ("drawn %s, easing %s, after SetToTargetValue %s"):format(drawn, tostring(easing), after)
        end) },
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
        { "C_SpellDiminish.IsSystemSupported", try(function() return C_SpellDiminish.IsSystemSupported() end) },
        { "CVar spellDiminishPVPEnemiesEnabled", try(function() return C_CVar.GetCVar("spellDiminishPVPEnemiesEnabled") end) },
        { "CVar spellDiminishPVPOnlyTriggerableByMe", try(function() return C_CVar.GetCVar("spellDiminishPVPOnlyTriggerableByMe") end) },
        { "DR knows player plates by", drPlates() },
        { "Stealth tooltip", spellTooltip(ns.data.spells.stealth) },
        { "Vanish tooltip", spellTooltip(ns.data.spells.vanish) },
        { "Hunter's Mark tooltip", spellTooltip(ns.data.spells.huntersMark) },
        { "Faerie Fire tooltip", spellTooltip(ns.data.spells.faerieFire) },
        { "spellID Shank", spellID("Shank") },
        { "spellID Poised", spellID("Poised") },
        { "spellID Thistle Tea", spellID("Thistle Tea") },
        -- What the features drawn from other rogue addons lean on: usable and in range, real costs, item cooldowns,
        -- health, swing speed and the curves the client evaluates itself.
        { "IsSpellUsable Sinister Strike", tryAll(function() return C_Spell.IsSpellUsable("Sinister Strike") end) },
        { "IsSpellUsable Riposte", tryAll(function() return C_Spell.IsSpellUsable("Riposte") end) },
        { "IsSpellInRange Sinister Strike", tryAll(function() return C_Spell.IsSpellInRange("Sinister Strike", "target") end) },
        { "Sinister Strike cost", try(function() return C_Spell.GetSpellPowerCost("Sinister Strike")[1].cost end) },
        { "Eviscerate cost", try(function() return C_Spell.GetSpellPowerCost("Eviscerate")[1].cost end) },
        { "energy UnitPowerMax", try(function() return UnitPowerMax("player", 3) end) },
        { "player UnitHealth", try(function() return UnitHealth("player") end) },
        { "target UnitHealthPercent", try(function() return UnitHealthPercent("target") end) },
        { "UnitAttackSpeed", tryAll(function() return UnitAttackSpeed("player") end) },
        { "Thistle Tea GetItemCooldown", tryAll(function() return C_Item.GetItemCooldown(7676) end) },
        { "C_Item.ReplaceEnchant", present(C_Item.ReplaceEnchant) },
        { "C_CurveUtil.CreateColorCurve", present(C_CurveUtil and C_CurveUtil.CreateColorCurve) },
        { "Enum.DurationTextBindingProperty", present(Enum.DurationTextBindingProperty) },
        -- The Kick cue: the target's cast as Lua sees it, and Kick's cooldown as a duration object for the swipe. A
        -- cast the target starts after the probe also lands in RogueUIDB.probe.events.
        { "target UnitCastingInfo", tryAll(function() return UnitCastingInfo("target") end) },
        { "target UnitChannelInfo", tryAll(function() return UnitChannelInfo("target") end) },
        { "C_Spell.GetSpellCooldownDuration", present(C_Spell.GetSpellCooldownDuration) },
        { "Kick GetSpellCooldownDuration", try(function() return C_Spell.GetSpellCooldownDuration(1766, true) end) },
        -- Pick Pocket marks: the two errors for an emptied pocket, the name the client gives an error, the loot's source.
        { "ERR_ALREADY_PICKPOCKETED", try(function() return ERR_ALREADY_PICKPOCKETED end) },
        { "SPELL_FAILED_TARGET_NO_POCKETS", try(function() return SPELL_FAILED_TARGET_NO_POCKETS end) },
        { "GetGameMessageInfo", present(GetGameMessageInfo) },
        { "GetLootSourceInfo", present(GetLootSourceInfo) },
        -- Stealth Blockers' count to leaving combat: whether an NPC holds the player, and what counts as a harmful cast.
        { "player UnitThreatSituation", tryAll(function() return UnitThreatSituation("player") end) },
        { "player threat secret", try(function() return C_Secrets.ShouldUnitThreatStateBeSecret("player") end) },
        { "IsSpellHarmful Sinister Strike", try(function() return C_Spell.IsSpellHarmful("Sinister Strike") end) },
    }
end

-- Every debuff on the player with its tooltip text, to learn which ones block or break stealth.
local function playerDebuffs()
    if not Gate.Allows("auraRead") then return { { "player debuffs", SKIPPED } } end
    local found = {}
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
        if not ok then
            found[#found + 1] = { "player debuffs", "error: " .. tostring(aura) }
            break
        end
        if not aura then break end
        local tooltip = try(function()
            local lines = {}
            for _, line in ipairs(C_TooltipInfo.GetUnitDebuffByAuraInstanceID("player", aura.auraInstanceID).lines) do
                lines[#lines + 1] = line.leftText
            end
            return table.concat(lines, " / ")
        end)
        found[#found + 1] = { "player debuff " .. try(function() return aura.name end),
            "spellId " .. try(function() return aura.spellId end)
            .. ", duration " .. try(function() return aura.duration end)
            .. ", dispel " .. try(function() return aura.dispelName end)
            .. ", tooltip " .. tooltip }
    end
    if #found == 0 then found[1] = { "player debuffs", "none" } end
    return found
end

-- Whether the client hides each rogue aura, which aura filter words it accepts, and what an AuraContainer can do.
local SPELLS = {
    { "Slice and Dice", 5171 }, { "Rupture", 1943 }, { "Garrote", 703 }, { "Sap", 6770 },
    { "Kidney Shot", 408 }, { "Cheap Shot", 1833 }, { "Gouge", 1776 }, { "Blind", 2094 },
    { "Death Mark", 1316709 }, { "Adrenaline Rush", 13750 }, { "Blade Flurry", 13877 },
    { "Ghostly Strike", 14278 }, { "Ghostly Strike permit", 1329326 },
    { "Expose Armor", 8647 },
}
local FILTERS = { "HARMFUL|PLAYER", "HARMFUL|CROWD_CONTROL", "HARMFUL|CROWD_CONTROL|PLAYER",
    "HARMFUL|!PLAYER|!CROWD_CONTROL", "HARMFUL|IMPORTANT", "HARMFUL|RAID", "HELPFUL|BIG_DEFENSIVE", "HARMFUL|NOT_A_FILTER" }

local function auraRules()
    local found = {}
    for _, spell in ipairs(SPELLS) do
        found[#found + 1] = { "aura secret " .. spell[1],
            try(function() return C_Secrets.ShouldSpellAuraBeSecret(spell[2]) end)
            .. ", secrecy " .. try(function() return C_Secrets.GetSpellAuraSecrecy(spell[2]) end) }
    end
    for _, filter in ipairs(FILTERS) do
        found[#found + 1] = { "filter " .. filter, Gate.Allows("auraRead") and try(function()
            return select("#", C_UnitAuras.GetAuraSlots("player", filter)) .. " values"
        end) or SKIPPED }
    end
    local ok, container = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    if ok then
        local methods = {}
        local index = getmetatable(container).__index
        for name in pairs(type(index) == "table" and index or {}) do
            local lower = name:lower()
            if lower:find("aura") or lower:find("slot") or lower:find("filter") or lower:find("unit") then
                methods[#methods + 1] = name
            end
        end
        table.sort(methods)
        found[#found + 1] = { "AuraContainer methods", table.concat(methods, ", ") }
        found[#found + 1] = { "AuraContainer unknown filter key", Gate.Allows("auraFrames") and try(function()
            container:AddAuraSlot("RogueUIProbe", "HARMFUL", { candidateFilters = { notAFilterKey = true } })
            return "accepted"
        end) or SKIPPED }
        container:Hide()
    end
    return found
end

-- Which of Ghostly Strike's two buffs the client puts on the player, with its time: its own 14278, the dodge, and
-- 1329326, the permit to Ambush or Garrote out of Stealth, which the Timers row times alone. Out of combat only: the
-- probe reads it when it runs and a moment after each Ghostly Strike the player casts once it ran.
local GHOSTLY = { { "dodge", ns.data.spells.ghostlyStrike[1] }, { "permit", ns.data.spells.ghostlyStrikePermit[1] } }

local function ghostlyAuras()
    if not Gate.Allows("auraRead") then return SKIPPED end
    local parts = {}
    for _, buff in ipairs(GHOSTLY) do
        parts[#parts + 1] = buff[2] .. " " .. buff[1] .. " " .. try(function()
            local aura = C_UnitAuras.GetUnitAuraBySpellID("player", buff[2])
            if not aura then return "not on" end
            return "on, duration " .. try(function() return aura.duration end)
        end)
    end
    return table.concat(parts, "; ")
end

-- The fall-off sounds RogueUI holds now, one row per unit: how many the client took, how many it refused (no
-- auraSoundID came back), and their spell IDs. Trackers registers Garrote and Rupture on "target".
local function auraSounds()
    local found, byUnit = {}, {}
    for _, sound in ipairs(ns.platform.Sound.Registered()) do
        local row = byUnit[sound.unit]
        if not row then
            row = { taken = 0, refused = 0, spells = {} }
            byUnit[sound.unit] = row
            found[#found + 1] = { "aura sounds on " .. sound.unit, row }
        end
        if sound.soundID then row.taken = row.taken + 1 else row.refused = row.refused + 1 end
        row.spells[#row.spells + 1] = sound.spellID
    end
    for _, entry in ipairs(found) do
        local row = entry[2]
        entry[2] = row.taken .. " taken, " .. row.refused .. " refused: " .. table.concat(row.spells, " ")
    end
    if #found == 0 then found[1] = { "aura sounds", "none registered" } end
    return found
end

-- What the Sap feature leans on in a battleground: the combat flag of the nameplates, which ends a slot whose target
-- turned to combat, and how the client lets a unit be known, by GUID or, where that is secret, by a player's name.
-- One count per kind of plate: players and the rest, with how many read, how many are secret, how many the client refused.
local function onPlates(read)
    local counts = {}
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, exists = pcall(UnitExists, unit)
        if ok and not isSecret(exists) and exists then
            local okPlayer, player = pcall(UnitIsPlayer, unit)
            local kind = "unknown"
            if okPlayer and not isSecret(player) then kind = player and "players" or "others" end
            local count = counts[kind] or { readable = 0, secret = 0, refused = 0 }
            counts[kind] = count
            local okRead, v = pcall(read, unit)
            if not okRead then count.refused = count.refused + 1
            elseif isSecret(v) then count.secret = count.secret + 1
            else count.readable = count.readable + 1 end
        end
    end
    local parts = {}
    for _, kind in ipairs({ "players", "others", "unknown" }) do
        local count = counts[kind]
        if count then
            parts[#parts + 1] = kind .. " " .. count.readable .. " readable, " .. count.secret .. " secret, "
                .. count.refused .. " refused"
        end
    end
    return #parts > 0 and table.concat(parts, "; ") or "no plate"
end

-- How the Sap feature knows the unit: by its GUID, by a player's name where the GUID is secret, or not at all.
local function knownBy(unit)
    local ok, key = pcall(ns.platform.Diminish.Key, unit, true)
    if not ok then return "error: " .. tostring(key) end
    if not key then return "unknown: no timer can start or match" end
    return key:find("^name:") and "name" or "GUID"
end

-- The state of the client's Sap row for a unit: live, or why not.
local function sapRow(key)
    local row = ns.ui.TimerList("timers"):Get(key)
    if not row then return "none: Sap has not been on" end
    if row:Live() then
        local showing = row:Showing()
        return "live, " .. (showing == nil and "showing unreadable" or showing and "showing an aura" or "showing nothing")
    end
    if not row.enabled then return "off: Sap or its exact timer option is off" end
    if not row.frame then return "waiting: built once the gate allows auraFrames" end
    if row.suppressed then return "suppressed: the focus is the target" end
    return "built: turns on once the gate allows protected"
end

-- The forms of data.animalForms that read on unit, by spell ID, or why none can be told.
local function formAuras(unit)
    if not Gate.Allows("auraRead") then return SKIPPED end
    local found = {}
    for _, spellID in ipairs(ns.data.animalForms) do
        local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
        if not ok then return "error: " .. tostring(aura) end
        if isSecret(aura) then return "secret" end
        if aura then found[#found + 1] = spellID end
    end
    return #found > 0 and table.concat(found, " ") or "none"
end

-- Whether the client could show a form on unit by its spell ID, with no Lua read: an AuraContainer tests a buff's
-- spell ID only on the player, his pet and his group, on a unit the player can assist, or for a spell that is never
-- secret (AuraContainerUtil.CanApplyIdentityCandidateFilters, Blizzard_AuraContainerUtil.lua:52-87). The two unit
-- answers, then each form's secrecy as an aura: 0 never secret, 1 always, 2 by context.
local function formFilter(unit)
    local secrecy = {}
    for _, spellID in ipairs(ns.data.animalForms) do
        secrecy[#secrecy + 1] = spellID .. "=" .. try(function() return C_Secrets.GetSpellAuraSecrecy(spellID) end)
    end
    return "own or group " .. try(function() return UnitIsPlayerControlledOrGroupMember(unit) end)
        .. ", can assist " .. try(function() return UnitCanAssist("player", unit, true, true) end)
        .. ", secrecy " .. table.concat(secrecy, " ")
end

-- What Sap Helper reads of a player, to learn what the client says of one in an animal form: its creature type,
-- whether you can attack it and whether it is an enemy, the form auras on it, whether the client would tell a form
-- by its spell ID there, and Sap's range check on it.
local function playerForm(unit)
    return "creature type " .. tryAll(function() return UnitCreatureType(unit) end)
        .. "; can attack " .. try(function() return UnitCanAttack("player", unit) end)
        .. "; enemy " .. try(function() return UnitIsEnemy("player", unit) end)
        .. "; form auras " .. formAuras(unit)
        .. "; client tells a form by spell ID: " .. formFilter(unit)
        .. "; Sap in range " .. try(function() return C_Spell.IsSpellInRange(ns.data.spells.sap[1], unit) end)
end

-- playerForm of every player's nameplate on screen, one entry each.
local function platePlayers()
    local parts = {}
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, player = pcall(UnitIsPlayer, unit)
        if ok and not isSecret(player) and player then parts[#parts + 1] = unit .. ": " .. playerForm(unit) end
    end
    return #parts > 0 and table.concat(parts, " | ") or "no player plate"
end

-- A real placement may fail only on the tick a plate appears. Keep that evidence even outside a battleground,
-- without requiring a command. Deduplicate across units, relayouts and reloads.
local Nameplates = ns.ui.anchors.Nameplates
EventRegistry:RegisterCallback("RogueUI.PlateFailure", function(_, line)
    if not RogueUIDB then return end
    -- The client's refusal names the plate's own frame, twice: without it, one refusal on every plate is one line.
    line = line:gsub("NamePlate%d+", "NamePlate"):gsub(":? attempted from:.*", "")
    RogueUIDB.probe = RogueUIDB.probe or {}
    local log = RogueUIDB.probe
    log.placement = log.placement or {}
    if #log.placement >= 20 then return end
    for _, old in ipairs(log.placement) do
        if old == line then return end
    end
    log.placement[#log.placement + 1] = line
end)

local function sapHelper()
    for _, feature in ipairs(ns.platform.Features()) do
        if feature.id == "combat-indicator" then return feature.db end
    end
end

-- Exercise the same placement as a mark, including lift, and report any earlier refusal on the target's plate.
local stepTest
local function plateSteps(unit)
    if not C_NamePlate.GetNamePlateForUnit(unit) then return "no plate" end
    stepTest = stepTest or CreateFrame("Frame")
    stepTest:SetSize(16, 16)
    local db = sapHelper()
    local ok, refusal = Nameplates.Attach(stepTest, unit, db and db.side or "LEFT", 2)
    stepTest:Hide()
    local first = Nameplates.RowFailure(unit) or refusal
    return (ok and "ok" or "refused") .. (first and ", first failure " .. first or "")
end

local function sapHelperOn(unit)
    local report = {}
    EventRegistry:TriggerEvent("RogueUI.ExplainSap", unit, report)
    return (report.text or "no answer") .. "; plate steps: " .. try(function() return plateSteps(unit) end)
end

local function sapChecks()
    return {
        { "Sap focus aura row could be built now", tostring(Gate.Allows("auraFrames")) .. " (gate auraFrames)" },
        { "Sap row on target", sapRow("sapTarget") },
        { "Sap row on focus", sapRow("sapFocus") },
        { "focus exists", try(function() return UnitExists("focus") end) },
        { "focus GUID", try(function() return UnitGUID("focus") end) },
        { "focus name", try(function() return UnitName("focus") end) },
        { "focus UnitAffectingCombat", try(function() return UnitAffectingCombat("focus") end) },
        { "focus is target (UnitIsUnit)", try(function() return UnitIsUnit("focus", "target") end) },
        { "target name", try(function() return UnitName("target") end) },
        { "target UnitAffectingCombat", try(function() return UnitAffectingCombat("target") end) },
        { "Sap knows target by", knownBy("target") },
        { "Sap knows focus by", knownBy("focus") },
        { "nameplates UnitAffectingCombat", onPlates(UnitAffectingCombat) },
        { "nameplates GUID", onPlates(UnitGUID) },
        { "nameplates name", onPlates(UnitName) },
        -- Sap Helper: Sap's rule as the client states it, and the creature type IDs it reads.
        { "Sap tooltip", try(function()
            local lines = {}
            for _, line in ipairs(C_TooltipInfo.GetSpellByID(ns.data.spells.sap[1]).lines) do
                if isSecret(line.leftText) then return "secret" end
                lines[#lines + 1] = line.leftText
            end
            return table.concat(lines, " / ")
        end) },
        { "creature type 7", try(function() return C_CreatureInfo.GetCreatureTypeInfo(7).name end) },
        { "target creature type", try(function() return (UnitCreatureType("target")) end) },
        { "target creature type ID", try(function() return select(2, UnitCreatureType("target")) end) },
        { "nameplates creature type ID", onPlates(function(unit) return select(2, UnitCreatureType(unit)) end) },
        { "target player form", try(function() return UnitIsPlayer("target") end) == "true" and playerForm("target")
            or "no player targeted" },
        { "nameplates player forms", platePlayers() },
        { "Sap Helper on target", sapHelperOn("target") },
    }
end

-- Saves every check under "rest" or "combat", whichever the player is in now.
local function snapshot()
    local phase = InCombatLockdown() and "combat" or "rest"
    local lines = {}
    local all = checks()
    for _, check in ipairs(restrictions()) do all[#all + 1] = check end
    for _, check in ipairs(sapChecks()) do all[#all + 1] = check end
    local ok, items = pcall(bagItems)
    if ok then
        for _, item in ipairs(items) do all[#all + 1] = item end
    else
        all[#all + 1] = { "bag scan", "error: " .. tostring(items) }
    end
    for _, debuff in ipairs(playerDebuffs()) do all[#all + 1] = debuff end
    for _, rule in ipairs(auraRules()) do all[#all + 1] = rule end
    for _, sound in ipairs(auraSounds()) do all[#all + 1] = sound end
    all[#all + 1] = { "Ghostly Strike buffs on player", ghostlyAuras() }
    for _, check in ipairs(all) do
        local line = check[1] .. ": " .. check[2]
        lines[#lines + 1] = line
    end
    RogueUIDB.probe = RogueUIDB.probe or {}
    RogueUIDB.probe[phase] = lines
    return phase, #lines
end

-- The client's own API documentation for auras and diminishing returns, so their filters and payloads are known, not guessed.
local function matches(name)
    name = name:lower()
    return name:find("aura", 1, true) or name:find("filter", 1, true) or name:find("diminish", 1, true)
end

local function describe(entry)
    local parts = {}
    for _, list in ipairs({ entry.Arguments or {}, entry.Fields or {}, entry.Returns or {} }) do
        for _, field in ipairs(list) do
            parts[#parts + 1] = tostring(field.Name) .. ":" .. tostring(field.Type)
        end
    end
    return table.concat(parts, ", ")
end

local function saveApi()
    C_AddOns.LoadAddOn("Blizzard_APIDocumentationGenerated")
    local lines = {}
    for _, system in ipairs(APIDocumentation and APIDocumentation.systems or {}) do
        local systemName = tostring(system.Namespace or system.Name)
        for _, group in ipairs({ system.Functions or {}, system.Tables or {}, system.Events or {} }) do
            for _, entry in ipairs(group) do
                if matches(systemName) or matches(tostring(entry.Name)) then
                    lines[#lines + 1] = systemName .. "." .. tostring(entry.Name) .. "(" .. describe(entry) .. ")"
                end
            end
        end
    end
    RogueUIDB.probe = RogueUIDB.probe or {}
    RogueUIDB.probe.api = lines
    return #lines
end

local function say(text)
    print("|cffffd100RogueUI probe|r " .. text)
end

-- Every value described: "secret", numbers as "n", the rest as tostring gives it.
local function shape(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[#parts + 1] = isSecret(v) and "secret" or type(v) == "number" and "n" or tostring(v)
    end
    return table.concat(parts, ", ")
end

-- Pick Pocket: each error about pockets, by the name GetGameMessageInfo gives it and its text, and the source the loot
-- window names within 2 s of a Pick Pocket beside the target's GUID at the cast; up to 10 lines in
-- RogueUIDB.probe.pickPocket. They say whether the marks hear the client as the code expects.
local picked = { at = -100, target = "none" }
local function pocket(event, first, second)
    local lines = RogueUIDB.probe and RogueUIDB.probe.pickPocket
    if not lines or #lines >= 10 then return end
    if event == "UI_ERROR_MESSAGE" then
        local name = try(function() return GetGameMessageInfo(first) end)
        local text = isSecret(second) and "secret" or tostring(second)
        if name:find("POCKET", 1, true) or text:lower():find("pocket", 1, true) then
            lines[#lines + 1] = "error " .. name .. ": " .. text
        end
    elseif GetTime() - picked.at <= 2 then
        lines[#lines + 1] = "loot after Pick Pocket: source " .. try(function() return GetLootSourceInfo(1) end)
            .. ", target at the cast " .. picked.target
    end
end

-- Events in a fight: whether UNIT_COMBAT's word (MISS, DODGE, IMMUNE, WOUND) and PLAYER_SWING's payload reach Lua
-- readable. Each distinct shape is kept once in RogueUIDB.probe.events, numbers as "n", up to 40 lines.
local heard = CreateFrame("Frame")
heard:SetScript("OnEvent", function(_, event, ...)
    if event == "UI_ERROR_MESSAGE" or event == "LOOT_READY" then return pocket(event, ...) end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spell = select(3, ...)
        if not isSecret(spell) and spell == ns.data.spells.pickPocket[1] then
            picked.at, picked.target = GetTime(), try(function() return UnitGUID("target") end)
            return
        end
        if isSecret(spell) or spell ~= GHOSTLY[1][2] then return end
        C_Timer.After(0.3, function()
            if not RogueUIDB.probe then return end
            RogueUIDB.probe.ghostly = "after Ghostly Strike" .. (InCombatLockdown() and " in combat" or "") .. ": "
                .. ghostlyAuras()
        end)
        return
    end
    local seen = RogueUIDB.probe and RogueUIDB.probe.events
    if not seen or #seen >= 40 then return end
    local line = event .. "(" .. shape(...) .. ")"
    -- A target's cast: what UnitCastingInfo or UnitChannelInfo give Lua now. The Kick cue needs isTradeskill (6th)
    -- plain and notInterruptible (8th of a cast, 7th of a channel) plain or secret.
    if event == "UNIT_SPELLCAST_START" then
        line = line .. " info(" .. shape(pcall(UnitCastingInfo, "target")) .. ")"
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        line = line .. " info(" .. shape(pcall(UnitChannelInfo, "target")) .. ")"
    end
    line = line .. (InCombatLockdown() and " in combat" or "")
    for _, known in ipairs(seen) do
        if known == line then return end
    end
    seen[#seen + 1] = line
end)

-- Diminishing Returns leans on the player's casts alone. Two other sources would add a teammate's control: the client's
-- DR event, which needs C_SpellDiminish.IsSystemSupported() (false in the open world), and a party or raid member's
-- cast, whose spell ID the docs make secret (SecretWhenUnitSpellCastRestricted). Each shape of either that reaches Lua
-- is kept once in RogueUIDB.probe.events, so a battleground tells whether they ever could.
local teamCC = CreateFrame("Frame")
teamCC:SetScript("OnEvent", function(_, event, unit, second, third)
    local seen = RogueUIDB.probe and RogueUIDB.probe.events
    if not seen or #seen >= 40 or isSecret(unit) or type(unit) ~= "string" then return end
    local kind = unit:gsub("%d+$", "")
    local line
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if kind ~= "party" and kind ~= "raid" then return end
        line = "group cast " .. kind .. " spellID " .. (isSecret(third) and "secret" or "readable")
    else
        local fields = "info secret"
        if not isSecret(second) and type(second) == "table" then
            local ok, read = pcall(function()
                return shape(second.category, second.startTime, second.duration, second.showCountdown, second.isImmune)
            end)
            fields = ok and read or "info refused"
        end
        line = event .. "(" .. kind .. ", " .. fields .. ")"
    end
    line = line .. (InCombatLockdown() and " in combat" or "")
    for _, known in ipairs(seen) do
        if known == line then return end
    end
    seen[#seen + 1] = line
end)

-- Leaving combat: after each fight, how long after the player's last blow, given or taken, and after the last NPC let
-- go of the player the client ended combat. Stealth Blockers counts 6 s from the last blow while no NPC holds the
-- player; these lines settle that. Up to 20 lines in RogueUIDB.probe.combatDrop.
local fight = {}
local function threat()
    local ok, status = pcall(UnitThreatSituation, "player")
    if not ok then return "error" end
    if isSecret(status) then return "secret" end
    return status
end
local function since(at, now)
    return at and string.format("%.2f s", now - at) or "never"
end
local fights = CreateFrame("Frame")
fights:SetScript("OnEvent", function(_, event, ...)
    local now = GetTime()
    if event == "PLAYER_REGEN_DISABLED" then
        fight = { start = now }
        return
    end
    if not fight.start then return end
    if event == "PLAYER_SWING" then
        fight.blow, fight.kind = now, "swing"
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local id = select(3, ...)
        local harmful = not isSecret(id) and C_Spell.IsSpellHarmful(id)
        if not isSecret(harmful) and harmful then fight.blow, fight.kind = now, "cast " .. id end
    elseif event == "UNIT_COMBAT" then
        local word = select(2, ...)
        if not isSecret(word) and word ~= "HEAL" and word ~= "ENERGIZE" then
            fight.blow, fight.kind = now, "hit " .. tostring(word)
        end
    elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
        local status = threat()
        if status == nil then fight.freed = fight.freed or now
        elseif type(status) == "number" then fight.freed = nil end
    elseif event == "PLAYER_REGEN_ENABLED" then
        local lines = RogueUIDB.probe and RogueUIDB.probe.combatDrop
        if lines and #lines < 20 then
            lines[#lines + 1] = string.format("fight of %.1f s: out %s after the last blow (%s), %s after the last NPC "
                .. "let go; threat at the end %s", now - fight.start, since(fight.blow, now), fight.kind or "none",
                since(fight.freed, now), tostring(threat()))
        end
        fight = {}
    end
end)

local function listen()
    RogueUIDB.probe.combatDrop = RogueUIDB.probe.combatDrop or {}
    fights:RegisterEvent("PLAYER_REGEN_DISABLED")
    fights:RegisterEvent("PLAYER_REGEN_ENABLED")
    fights:RegisterUnitEvent("UNIT_COMBAT", "player")
    fights:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    fights:RegisterUnitEvent("UNIT_THREAT_SITUATION_UPDATE", "player")
    pcall(fights.RegisterEvent, fights, "PLAYER_SWING")
    pcall(teamCC.RegisterEvent, teamCC, "UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED")
    teamCC:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    RogueUIDB.probe.events = {}
    RogueUIDB.probe.pickPocket = {}
    heard:RegisterEvent("UI_ERROR_MESSAGE")
    heard:RegisterEvent("LOOT_READY")
    heard:RegisterUnitEvent("UNIT_COMBAT", "target", "player")
    heard:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    heard:RegisterUnitEvent("UNIT_SPELLCAST_START", "target")
    heard:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
    heard:RegisterUnitEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
    local ok = pcall(heard.RegisterEvent, heard, "PLAYER_SWING")
    if not ok then RogueUIDB.probe.events[1] = "PLAYER_SWING: no such event" end
end

-- The combat snapshot waits two seconds into the next fight, so the target already carries the player's debuffs.
local armed = CreateFrame("Frame")
armed:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_DISABLED")
    C_Timer.After(2, function()
        local _, count = snapshot()
        say("in combat: " .. count .. " checks recorded. /reload saves them")
    end)
end)

-- /rui probe: one command for everything. Saves the client's API documentation and the checks out of combat
-- now, then saves the checks again on its own two seconds into the next fight. Run in combat, it saves the combat
-- checks at once. ns is sealed, so app/Slash.lua
-- reaches it through EventRegistry.
EventRegistry:RegisterCallback("RogueUI.Probe", function(_, arg)
    if arg == "on" or arg == "off" then
        RogueUIDB.probe = RogueUIDB.probe or {}
        RogueUIDB.probe.auto = arg == "on" or nil
        say(arg == "on" and "battlegrounds are recorded from the next one on. /rui probe off stops it"
            or "battlegrounds are not recorded")
        return
    end
    if arg == "clear" then
        -- The results go; the choice to record battlegrounds stays.
        RogueUIDB.probe = RogueUIDB.probe and RogueUIDB.probe.auto and { auto = true } or nil
        armed:UnregisterEvent("PLAYER_REGEN_DISABLED")
        heard:UnregisterAllEvents()
        fights:UnregisterAllEvents()
        teamCC:UnregisterAllEvents()
        say("probe results cleared")
        return
    end
    local apiCount = saveApi()
    local phase, count = snapshot()
    listen()
    -- The Sap checks go to the chat as well: in a battleground they answer the open questions without a /reload.
    for _, check in ipairs(sapChecks()) do say(check[1] .. ": " .. check[2]) end
    if phase == "combat" then
        say("in combat: " .. count .. " checks recorded. Run /rui probe again out of combat")
        return
    end
    armed:RegisterEvent("PLAYER_REGEN_DISABLED")
    say("out of combat: " .. count .. " checks and " .. apiCount .. " documentation entries recorded")
    for _, sound in ipairs(auraSounds()) do say(sound[1] .. ": " .. sound[2]) end
    say("now start a fight with any mob: the probe runs by itself 2 s into combat")
end)

-- Battleground, once /rui probe on asked for it (RogueUIDB.probe.auto): from the first enemy player plates of a match, up to 30 lines in
-- RogueUIDB.probe.battleground. They say why Sap Helper's combat mark follows the fight or not: whether the combat flag
-- and attackability read (a value, "secret" or "error: ..."), which addon drew the plate and whether its health bar is
-- found, whether Nameplates.Attach puts a frame on it, and whether UNIT_FLAGS comes when the combat flag turns. They
-- also say what the client's crossed-out Sap has to go by there: the player's creature type as the client gives it,
-- and whether auras are secret then. The flag is read again every 0.25 s, so a turn no UNIT_FLAGS reported shows as
-- such. Entering a match from outside starts the lines again; a /reload or a login inside one adds to them.
local BG_LINES, BG_PLATES, BG_READ = 30, 5, 0.25
-- tracked[token] = { combat = the flag as try describes it, flags = UNIT_FLAGS heard, turns = flag changes, at = time }
local bg = { tracked = {}, plates = 0, start = 0 }
local bgEvents = CreateFrame("Frame")

local function note(text)
    local lines = RogueUIDB.probe and RogueUIDB.probe.battleground
    if not lines or #lines >= BG_LINES then return end
    lines[#lines + 1] = string.format("%.1f s ", GetTime() - bg.start) .. text
end

local function combatOf(unit) return try(function() return UnitAffectingCombat(unit) end) end

-- Which addon drew the plate, and which health bar the anchor finds on it.
local function plateOf(unit)
    return try(function()
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if not plate then return "no plate" end
        local plater, kind = plate.unitFrame, "Blizzard plate"
        if plater and plater.healthBar then
            local shown = plater:IsShown()
            kind = "Plater plate, its frame " .. (isSecret(shown) and "secret" or shown and "shown" or "hidden")
        elseif not plate.UnitFrame then
            kind = "plate of unknown make"
        end
        local bar, found = Nameplates.HealthBar(unit), "Blizzard's health bar"
        if bar == plate then
            found = "no health bar found, the plate itself"
        elseif plater and bar == plater.healthBar then
            found = "Plater's health bar"
        end
        return kind .. ", " .. found
    end)
end

-- Whether Nameplates.Attach puts a frame on the plate, on Sap Helper's side, as it does the combat mark. The test
-- frame stays hidden.
local function attaches(unit)
    return try(function() return plateSteps(unit) end)
end

local function reread()
    for unit, plate in pairs(bg.tracked) do
        local combat = combatOf(unit)
        if combat ~= plate.combat then
            note(unit .. " combat " .. plate.combat .. " -> " .. combat .. " with no UNIT_FLAGS (" .. plate.flags
                .. " heard on this plate)")
            plate.combat, plate.turns = combat, plate.turns + 1
        end
    end
end

local function added(unit)
    if bg.plates >= BG_PLATES then return end
    local okPlayer, player = pcall(UnitIsPlayer, unit)
    if not okPlayer or isSecret(player) or not player then return end
    local attack = try(function() return UnitCanAttack("player", unit) end)
    if attack == "false" then return end
    bg.plates = bg.plates + 1
    local combat = combatOf(unit)
    bg.tracked[unit] = { combat = combat, flags = 0, turns = 0, at = GetTime() }
    local db = sapHelper()
    note(unit .. " enemy player: combat " .. combat .. ", can attack " .. attack .. ", " .. plateOf(unit)
        .. ", attach " .. attaches(unit) .. ", Sap Helper " .. (db and db.enabled and "on" or "off")
        .. ", creature type " .. tryAll(function() return UnitCreatureType(unit) end)
        .. ", auras secret " .. try(function() return C_Secrets.ShouldAurasBeSecret() end))
    bg.ticker = bg.ticker or C_Timer.NewTicker(BG_READ, reread)
end

local function removed(unit)
    local plate = bg.tracked[unit]
    if not plate then return end
    bg.tracked[unit] = nil
    note(string.format("%s gone after %.1f s: UNIT_FLAGS heard %d times, combat turned %d times", unit,
        GetTime() - plate.at, plate.flags, plate.turns))
    if not next(bg.tracked) and bg.ticker then
        bg.ticker:Cancel()
        bg.ticker = nil
    end
end

local function flagged(unit)
    local plate = bg.tracked[unit]
    if not plate then return end
    plate.flags = plate.flags + 1
    local combat = combatOf(unit)
    if combat ~= plate.combat then
        note(unit .. " combat " .. plate.combat .. " -> " .. combat .. " with UNIT_FLAGS")
        plate.combat, plate.turns = combat, plate.turns + 1
    end
end

local BG_HANDLERS = { NAME_PLATE_UNIT_ADDED = added, NAME_PLATE_UNIT_REMOVED = removed, UNIT_FLAGS = flagged }
bgEvents:SetScript("OnEvent", function(_, event, ...) BG_HANDLERS[event](...) end)

local function leaveBattleground()
    bgEvents:UnregisterAllEvents()
    if bg.ticker then bg.ticker:Cancel() end
    bg = { tracked = {}, plates = 0, start = 0 }
end

local zones = CreateFrame("Frame")
zones:RegisterEvent("PLAYER_ENTERING_WORLD")
zones:SetScript("OnEvent", function(_, _, isInitialLogin, isReloadingUi)
    leaveBattleground()
    local _, kind = IsInInstance()
    if kind ~= "pvp" or not (RogueUIDB.probe and RogueUIDB.probe.auto) then return end
    local fresh = not isInitialLogin and not isReloadingUi
    if fresh or not RogueUIDB.probe.battleground then RogueUIDB.probe.battleground = {} end
    bg.start = GetTime()
    local db = sapHelper() or {}
    note((fresh and "entered " or "after a login or /reload in ") .. try(function() return (GetInstanceInfo()) end)
        .. ": restriction PvPMatch " .. try(function()
            return C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.PvPMatch)
        end) .. ", Sap Helper " .. (db.enabled and "on" or "off") .. ", only attackable " .. tostring(db.attackableOnly)
        .. ", side " .. tostring(db.side))
    for event in pairs(BG_HANDLERS) do bgEvents:RegisterEvent(event) end
    -- Plates already on screen came before this frame listened.
    for i = 1, 40 do
        local unit = "nameplate" .. i
        local ok, exists = pcall(UnitExists, unit)
        if ok and not isSecret(exists) and exists then added(unit) end
    end
end)
