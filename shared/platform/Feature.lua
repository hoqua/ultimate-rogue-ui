-- The feature registry: features register when their file loads, app/Init.lua enables them once RogueUIDB is loaded.
local _, ns = ...
ns.platform = ns.platform or {}

local Store, Combat = ns.platform.Store, ns.platform.Combat

local features = {}

-- spec is { title = string, defaults = table }. The feature defines OnEnable(db), OnDisable() and OnSettings(db) on the returned object.
function ns.platform.Feature(id, spec)
    for _, feature in ipairs(features) do
        assert(feature.id ~= id, "feature registered twice: " .. id)
    end
    local feature = { id = id, title = spec.title, defaults = spec.defaults }
    features[#features + 1] = feature
    return feature
end

function ns.platform.EnableAll()
    for _, feature in ipairs(features) do
        local db = Store.Feature(feature.id, feature.defaults)
        if db.enabled then
            Combat.Run(function() feature:OnEnable(db) end)
        end
    end
end
