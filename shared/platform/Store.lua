-- UltimateRogueUIDB: its defaults, its version and migrations, and the table each feature keeps its settings in.
local _, ns = ...
ns.platform = ns.platform or {}

local Store = {}
ns.platform.Store = Store

-- The version this Store brings UltimateRogueUIDB to, and the step to each version from the one before it.
local LATEST = 20
-- A feature's saved settings in db, or nil.
local function featureIn(db, id)
    local features = type(db.features) == "table" and db.features
    local saved = features and features[id]
    return type(saved) == "table" and saved or nil
end
local MIGRATIONS = {
    -- 2: the timer list's row height replaces the trackers' old icon size option: icons of 20 to 64 pixels, 32 by
    -- default, saved as features.trackers.size. The height keeps the share of its default, 22 for the icons' 32, and
    -- the list rounds it to its step.
    [2] = function(db)
        local trackers = featureIn(db, "trackers")
        local size = trackers and trackers.size
        if type(size) ~= "number" then return end
        db.rowHeights = db.rowHeights or {}
        db.rowHeights.timers = db.rowHeights.timers or size * 22 / 32
        trackers.size = nil
    end,
    -- 3: moved the crowd control icon from the portrait to the body. Version 5 drops the place it set, so nothing is
    -- left to do.
    [3] = function() end,
    -- 4: every timer rings a sound of its own, or the timer list's while its own is nil. The trackers' two shared
    -- sounds go: "sound", the buffs', becomes the list's sound; "targetSound", the bleeds', becomes Rupture's and
    -- Garrote's own where it differed. Expose Armor rang nothing and stays silent. Sap's sound stays its own where it
    -- differs from the list's, and follows the list where it was the same.
    [4] = function(db)
        local trackers, sap = featureIn(db, "trackers"), featureIn(db, "sap")
        local shared = "alarm3"
        if trackers then
            if trackers.sound ~= nil then
                shared = trackers.sound
                db.listSounds = db.listSounds or {}
                db.listSounds.timers = shared
            end
            local bleeds = trackers.targetSound
            if bleeds ~= nil and bleeds ~= shared then
                for _, id in ipairs({ "rupture", "garrote" }) do
                    if trackers[id .. "Sound"] == nil then trackers[id .. "Sound"] = bleeds end
                end
            end
            if trackers.exposeArmorSound == nil then trackers.exposeArmorSound = false end
            trackers.sound, trackers.targetSound = nil, nil
        end
        if sap and sap.sound == shared then sap.sound = nil end
    end,
    -- 5: the crowd control icon's one place, "place" = "plate", "portrait" or "screen", becomes two toggles that may
    -- both be on, "body" and "portrait", and the fixed place on the screen goes. Every old place ends with both on,
    -- their defaults: the body is where the player looks, and the portrait icon shows only with a target frame. The
    -- offset stays the body's.
    [5] = function(db)
        local cc = featureIn(db, "cc-portrait")
        if not cc then return end
        cc.place, cc.layout = nil, nil
        cc.body, cc.portrait = true, true
    end,
    -- 6: diminishing returns now track only players in battlegrounds.
    [6] = function(db)
        local dr = featureIn(db, "dr")
        if dr then dr.npcs = nil end
    end,
    -- 7: the old energy width now sizes all three resources. Adopt the compact default for the old default only.
    [7] = function(db)
        local resources = featureIn(db, "resources")
        if not resources then return end
        if resources.width == 180 then resources.width = nil end
        -- Leave room for the timer mover under the new health bar. Preserve dragged positions.
        local point = resources.layout and resources.layout.point
        if type(point) == "table" and point[1] == "CENTER" and point[2] == "UIParent" and point[3] == "CENTER"
            and point[4] == 0 and point[5] == -88 then
            resources.layout.point = nil
        end
    end,
    -- 8: trade is silent. Never reuse a trade preference for destructive actions.
    [8] = function(db)
        local lockpick = featureIn(db, "lockpick")
        if lockpick then lockpick.tradeSound = nil end
    end,
    -- 9: Sap Helper's combat mark is always the crossed-out Sap, so the choice of crossed swords goes; crowd control
    -- shows only on the enemy's body, so the portrait toggle goes.
    [9] = function(db)
        local helper, cc = featureIn(db, "combat-indicator"), featureIn(db, "cc-portrait")
        if helper then helper.mark = nil end
        if cc then cc.portrait = nil end
    end,
    -- 10: the Stealth frame shows only what is in the way, so its toggles for the Stealth and Vanish icons and for the
    -- mark's warning go. The two sounds stay.
    [10] = function(db)
        local stealth = featureIn(db, "stealth-guard")
        if stealth then stealth.showStealth, stealth.showVanish, stealth.warnReveal = nil, nil, nil end
    end,
    -- 11: one column under the character, on one mover, and one scale for every frame on the screen. The resources'
    -- width becomes the column's. The first size the player changed from its default becomes the scale, as its share
    -- of that default: the timer rows' height, then Death Mark's size, then the weapon buttons'. The places of the
    -- frames now in the column go: the resources', the timer list's, Death Mark's, the weapons' and Stealth's, with
    -- the old places nothing read any more.
    [11] = function(db)
        local resources, trackers = featureIn(db, "resources"), featureIn(db, "trackers")
        local weapons, stealth, sap = featureIn(db, "weapons"), featureIn(db, "stealth-guard"), featureIn(db, "sap")
        local rows = type(db.rowHeights) == "table" and db.rowHeights.timers
        local sizes = {
            { rows, 22 },
            { trackers and trackers.deathMarkSize, 56 },
            { weapons and weapons.size, 36 },
        }
        for _, size in ipairs(sizes) do
            if type(size[1]) == "number" and size[1] ~= size[2] then
                db.scale = size[1] / size[2]
                break
            end
        end
        if resources then
            if type(resources.width) == "number" then db.columnWidth = resources.width end
            resources.width, resources.layout = nil, nil
        end
        if trackers then
            trackers.deathMarkSize, trackers.markLayout, trackers.deathMarkLayout, trackers.layout = nil, nil, nil, nil
        end
        if weapons then weapons.size, weapons.layout = nil, nil end
        if stealth then stealth.layout = nil end
        if sap then sap.layout = nil end
        db.rowHeights, db.lists = nil, nil
    end,
    -- 12: with the portrait gone, crowd control shows only on bodies, so the body toggle did what "Enabled" does.
    -- A player who turned the body off had nothing on screen: the feature turns off instead.
    [12] = function(db)
        local cc = featureIn(db, "cc-portrait")
        if not cc then return end
        if cc.body == false then cc.enabled = false end
        cc.body = nil
    end,
    -- 13: a hand's poison choice is a family, whose button uses the best rank you carry. A saved poison item becomes
    -- its family. A stone saved in a poison field, from the time one menu held both, moves to the stone fields.
    [13] = function(db)
        local weapons = featureIn(db, "weapons")
        if not weapons then return end
        local family, stone = {}, {}
        for _, poison in ipairs(ns.data.poisons) do family[poison.itemID] = poison.kind end
        for _, item in ipairs(ns.data.stones) do stone[item.itemID] = true end
        for _, fields in ipairs({ { "choice", "buffChoice" }, { "applied", "buffApplied" } }) do
            local poisons = weapons[fields[1]]
            if type(poisons) == "table" then
                for hand, item in pairs(poisons) do
                    if stone[item] then
                        -- A stone picked later in the stone field is newer than the one left here: it stays.
                        local stones = type(weapons[fields[2]]) == "table" and weapons[fields[2]] or {}
                        weapons[fields[2]] = stones
                        if stones[hand] == nil then stones[hand] = item end
                        poisons[hand] = nil
                    elseif fields[1] == "choice" and family[item] then
                        poisons[hand] = family[item]
                    end
                end
            end
        end
    end,
    -- 14: the health bar shows its number by default. "Show health percent" was off by default, so a saved false is
    -- the old default, not a choice: it turns on once.
    [14] = function(db)
        local resources = featureIn(db, "resources")
        if resources and resources.healthText == false then resources.healthText = true end
    end,
    -- 15: the column's one width becomes two options, the resources' width and the timers', each the saved width.
    -- The health bar is as tall as the energy by default, 16: a saved 14 is the old default and grows.
    [15] = function(db)
        local width = db.columnWidth
        db.columnWidth = nil
        local resources = featureIn(db, "resources")
        if resources and resources.healthHeight == 14 then resources.healthHeight = 16 end
        if type(width) ~= "number" then return end
        db.features = type(db.features) == "table" and db.features or {}
        for _, id in ipairs({ "resources", "trackers" }) do
            local saved = featureIn(db, id) or {}
            saved.width = width
            db.features[id] = saved
        end
    end,
    -- 16: the column's default place moves down from -56 to -104, under the character's feet. A saved point at the old
    -- default is the default, not a place the player dragged it to: it moves too.
    [16] = function(db)
        local point = type(db.column) == "table" and db.column.point
        if type(point) == "table" and point[1] == "TOP" and point[2] == "UIParent" and point[3] == "CENTER"
            and point[4] == 0 and point[5] == -56 then
            point[5] = -104
        end
    end,
    -- 17: the combo points stand in two places at once: "Combo points" keeps the places under the character, and
    -- "Combo points on target nameplate" (comboPlate, "none" by default) the places on the plate. Points saved above or
    -- below the plate keep that place on the plate and leave the character's.
    [17] = function(db)
        local resources = featureIn(db, "resources")
        local place = resources and ({ ["plate-top"] = "above", ["plate-bottom"] = "below" })[resources.combo]
        if not place then return end
        resources.combo, resources.comboPlate = "hidden", place
    end,
    -- 18: Diminishing Returns shows on every enemy's nameplate by default, where Drpulse shows it too. The old default,
    -- the target's row on the screen, moves there; a row kept on the target's plate stays.
    [18] = function(db)
        local dr = featureIn(db, "dr")
        if dr and dr.anchor == "screen" then dr.anchor = "plates" end
    end,
    -- 19: Restock is off until the player turns it on. It shipped on by default an hour before, so a saved true is the
    -- old default filled in, not a choice: it turns off once. The counts stay.
    [19] = function(db)
        local restock = featureIn(db, "restock")
        if restock then restock.enabled = false end
    end,
    -- 20: the combo points on their own stand 96 pixels left of the bars by default, not 48: the bigger cues take that
    -- room. A place saved at the old default moves too.
    [20] = function(db)
        local resources = featureIn(db, "resources")
        local point = resources and type(resources.comboLayout) == "table" and resources.comboLayout.point
        if type(point) == "table" and point[1] == "CENTER" and point[2] == "UIParent" and point[3] == "CENTER"
            and point[4] == -208 and point[5] == -88 then
            point[4] = -256
        end
    end,
}

