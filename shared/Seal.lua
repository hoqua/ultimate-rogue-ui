-- The seal: the last shared file, loaded before the first feature. From here on ns and the shared API under it are
-- read-only. Reading works as before; writing into ns, ns.data, ns.platform, ns.ui or any module under them throws
-- an error that names the key. So a feature cannot export an API, replace a shared function or leave a note for
-- another feature through ns: the boundary holds in the game, not only in review.
local ADDON, ns = ...

local Events = ns.platform.Events

-- Store reads and writes UltimateRogueUIDB for the code that took Store before the seal: the registry, the theme and the
-- anchors. Above the shared layers Store offers only Init, for app/Init.lua; a feature keeps its settings in db.
-- Own hands widget parts to the registry; ActionButton took it before the seal, and a feature never needs it.
local HIDDEN = {
    ["ns.platform"] = { Own = true },
    ["ns.platform.Store"] = { Get = true, Set = true, Reset = true, Feature = true, Default = true },
}

local views = {} -- a shared table -> its read-only view
local empty = {} -- every view, and ns itself -> its path; rawset is the only way to put a key into one

local function refuse(path)
    return function(_, key)
        error("sealed: " .. path .. "." .. tostring(key) .. " cannot be set, " .. path .. " is read-only", 2)
    end
end

-- What a read through a view returns. A plain table becomes a view too. A list stays as it is, because Lua 5.1
-- walks ipairs and # on the table itself, so a list behind a view would look empty. Frames, and the data tables
-- frozen below, carry a metatable of their own and pass as they are.
local function view(value, parent, key)
    if type(value) ~= "table" or getmetatable(value) ~= nil or value[1] ~= nil then return value end
    if views[value] then return views[value] end
    local path = parent .. "." .. tostring(key)
    local hidden = HIDDEN[path] or {}
    local shell = setmetatable({}, {
        __index = function(_, k)
            if hidden[k] then error("sealed: " .. path .. "." .. tostring(k) .. " is for the shared layers only", 2) end
            return view(value[k], path, k)
        end,
        __newindex = refuse(path),
        __metatable = false,
    })
    views[value] = shell
    empty[shell] = path
    return shell
end

-- Features walk the data tables with pairs, which cannot see through a view in Lua 5.1. So they stay as they are and
-- only refuse new keys: nothing can be added to them. Replacing a value in place is not caught.
local function freeze(t, path)
    if getmetatable(t) ~= nil then return end
    setmetatable(t, { __newindex = refuse(path), __metatable = false })
    for key, value in pairs(t) do
        if type(value) == "table" then freeze(value, path .. "." .. tostring(key)) end
    end
end

-- rawset goes around a metatable, and a view or ns never holds a key of its own. One found here came through rawset.
local function check()
    for shell, path in pairs(empty) do
        local key = next(shell)
        if key ~= nil then error("sealed: " .. path .. "." .. tostring(key) .. " was set with rawset", 0) end
    end
end

-- Once after the files load, and once more after the features start, since app/Init.lua starts them on ADDON_LOADED.
local checks
checks = Events.Listen({
    ADDON_LOADED = function(name)
        if name == ADDON then check() end
    end,
    PLAYER_LOGIN = function()
        checks.Stop()
        check()
    end,
})

for key, value in pairs(ns.data) do
    if type(value) == "table" then freeze(value, "ns.data." .. key) end
end

local inside = {}
for key, value in pairs(ns) do inside[key] = value end
for key in pairs(inside) do ns[key] = nil end
setmetatable(ns, {
    __index = function(_, key) return view(inside[key], "ns", key) end,
    __newindex = refuse("ns"),
    __metatable = false,
})
empty[ns] = "ns"
