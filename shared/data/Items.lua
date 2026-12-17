-- Poisons, weapon stones and oils and other rogue items.
local _, ns = ...
ns.data = ns.data or {}
local data = ns.data

-- spellID is the spell the item casts on use. Item, spell and enchant IDs are GlowingBars' weapon-buff table for rogues.
data.poisons = {
    { itemID = 6947, spellID = 8679, enchantID = 323, kind = "instant", rank = 1 },
    { itemID = 6949, spellID = 8686, enchantID = 324, kind = "instant", rank = 2 },
    { itemID = 6950, spellID = 8688, enchantID = 325, kind = "instant", rank = 3 },
    { itemID = 8926, spellID = 11338, enchantID = 623, kind = "instant", rank = 4 },
    { itemID = 8927, spellID = 11339, enchantID = 624, kind = "instant", rank = 5 },
    { itemID = 8928, spellID = 11340, enchantID = 625, kind = "instant", rank = 6 },
    { itemID = 2892, spellID = 2823, enchantID = 7, kind = "deadly", rank = 1 },
    { itemID = 2893, spellID = 2824, enchantID = 8, kind = "deadly", rank = 2 },
    { itemID = 8984, spellID = 11355, enchantID = 626, kind = "deadly", rank = 3 },
    { itemID = 8985, spellID = 11356, enchantID = 627, kind = "deadly", rank = 4 },
    { itemID = 20844, spellID = 25351, enchantID = 2630, kind = "deadly", rank = 5 },
    { itemID = 3775, spellID = 3408, enchantID = 22, kind = "crippling", rank = 1 },
    { itemID = 3776, spellID = 11202, enchantID = 603, kind = "crippling", rank = 2 },
    { itemID = 10918, spellID = 13219, enchantID = 703, kind = "wound", rank = 1 },
    { itemID = 10920, spellID = 13225, enchantID = 704, kind = "wound", rank = 2 },
    { itemID = 10921, spellID = 13226, enchantID = 705, kind = "wound", rank = 3 },
    { itemID = 10922, spellID = 13227, enchantID = 706, kind = "wound", rank = 4 },
    { itemID = 5237, spellID = 5761, enchantID = 23, kind = "mindNumbing", rank = 1 },
    { itemID = 6951, spellID = 8693, enchantID = 35, kind = "mindNumbing", rank = 2 },
    { itemID = 9186, spellID = 11399, enchantID = 643, kind = "mindNumbing", rank = 3 },
    -- Seasonal recipes and BuffItems in SkillUpForever/Data/Recipes.lua. Offered only if actually carried.
    { itemID = 217345, spellID = 439462, kind = "sebacious", rank = 1 },
    { itemID = 217346, spellID = 439464, kind = "numbing", rank = 1 },
    { itemID = 217347, spellID = 439465, kind = "atrophic", rank = 1 },
    { itemID = 226374, spellID = 458821, kind = "occult", rank = 1 },
    { itemID = 234444, spellID = 1214171, kind = "occult", rank = 2 },
}

-- SkillUpForever/Data/Recipes.lua outputs, weakest first. Additional IDs from QuestieDB_Forever.toc
-- X-Item-<id>-S names: 287978-80 (alternate items), 23122-23 (Scourge). Special buffs are manual only.
data.stones = {
    { itemID = 287978, kind = "sharpening" }, -- Rough
    { itemID = 2862, kind = "sharpening" },
    { itemID = 2863, kind = "sharpening" },
    { itemID = 2871, kind = "sharpening" },
    { itemID = 7964, kind = "sharpening" },
    { itemID = 12404, kind = "sharpening" },
    { itemID = 287980, kind = "sharpening" }, -- Elemental
    { itemID = 18262, kind = "sharpening" },
    { itemID = 3239, kind = "weight" },
    { itemID = 3240, kind = "weight" },
    { itemID = 3241, kind = "weight" },
    { itemID = 7965, kind = "weight" },
    { itemID = 12643, kind = "weight" },
    { itemID = 23122, kind = "sharpening", manual = true }, -- Consecrated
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