-- animations: theme name -> false for a theme whose animations the player turned off; every other theme animates.
local DEFAULTS = {
    version = LATEST,
    theme = "blizzard",
    locked = true,
    features = {},
    -- Where the column under the character sits on the screen, as a feature's db.layout: its top edge's centre, so
    -- it grows down. -104, on the 8-point drag grid, puts the resources under the character's feet; it was -56.
    -- column.free, absent by default, holds each part's own layout once the player dragged one: slot -> { point }.
    -- Only the screen anchor and the column anchor write them.
    column = { point = { "TOP", "UIParent", "CENTER", 0, -104 } },
    -- The scale of every frame on the screen. Only the screen anchor writes it.
    scale = 1,
    -- The column's opacity out of combat, in percent, and whether it is unseen in a vehicle, on a flight path and in a
    -- pet battle. Only the column anchor writes them.
    fade = 100,
    hideAway = true,
    -- The sound each shared list's timers ring when they end, by list name: a preset id, or false for none. A timer
    -- whose own sound is "same as all timers" rings it. Only TimerList writes it; a list missing here rings its default.
    listSounds = {},
    animations = {},
    -- The button on the minimap's edge: whether it shows, and its angle in degrees, counterclockwise from the right.
    -- Only ui.anchors.MinimapButton writes them.
    minimap = { shown = true, angle = 205 },
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- Every saved table that fill reached, with the defaults table it was filled from: a feature's db.layout -> the
-- layout in the feature's defaults. Weak, so a table the player's settings dropped goes with them.
local origins = setmetatable({}, { __mode = "k" })

-- A list, such as SetPoint arguments, is one value: filling it by index would mix a saved point with the default.
-- So is every value under a key in whole, such as a feature's option: an offset { x, y } is set whole, so it is kept
-- as saved or copied whole from the defaults, never filled key by key. Any other table is filled key by key.
local function fill(target, defaults, whole)
    origins[target] = defaults
    for k, v in pairs(defaults) do
        local nested = type(v) == "table" and #v == 0 and not (whole and whole[k])
        if target[k] == nil then
            target[k] = copy(v)
            if nested then fill(target[k], v) end
        elseif nested and type(target[k]) == "table" then
            fill(target[k], v)
        end
    end
    return target
end

function Store.Init()
    UltimateRogueUIDB = UltimateRogueUIDB or {}
    -- Before version 1 the table held only probe results under "probe"; they stay, the new keys come from fill.
    if UltimateRogueUIDB.version == nil then UltimateRogueUIDB.version = 1 end
    for version = UltimateRogueUIDB.version + 1, LATEST do
        MIGRATIONS[version](UltimateRogueUIDB)
        UltimateRogueUIDB.version = version
    end
    fill(UltimateRogueUIDB, DEFAULTS)
end

-- Refuses a key with no default. The message is built only on failure: Get runs on hot paths, such as the theme's
-- colours on every frame of a timer row.
local function known(key)
    if DEFAULTS[key] == nil then error("UltimateRogueUIDB has no setting " .. tostring(key), 3) end
end

function Store.Get(key)
    known(key)
    return UltimateRogueUIDB[key]
end

function Store.Set(key, value)
    known(key)
    UltimateRogueUIDB[key] = value
end

-- Puts one setting back to its default, a copy of it, and returns it.
function Store.Reset(key)
    known(key)
    UltimateRogueUIDB[key] = copy(DEFAULTS[key])
    return UltimateRogueUIDB[key]
end

-- The settings table of a feature, filled from its defaults. whole is a set of keys whose values are each one value,
-- such as the feature's options, or nil.
function Store.Feature(id, defaults, whole)
    UltimateRogueUIDB.features[id] = fill(UltimateRogueUIDB.features[id] or {}, defaults, whole)
    return UltimateRogueUIDB.features[id]
end

-- The defaults table a saved table was filled from, such as the default layout of a feature's db.layout, or nil for
-- a table Store never filled. Read it, never change it: it is the feature's own defaults. For the anchors.
function Store.Default(saved)
    return origins[saved]
end
