-- RogueUIDB: its defaults, its version and migrations, and the table each feature keeps its settings in.
local _, ns = ...
ns.platform = ns.platform or {}

local Store = {}
ns.platform.Store = Store

local DEFAULTS = {
    version = 1,
    theme = "blizzard",
    locked = true,
    features = {},
    -- Where each shared timer list sits on the screen, by list name: { point = SetPoint arguments }, as a feature's
    -- db.layout. Only the screen anchor writes it.
    lists = {},
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- A list, such as SetPoint arguments, is one value: filling it by index would mix a saved point with the default.
local function fill(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = copy(v)
        elseif type(v) == "table" and type(target[k]) == "table" and #v == 0 then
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
