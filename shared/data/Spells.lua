-- Spell IDs by rank, Sap durations, the rogue's control lengths and the diminishing-returns rules for them.
-- Ranks come from the Forever trainer catalogue in GnomeLevelUp/Data/ForeverTraining.lua unless a line names another source.
local _, ns = ...
ns.data = ns.data or {}
local data = ns.data

local spells = {
    sliceAndDice = { 5171, 6774 },
    rupture = { 1943, 8639, 8640, 11273, 11274, 11275 },
    garrote = { 703, 8631, 8632, 8633, 11289, 11290 },
    sap = { 6770, 2070, 11297 },
    kidneyShot = { 408, 8643 },
    cheapShot = { 1833 },
    gouge = { 1776, 1777, 8629, 11285, 11286 },
    blind = { 2094 },
    -- Rank 1 is the talent; the trainer catalogue lists ranks 2 to 4 under it.
    deathMark = { 1316709, 1325756, 1325757, 1325758 },
    -- Talents, so not in the trainer catalogue: GlowingBars' rogue spell table.
    adrenalineRush = { 13750 },
    bladeFlurry = { 13877 },
    -- A talent of one rank, 14278 (SwedgeTimer/classes/rogue.lua, from wowsims/forever: spelldata.Ranked(14278)). Its
    -- own buff, 14278, is the 15% dodge for 7 s (SwedgeTimer/aura_icons.lua, "Ghostly Strike (Forever: 7 s)";
    -- LibClassicDurations, 7 s BUFF).
    ghostlyStrike = { 14278 },
    -- The other buff Ghostly Strike leaves on the player: "Next Ambush or Garrote does not require Stealth", which the
    -- next Ambush or Garrote uses up (ForeverRogueBiS/Helper.lua, GS_PERMIT, from Forever's DB2, read there from the
    -- player's HELPFUL|PLAYER auras; SwedgeTimer/aura_icons.lua, "Ghostly Strike triggered").
    ghostlyStrikePermit = { 1329326 },
    exposeArmor = { 8647, 8649, 8650, 11197, 11198 },
    -- The druid's Faerie Fire from the druid catalogue, then Faerie Fire (Feral):
    -- 16857, 17390, 17391 and 17392 are Classic IDs that no Forever source lists (unverified).
    faerieFire = { 770, 778, 9749, 9907, 16857, 17390, 17391, 17392 },
    pickLock = { 1804 },
    -- The Poisons profession, which opens its recipes (Nightlock/Core.lua:20).
    poisons = { 2842 },
    -- One rank: the trainer catalogue; RogueResources/Extras.lua, ThousandKnives/Macros.lua and SBF's GECLoot use 921 too.
    pickPocket = { 921 },
    distract = { 1725 },
    ambush = { 8676, 8724, 8725, 11267, 11268, 11269 },
    vanish = { 1856, 1857 },
    stealth = { 1784, 1785, 1786, 1787 },
    huntersMark = { 1130, 14323, 14324, 14325 },
    -- The probe saw 1329549 on the player; the catalogue lists it as rank 2 of 1329283.
    shank = { 1329283, 1329549 },
    poised = { 1328825 },
    evasion = { 5277 },
    sprint = { 2983, 8696, 11305 },
    kick = { 1766, 1767, 1768, 1769 },
    -- Rank 1 of Sinister Strike and Eviscerate is the starting spell; the catalogue names it as the family of rank 2.
    sinisterStrike = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 },
    backstab = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281 },
    eviscerate = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300 },
    -- A talent, one rank: RogueResources/Extras.lua, ThousandKnives/Macros.lua and Drpulse/Runtime/SpellCatalog.lua.
    riposte = { 14251 },
    feint = { 1966, 6768, 8637, 11303 },
    -- Talents, so not in the trainer catalogue. Hemorrhage: ThousandKnives/Energy.lua, RogueResources/Core.lua and
    -- SwedgeTimer/forever_guide.lua, one rank. Mutilate: rank 1 is the talent, which the catalogue names as the family
    -- of ranks 2 to 4.
    hemorrhage = { 16511 },
    mutilate = { 1310706, 399956, 1241582, 1241584 },
}
data.spells = spells

-- Seconds by rank. The client hides the aura timer in combat, so the Sap timer runs from the cast.
data.sapDurations = { [6770] = 25, [2070] = 35, [11297] = 45 }

