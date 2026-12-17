-- RogueUIDB: its defaults, its version and migrations, and the table each feature keeps its settings in.
local _, ns = ...
ns.platform = ns.platform or {}

local Store = {}
ns.platform.Store = Store

-- animations: theme name -> false for a theme whose animations the player turned off; every other theme animates.
local DEFAULTS = {
    version = 1,
    theme = "blizzard",
    locked = true,
    features = {},
    -- Where each shared timer list sits on the screen, by list name: { point = SetPoint arguments }, as a feature's
    -- db.layout. Only the screen anchor writes it.
    lists = {},
    animations = {},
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
local function fill(target, defaults)
    origins[target] = defaults
    for k, v in pairs(defaults) do
        local isList = type(v) == "table" and #v > 0
        if target[k] == nil then
            target[k] = copy(v)
            if type(v) == "table" and not isList then fill(target[k], v) end
        elseif type(v) == "table" and type(target[k]) == "table" and not isList then
            fill(target[k], v)
        end
    end
    return target
end

function Store.Init()
    RogueUIDB = RogueUIDB or {}
    -- Before version 1 the table held only probe results under "probe"; they stay, the new keys come from fill.
    if RogueUIDB.version == nil then RogueUIDB.version = 1 end
    fill(RogueUIDB, DEFAULTS)
end

function Store.Get(key)
    assert(DEFAULTS[key] ~= nil, "RogueUIDB has no setting " .. tostring(key))
    return RogueUIDB[key]
end

function Store.Set(key, value)
    assert(DEFAULTS[key] ~= nil, "RogueUIDB has no setting " .. tostring(key))
    RogueUIDB[key] = value
end

function Store.Feature(id, defaults)
    RogueUIDB.features[id] = fill(RogueUIDB.features[id] or {}, defaults)
    return RogueUIDB.features[id]
end

-- The defaults table a saved table was filled from, such as the default layout of a feature's db.layout, or nil for
-- a table Store never filled. Read it, never change it: it is the feature's own defaults. For the anchors.
function Store.Default(saved)
    return origins[saved]
end
