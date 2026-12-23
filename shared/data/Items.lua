-- Poisons, stones, oils and other rogue items.
local _, ns = ...
ns.data = ns.data or {}
local data = ns.data

-- spellID is the spell the item casts on use, enchantID the coat it leaves on the weapon. Classic ranks and enchant
-- IDs come from GlowingBars' rogue table. Nightlock (Core.lua:396-402) and RoguePoisons (RoguePoisons.lua:33-38) agree,
-- except on Mind-numbing's ranks.
-- rank orders a family: a family's button uses the highest rank you carry.
-- recipe is the Poisons recipe (skill line 40) that brews one, reagents its { itemID, count } per brew. Both come from
-- SkillUpForever/Data/Recipes.lua, generated from the 1.60.1.71427 client's SpellReagents; Nightlock (Core.lua:405-411)
-- names the same recipe for every classic rank. The reagents: 3371 Empty Vial, 3372 Leaded Vial, 8925 Crystal Vial,
-- 2928 Dust of Decay, 2930 Essence of Pain, 5173 Deathweed, 8923 Essence of Agony, 8924 Dust of Deterioration.
data.poisons = {
    { itemID = 6947, spellID = 8679, enchantID = 323, kind = "instant", rank = 1, recipe = 8681,
        reagents = { { 2928, 1 }, { 3371, 1 } } },
    { itemID = 6949, spellID = 8686, enchantID = 324, kind = "instant", rank = 2, recipe = 8687,
        reagents = { { 2928, 3 }, { 3372, 1 } } },
    { itemID = 6950, spellID = 8688, enchantID = 325, kind = "instant", rank = 3, recipe = 8691,
        reagents = { { 8924, 1 }, { 3372, 1 } } },
    { itemID = 8926, spellID = 11338, enchantID = 623, kind = "instant", rank = 4, recipe = 11341,
        reagents = { { 8924, 2 }, { 8925, 1 } } },
    { itemID = 8927, spellID = 11339, enchantID = 624, kind = "instant", rank = 5, recipe = 11342,
        reagents = { { 8924, 3 }, { 8925, 1 } } },
    { itemID = 8928, spellID = 11340, enchantID = 625, kind = "instant", rank = 6, recipe = 11343,
        reagents = { { 8924, 4 }, { 8925, 1 } } },
    { itemID = 2892, spellID = 2823, enchantID = 7, kind = "deadly", rank = 1, recipe = 2835,
        reagents = { { 3372, 1 }, { 5173, 1 } } },
    { itemID = 2893, spellID = 2824, enchantID = 8, kind = "deadly", rank = 2, recipe = 2837,
        reagents = { { 3372, 1 }, { 5173, 2 } } },
    { itemID = 8984, spellID = 11355, enchantID = 626, kind = "deadly", rank = 3, recipe = 11357,
        reagents = { { 5173, 3 }, { 8925, 1 } } },
    { itemID = 8985, spellID = 11356, enchantID = 627, kind = "deadly", rank = 4, recipe = 11358,
        reagents = { { 5173, 5 }, { 8925, 1 } } },
    { itemID = 20844, spellID = 25351, enchantID = 2630, kind = "deadly", rank = 5, recipe = 25347,
        reagents = { { 5173, 7 }, { 8925, 1 } } },
    { itemID = 3775, spellID = 3408, enchantID = 22, kind = "crippling", rank = 1, recipe = 3420,
        reagents = { { 2930, 1 }, { 3371, 1 } } },
    { itemID = 3776, spellID = 11202, enchantID = 603, kind = "crippling", rank = 2, recipe = 3421,
        reagents = { { 8923, 3 }, { 8925, 1 } } },
    { itemID = 10918, spellID = 13219, enchantID = 703, kind = "wound", rank = 1, recipe = 13220,
        reagents = { { 2930, 1 }, { 3372, 1 }, { 5173, 1 } } },
    { itemID = 10920, spellID = 13225, enchantID = 704, kind = "wound", rank = 2, recipe = 13228,
        reagents = { { 2930, 1 }, { 3372, 1 }, { 5173, 2 } } },
    { itemID = 10921, spellID = 13226, enchantID = 705, kind = "wound", rank = 3, recipe = 13229,
        reagents = { { 5173, 2 }, { 8923, 1 }, { 8925, 1 } } },
    { itemID = 10922, spellID = 13227, enchantID = 706, kind = "wound", rank = 4, recipe = 13230,
        reagents = { { 5173, 2 }, { 8923, 2 }, { 8925, 1 } } },
    -- Rank 1 leaves 35 and rank 2 leaves 23: Nightlock Core.lua:400 and spell 5761's effect on wotlkdb.com.
    -- GlowingBars lists the two in the other order.
    { itemID = 5237, spellID = 5761, enchantID = 35, kind = "mindNumbing", rank = 1, recipe = 5763,
        reagents = { { 2928, 1 }, { 2930, 1 }, { 3371, 1 } } },
    { itemID = 6951, spellID = 8693, enchantID = 23, kind = "mindNumbing", rank = 2, recipe = 8694,
        reagents = { { 2928, 4 }, { 2930, 4 }, { 3372, 1 } } },
    { itemID = 9186, spellID = 11399, enchantID = 643, kind = "mindNumbing", rank = 3, recipe = 11400,
        reagents = { { 8923, 2 }, { 8924, 2 }, { 8925, 1 } } },
    -- Seasonal recipes and BuffItems in SkillUpForever/Data/Recipes.lua. Offered only if actually carried.
    { itemID = 217345, spellID = 439462, kind = "sebacious", rank = 1, recipe = 439500,
        reagents = { { 8923, 4 }, { 8925, 1 } } },
    { itemID = 217346, spellID = 439464, kind = "numbing", rank = 1, recipe = 439505,
        reagents = { { 8923, 1 }, { 8924, 3 }, { 8925, 1 } } },
    { itemID = 217347, spellID = 439465, kind = "atrophic", rank = 1, recipe = 439503,
        reagents = { { 8924, 7 }, { 8925, 1 } } },
    { itemID = 226374, spellID = 458821, kind = "occult", rank = 1, recipe = 458822,
        reagents = { { 5173, 5 }, { 8923, 5 }, { 8925, 1 } } },
    { itemID = 234444, spellID = 1214171, kind = "occult", rank = 2, recipe = 1214168,
        reagents = { { 5173, 7 }, { 8925, 1 } } },
}

