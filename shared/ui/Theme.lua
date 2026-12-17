-- The current theme and the live widgets it skins. Set re-skins every widget, so features never hear of themes.
local _, ns = ...
ns.ui = ns.ui or {}

local Store, Gate = ns.platform.Store, ns.platform.Gate

-- themes[name][kind](widget) applies that theme's look to a widget of that kind, such as "Bar".
-- A skin sets every part it uses, because the widget may come from another theme's look.
local Theme = { themes = {} }
ns.ui.Theme = Theme

local live = setmetatable({}, { __mode = "k" })
-- The gate need a widget's skins wait for: "auraFrames" for aura buttons, "protected" for secure buttons.
local needs = setmetatable({}, { __mode = "k" })
-- Widgets whose skin waits at the gate; more theme changes meanwhile add nothing, the skin reads the theme when it runs.
local waiting = setmetatable({}, { __mode = "k" })
-- Regions a theme added to a widget through Extra, by name. A skin starts with all of them hidden.
local extras = setmetatable({}, { __mode = "k" })

-- The saved name can outlive its theme, for one removed in a later version.
local function current()
    return Theme.themes[Store.Get("theme")] or Theme.themes.blizzard
end

local function skin(widget)
    for _, region in pairs(extras[widget] or {}) do region:Hide() end
    current()[live[widget]](widget)
end

local function apply(widget)
    local need = needs[widget]
    if not need then return skin(widget) end
    if waiting[widget] then return end
    waiting[widget] = true
    Gate.When(need, function()
        waiting[widget] = nil
        skin(widget)
    end)
end

-- The name of the theme in use, for the settings window.
function Theme.Current()
    return Theme.themes[Store.Get("theme")] and Store.Get("theme") or "blizzard"
end

function Theme.Names()
    local names = {}
    for name in pairs(Theme.themes) do names[#names + 1] = name end
    table.sort(names)
    return names
end

-- Widgets call this once when built. need, a gate need or nil, makes every skin of this widget wait for it.
function Theme.Track(widget, kind, need)
    for name, theme in pairs(Theme.themes) do
        assert(theme[kind], "theme " .. name .. " has no skin for " .. kind)
    end
    live[widget] = kind
    needs[widget] = need
    apply(widget)
end

-- Re-skins one widget after it grew new parts, such as more marks on a bar.
Theme.Refresh = apply

function Theme.Set(name)
    if not Theme.themes[name] then return false end
    Store.Set("theme", name)
    for widget in pairs(live) do apply(widget) end
    return true
end

-- For skins: a region only this theme draws, such as a glow. create() builds it once; Extra shows it and returns it,
-- and the next skin of the widget hides it again unless that theme asks for it too.
function Theme.Extra(widget, name, create)
    local own = extras[widget] or {}
    extras[widget] = own
    own[name] = own[name] or create()
    own[name]:Show()
    return own[name]
end