-- The creature types Sap works on, by the ID UnitCreatureType returns second. On Forever Sap's text says "Only works
-- on Humanoids that are not in combat" (the client's hotfix cache, Cache/ADB/enUS/DBCache.bin, build 1.60.1); Humanoid
-- is 7 (ForeverDungeonJournal/Systems/RunLog.lua, CREATURE_TYPE_IDS).
data.sapCreatureTypes = { [7] = true }

-- The forms that turn a player into an animal, by the aura each puts on its player. A player in one is no Humanoid while
-- it lasts; the client may still name him one (inferred, not seen in game). Cat Form 768, Bear Form 5487, Dire Bear Form
-- 9634, Travel Form 783 and Aquatic Form 1066: SwedgeTimer/stance_icon.lua:182-187; Moonkin Form 24858:
-- SwedgeTimer/forever_guide.lua:227; Ghost Wolf 2645: SwedgeTimer/main.lua:2724, all on this client.
data.animalForms = { 768, 5487, 9634, 783, 1066, 24858, 2645 }

local function concat(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, id in ipairs((select(i, ...))) do out[#out + 1] = id end
    end
    return out
end

-- Categories as Drpulse/Runtime/SpellCatalog.lua assigns them. Kidney Shot has its own category on Forever.
data.drCategories = {
    stun = spells.cheapShot,
    kidneyShot = spells.kidneyShot,
    incapacitate = concat(spells.sap, spells.gouge),
    disorient = spells.blind,
}

-- Diminishing returns: the share of its full length a control gets as the first, second and third of its category on
-- one target; the fourth finds the target immune. The count starts over drReset seconds after the last control of the
-- category ends (DESIGN.md, «Диминишинг»).
data.drShares = { 1, 0.5, 0.25 }
data.drReset = 18

-- The full length of each control in seconds, by spell ID: the longest that talents and combo points allow, so a DR
-- window never closes early. Classic values: no Forever source lists them, and Drpulse assumes 6 s for any control it
-- has not seen land (Drpulse/Runtime/Tracker.lua:16). A rank past its list takes the list's last value.
local LONGEST_BY_RANK = {
    cheapShot = { 4 },
    kidneyShot = { 5, 6 }, -- 5 combo points
    gouge = { 5.5 }, -- 4 s and 1.5 s from Improved Gouge
    blind = { 10 },
}
local controlDurations = {}
for name, ranks in pairs(LONGEST_BY_RANK) do
    for rank, id in ipairs(spells[name]) do controlDurations[id] = ranks[math.min(rank, #ranks)] end
end
for id, seconds in pairs(data.sapDurations) do controlDurations[id] = seconds end
data.controlDurations = controlDurations

-- Set(list, ...) returns { [id] = true } for every ID in the given lists, the shape AuraContainer filters take.
function data.Set(...)
    local set = {}
    for _, id in ipairs(concat(...)) do set[id] = true end
    return set
end

-- Forever 1.60.1.71542 DB2: SpellShapeshiftForm.CreatureDisplayID and ChrCustomizationDisplayInfo.CreatureDisplayInfoID
-- by SpellShapeshiftFormID, plus the Horde moonkin (15375). Bear and Dire Bear share a display.
data.animalDisplays = data.Set({
    892, 8571, 140640, 140641, 140642, 140643, 140644,
    144330, 144908, 144997, 145260, 145261, 145262, 145276, 145279, 145380, 145381, -- Cat
    918, 145284, 145285, 145286, 145287, 145290, -- Travel
    2428, 148716, -- Aquatic
    2281, 2289, 140677, 140678, 140682, 140684, 144331,
    145264, 145265, 145266, 145267, 145280, 145281, 145282, 147880, 147881, 148717, -- Bear
    4613, -- Ghost Wolf
    15374, 15375, 144900, 145269, 145270, 145271, 145272, 145273, 145274, 145275, -- Moonkin
})

-- The controls damage ends at once. Sap's text on Forever: "Any damage taken will break the effect" (the client's
-- hotfix cache, Cache/ADB/enUS/DBCache.bin, build 1.60.1). Gouge deals damage itself, so its own WOUND cannot tell it
-- broke.
data.brokenByDamage = data.Set(spells.sap)