-- SkillUpForever/Data/Recipes.lua outputs, weakest first. Additional IDs from QuestieDB_Forever.toc X-Item-<id>-S
-- names: 287978 and 287980 (Forever's own copies, with the same names), 23122-23 (Scourge). Special buffs are manual
-- only.
-- kind is the weapons a stone fits: "sharpening" for blades, "weight" for blunt ones, "any" for both; Nightlock
-- (Core.lua:440-465) and RoguePoisons (RoguePoisons.lua:52-53) agree. rank is the order "best" picks in, highest first:
-- the damage stones by damage, Elemental (+2% critical strike) only when you carry no damage stone that fits, as
-- Nightlock does (Core.lua:587-594). The player can still pick it. enchantID is the coat a stone leaves: Nightlock and
-- RoguePoisons (RoguePoisons.lua:52, 159) agree, and wotlkdb.com shows the same for the sharpening stones' spells.
-- Forever's copies leave a coat no source names.
data.stones = {
    { itemID = 2862, kind = "sharpening", rank = 1, enchantID = 40 }, -- Rough
    { itemID = 287978, kind = "sharpening", rank = 1 }, -- Rough
    { itemID = 2863, kind = "sharpening", rank = 2, enchantID = 13 },
    { itemID = 2871, kind = "sharpening", rank = 3, enchantID = 14 },
    { itemID = 7964, kind = "sharpening", rank = 4, enchantID = 483 },
    { itemID = 12404, kind = "sharpening", rank = 5, enchantID = 1643 }, -- Dense
    { itemID = 3239, kind = "weight", rank = 1, enchantID = 19 },
    { itemID = 3240, kind = "weight", rank = 2, enchantID = 20 },
    { itemID = 3241, kind = "weight", rank = 3, enchantID = 21 },
    { itemID = 7965, kind = "weight", rank = 4, enchantID = 484 },
    { itemID = 12643, kind = "weight", rank = 5, enchantID = 1703 },
    { itemID = 18262, kind = "any", rank = 0, enchantID = 2506 }, -- Elemental
    { itemID = 287980, kind = "any", rank = 0 }, -- Elemental
    { itemID = 23122, kind = "any", manual = true, enchantID = 2684 }, -- Consecrated
    { itemID = 211845, kind = "sharpening", manual = true }, -- Blackfathom
}

data.oils = {
    { itemID = 20744, kind = "wizard" }, -- Minor
    { itemID = 287979, kind = "wizard" }, -- Lesser
    { itemID = 20746, kind = "wizard" }, -- Lesser
    { itemID = 20750, kind = "wizard" },
    { itemID = 20749, kind = "wizard" }, -- Brilliant
    { itemID = 20745, kind = "mana" }, -- Minor
    { itemID = 20747, kind = "mana" }, -- Lesser
    { itemID = 20748, kind = "mana" }, -- Brilliant
    { itemID = 3824, kind = "shadow" },
    { itemID = 3829, kind = "frost" },
    { itemID = 23123, kind = "wizard", manual = true }, -- Blessed
    { itemID = 211848, kind = "mana", manual = true }, -- Blackfathom
}

-- Found in the player's bags by /rui probe.
data.items = { thistleTea = 7676, flashPowder = 5140 }

-- Boxes Pick Lock opens: itemID, the Lockpicking skill each needs, its English name and kind: "lockbox" and "junkbox"
-- for the types the deletion queue offers, "fishing" for fishing chests, "special" for one-offs. Lockpick.lua names
-- the deletion toggles in this order. Skills: LazyLockBoxes/LazyLockBoxes.lua:83-113 (from nexus-devs/wow-classic-items)
-- and GoldGuideRogue/Data.lua (built from the Forever 1.60.1.71091 client) agree on every one. Every itemID is an
-- X-Item name in QuestieDB/QuestieDB_Forever.toc; the lockbox and junkbox types are in Gargul/Data/Constants.lua, and
-- QuestieDB/support/Forever/DropTables/classicItemDrops.lua lists Heavy Junkbox on BRD mobs. Left out: Lucius's Lockbox
-- 7869 (no Forever name), Season of Discovery's 208838 and 227937 (GoldGuideRogue marks them unconfirmed on Forever),
-- and the TBC and Wrath boxes LazyLockBoxes lists (29569 and later).
data.lockboxes = {
    { itemID = 16885, skill = 250, name = "Heavy Junkbox", kind = "junkbox" },
    { itemID = 16884, skill = 175, name = "Sturdy Junkbox", kind = "junkbox" },
    { itemID = 16883, skill = 70, name = "Worn Junkbox", kind = "junkbox" },
    { itemID = 16882, skill = 1, name = "Battered Junkbox", kind = "junkbox" },
    { itemID = 5760, skill = 225, name = "Eternium Lockbox", kind = "lockbox" },
    { itemID = 5759, skill = 225, name = "Thorium Lockbox", kind = "lockbox" },
    { itemID = 5758, skill = 225, name = "Mithril Lockbox", kind = "lockbox" },
    { itemID = 4638, skill = 225, name = "Reinforced Steel Lockbox", kind = "lockbox" },
    { itemID = 4637, skill = 175, name = "Steel Lockbox", kind = "lockbox" },
    { itemID = 4636, skill = 125, name = "Strong Iron Lockbox", kind = "lockbox" },
    { itemID = 4634, skill = 70, name = "Iron Lockbox", kind = "lockbox" },
    { itemID = 4633, skill = 25, name = "Heavy Bronze Lockbox", kind = "lockbox" },
    { itemID = 4632, skill = 1, name = "Ornate Bronze Lockbox", kind = "lockbox" },
    { itemID = 6354, skill = 1, name = "Small Locked Chest", kind = "fishing" },
    { itemID = 6355, skill = 70, name = "Sturdy Locked Chest", kind = "fishing" },
    { itemID = 13875, skill = 175, name = "Ironbound Locked Chest", kind = "fishing" },
    { itemID = 13918, skill = 250, name = "Reinforced Locked Chest", kind = "fishing" },
    { itemID = 6712, skill = 1, name = "Practice Lock", kind = "special" },
    { itemID = 7209, skill = 1, name = "Tazan's Satchel", kind = "special" },
    { itemID = 12033, skill = 275, name = "Thaurissan Family Jewels", kind = "special" },
}

-- Where to raise Lockpicking: footlockers and chests in the world, by the skill range each is worth picking at (from
-- inclusive, to exclusive). mapID, x and y are a point in the area on the zone's map (uiMapID, 0 to 1). faction, when
-- set, is the side the spot suits: its town and quest are that side's. Ranges are guide advice, not the client's skill
-- colors. Gathered from GoldGuideRogue/Routes.lua (WoW-Professions guide and Forever object reports) and
-- LockpickAtlas/Locations.lua (community routes, QuestieDB Forever objects 178244, 178246 and 179486-179498); where the
-- two differ the range is GoldGuideRogue's, and the Wetlands camps are LockpickAtlas's alone.
data.lockpickSpots = {
    { place = "Alther's Mill", zone = "Redridge Mountains", boxes = "Practice Lockboxes", from = 1, to = 100,
        mapID = 1433, x = 0.468, y = 0.451, faction = "Alliance" },
    { place = "the Ratchet pirate ship", zone = "The Barrens", boxes = "Buccaneer's Strongboxes", from = 1, to = 100,
        mapID = 1413, x = 0.651, y = 0.454, faction = "Horde" },
    { place = "Lake Everstill", zone = "Redridge Mountains", boxes = "Waterlogged Footlockers", from = 70, to = 150,
        mapID = 1433, x = 0.397, y = 0.588, faction = "Alliance" },
    { place = "the west shore camps", zone = "Wetlands", boxes = "Battered Footlockers", from = 70, to = 150,
        mapID = 1437, x = 0.143, y = 0.328, faction = "Alliance" },
    { place = "Zoram Strand", zone = "Ashenvale", boxes = "Waterlogged Footlockers", from = 70, to = 150,
        mapID = 1440, x = 0.146, y = 0.167, faction = "Horde" },
    { place = "Windshear Crag", zone = "Stonetalon Mountains", boxes = "Battered Footlockers", from = 70, to = 150,
        mapID = 1442, x = 0.645, y = 0.491, faction = "Horde" },
    { place = "Durnholde Keep", zone = "Hillsbrad Foothills", boxes = "Battered Footlockers", from = 110, to = 175,
        mapID = 1424, x = 0.790, y = 0.420 },
    { place = "Angor Fortress, upstairs", zone = "Badlands", boxes = "Battered Footlockers", from = 150, to = 175,
        mapID = 1418, x = 0.420, y = 0.280 },
    { place = "Sar'theris Strand", zone = "Desolace", boxes = "Waterlogged and Mossy Footlockers", from = 150,
        to = 200, mapID = 1443, x = 0.360, y = 0.210 },
    { place = "Angor Fortress, downstairs", zone = "Badlands", boxes = "Dented Footlockers", from = 175, to = 225,
        mapID = 1418, x = 0.420, y = 0.280 },
    { place = "the Pool of Tears", zone = "Swamp of Sorrows", boxes = "Mossy Footlockers", from = 175, to = 225,
        mapID = 1435, x = 0.700, y = 0.540 },
    { place = "the Slag Pit tunnels", zone = "Searing Gorge", boxes = "Dented Footlockers", from = 200, to = 225,
        mapID = 1427, x = 0.420, y = 0.350 },
    { place = "the Slag Pit barracks", zone = "Searing Gorge", boxes = "Dented Footlockers", from = 225, to = 300,
        mapID = 1427, x = 0.420, y = 0.350 },
    { place = "Lost Rigger Cove", zone = "Tanaris", boxes = "Dented Footlockers", from = 225, to = 300,
        mapID = 1446, x = 0.720, y = 0.460 },
    { place = "the Bay of Storms", zone = "Azshara", boxes = "Mossy Footlockers", from = 225, to = 275,
        mapID = 1447, x = 0.650, y = 0.480 },
    { place = "Tyr's Hand", zone = "Eastern Plaguelands", boxes = "Scarlet Footlockers", from = 250, to = 300,
        mapID = 1423, x = 0.728, y = 0.697 },
}

-- Blind's reagent, which a Poisons recipe brews three at a time from one Fadeleaf (3818): recipe 6510 in
-- SkillUpForever/Data/Recipes.lua:309. The same shape as a poison's row.
data.blindingPowder = { itemID = 5530, recipe = 6510, makes = 3, reagents = { { 3818, 1 } } }

-- Items of known reach in yards, nearest first: the client tells whether a unit stands within an item's reach, carried
-- or not, so they measure how far an enemy stands. The lists LibRangeCheck-3.0 keeps for Era and Forever (HarmItems),
-- two items a step where it has two, in case the client does not know one.
-- No item on this client reaches 6 or 7 yards; Linken's Boomerang reaches from 8 to 30 (ItemEffect and SpellRange tables,
-- build 1.60.1.71542), so it tells the 5 to 8 yards.
data.fromEightItem = 11905
data.rangeItems = {
    { yards = 5, items = { 8149, 15826 } }, -- Voodoo Charm, Curative Animal Salve
    { yards = 10, items = { 17626, 17689 } }, -- Frostwolf Muzzle, Stormpike Training Collar
    { yards = 15, items = { 4559 } }, -- CHU's QUEST ITEM
    { yards = 20, items = { 1191, 13892 } }, -- Bag of Marbles, Kodo Kombobulator
    { yards = 25, items = { 13289 } }, -- Egan's Blaster
    { yards = 30, items = { 835, 4941 } }, -- Large Rope Net, Really Sticky Glue
    { yards = 35, items = { 18904, 1399 } }, -- Zorbin's Ultra-Shrinker, Magic Candle
    { yards = 40, items = { 4945, 8348 } }, -- Faintly Glowing Skull, Helm of Fire
}
