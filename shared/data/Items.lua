-- Poisons, weapon stones and other rogue items.
local _, ns = ...
ns.data = ns.data or {}
local data = ns.data

-- spellID is the spell the item casts on use. Item and spell pairs are GlowingBars' weapon-buff table for rogues.
data.poisons = {
    { itemID = 6947, spellID = 8679, kind = "instant", rank = 1 },
    { itemID = 6949, spellID = 8686, kind = "instant", rank = 2 },
    { itemID = 6950, spellID = 8688, kind = "instant", rank = 3 },
    { itemID = 8926, spellID = 11338, kind = "instant", rank = 4 },
    { itemID = 8927, spellID = 11339, kind = "instant", rank = 5 },
    { itemID = 8928, spellID = 11340, kind = "instant", rank = 6 },
    { itemID = 2892, spellID = 2823, kind = "deadly", rank = 1 },
    { itemID = 2893, spellID = 2824, kind = "deadly", rank = 2 },
    { itemID = 8984, spellID = 11355, kind = "deadly", rank = 3 },
    { itemID = 8985, spellID = 11356, kind = "deadly", rank = 4 },
    { itemID = 20844, spellID = 25351, kind = "deadly", rank = 5 },
    { itemID = 3775, spellID = 3408, kind = "crippling", rank = 1 },
    { itemID = 3776, spellID = 11202, kind = "crippling", rank = 2 },
    { itemID = 10918, spellID = 13219, kind = "wound", rank = 1 },
    { itemID = 10920, spellID = 13225, kind = "wound", rank = 2 },
    { itemID = 10921, spellID = 13226, kind = "wound", rank = 3 },
    { itemID = 10922, spellID = 13227, kind = "wound", rank = 4 },
    { itemID = 5237, spellID = 5761, kind = "mindNumbing", rank = 1 },
    { itemID = 6951, spellID = 8693, kind = "mindNumbing", rank = 2 },
    { itemID = 9186, spellID = 11399, kind = "mindNumbing", rank = 3 },
}

-- The blacksmithing recipe outputs in SkillUpForever/Data/Recipes.lua, weakest first.
data.stones = {
    { itemID = 2862, kind = "sharpening" },
    { itemID = 2863, kind = "sharpening" },
    { itemID = 2871, kind = "sharpening" },
    { itemID = 7964, kind = "sharpening" },
    { itemID = 12404, kind = "sharpening" },
    { itemID = 18262, kind = "sharpening" },
    { itemID = 3239, kind = "weight" },
    { itemID = 3240, kind = "weight" },
    { itemID = 3241, kind = "weight" },
    { itemID = 7965, kind = "weight" },
    { itemID = 12643, kind = "weight" },
}

-- Found in the player's bags by /rui probe.
data.items = { thistleTea = 7676, flashPowder = 5140 }
