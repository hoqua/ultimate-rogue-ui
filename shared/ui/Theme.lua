-- The current theme and the live widgets it skins. Set re-skins every widget, so features never hear of themes.
local _, ns = ...
ns.ui = ns.ui or {}

local Store = ns.platform.Store

-- themes[name][kind](widget) applies that theme's look to a widget of that kind, such as "Bar".
local Theme = { themes = {} }
ns.ui.Theme = Theme

local live = setmetatable({}, { __mode = "k" })

-- The saved name can outlive its theme, for one removed in a later version.
local function current()
    return Theme.themes[Store.Get("theme")] or Theme.themes.blizzard
end

function Theme.Names()
    local names = {}
    for name in pairs(Theme.themes) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function Theme.Track(widget, kind)
    live[widget] = kind
    current()[kind](widget)
end

function Theme.Set(name)
    if not Theme.themes[name] then return false end
    Store.Set("theme", name)
    for widget, kind in pairs(live) do current()[kind](widget) end
    return true
end
