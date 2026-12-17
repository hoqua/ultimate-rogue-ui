-- The feature registry: features register when their file loads, app/Init.lua starts them once RogueUIDB is loaded,
-- and the settings window turns them on and off and changes their options.
local _, ns = ...
ns.platform = ns.platform or {}

local Store, Gate = ns.platform.Store, ns.platform.Gate

local KINDS = { toggle = true, range = true, select = true, sound = true }

local features = {}
local byId = {}

-- An option the settings window draws: kind picks the control, label is its Russian caption,
-- range needs min, max and step, select needs values as a list of { value = ..., label = ... }.
local function checkOption(id, defaults, option)
    local where = "feature " .. id .. " option " .. tostring(option.key)
    assert(type(option.key) == "string", where .. ": key must be a string")
    assert(KINDS[option.kind], where .. ": kind must be toggle, range, select or sound")
    assert(type(option.label) == "string", where .. ": label must be a string")
    assert(defaults[option.key] ~= nil, where .. ": defaults has no value for it")
    if option.kind == "range" then
        assert(type(option.min) == "number" and type(option.max) == "number" and type(option.step) == "number",
            where .. ": range needs min, max and step")
    elseif option.kind == "select" then
        assert(type(option.values) == "table" and #option.values > 0, where .. ": select needs values")
    end
end

-- spec is { title = string, defaults = table with enabled, options = list or nil }.
-- The feature defines OnEnable(db), OnDisable() and OnSettings(db) on the returned object.
function ns.platform.Feature(id, spec)
    assert(not byId[id], "feature registered twice: " .. id)
    assert(type(spec.defaults.enabled) == "boolean", "feature " .. id .. ": defaults.enabled must be a boolean")
    local options = spec.options or {}
    for _, option in ipairs(options) do checkOption(id, spec.defaults, option) end
    local feature = { id = id, title = spec.title, defaults = spec.defaults, options = options, active = false }
    features[#features + 1] = feature
    byId[id] = feature
    return feature
end

local function get(id)
    local feature = assert(byId[id], "no feature " .. tostring(id))
    assert(feature.db, "RogueUIDB is not loaded yet")
    return feature
end

-- Brings the feature to the state db.enabled asks for. Running it again changes nothing, so a toggle repeated in
-- combat queues harmless extra runs; the last one sees the final wish.
local function converge(feature)
    Gate.When("protected", function()
        local want = feature.db.enabled
        if want == feature.active then return end
        if want then feature:OnEnable(feature.db) else feature:OnDisable() end
        feature.active = want
    end)
end

-- Loads every feature's settings and starts the enabled ones. app/Init.lua calls it on ADDON_LOADED.
function ns.platform.EnableAll()
    for _, feature in ipairs(features) do
        feature.db = Store.Feature(feature.id, feature.defaults)
        converge(feature)
    end
end

-- Every feature in load order, for the settings window. db is the live settings table: read it, change it through SetOption.
function ns.platform.Features()
    local list = {}
    for _, feature in ipairs(features) do
        list[#list + 1] = { id = feature.id, title = feature.title, options = feature.options, db = feature.db }
    end
    return list
end

-- The wish is saved at once; the feature starts or stops now, or after combat.
function ns.platform.SetEnabled(id, enabled)
    assert(type(enabled) == "boolean", "SetEnabled: enabled must be a boolean")
    local feature = get(id)
    feature.db.enabled = enabled
    converge(feature)
end

-- Saves one declared option and tells the feature, now or after combat. A stopped feature hears of it on its next OnEnable.
function ns.platform.SetOption(id, key, value)
    local feature = get(id)
    local declared = false
    for _, option in ipairs(feature.options) do declared = declared or option.key == key end
    assert(declared, "feature " .. id .. " has no option " .. tostring(key))
    feature.db[key] = value
    Gate.When("protected", function()
        if feature.active then feature:OnSettings(feature.db) end
    end)
end
