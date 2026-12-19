-- The feature registry: features register when their file loads, app/Init.lua starts them once RogueUIDB is loaded,
-- and the settings window turns them on and off, changes their options and puts them back to their defaults. The
-- registry brings each feature to what the player wants, at once, or out of combat for a feature that moves secure
-- frames itself, and tries again after the gate's next event until it gets there. Parts of widgets that act on their
-- own, such as a secure button's action, follow their feature: live only while it is active.
local _, ns = ...
ns.platform = ns.platform or {}

local Store, Gate = ns.platform.Store, ns.platform.Gate

local KINDS = { toggle = true, range = true, select = true, sound = true, offset = true, color = true,
    timerSound = true }
-- The kinds whose default may be nil, the value that defers to something shared: a color's nil is the theme's color of
-- its kind, a timer sound's nil the timer list's sound.
local DEFERS = { color = true, timerSound = true }

local features = {}
local byId = {}
-- Who hears of every saved change of a feature's settings: handle -> fn(id).
local watchers = {}

-- An offset's value is { x = number, y = number } in pixels, each from the option's min to its max.
local function isOffset(option, value)
    return type(value) == "table" and type(value.x) == "number" and type(value.y) == "number"
        and value.x >= option.min and value.x <= option.max and value.y >= option.min and value.y <= option.max
end

-- A color's value is { r, g, b }, each a number from 0 to 1, or nil for the theme's color.
local function isColor(value)
    if value == nil then return true end
    if type(value) ~= "table" then return false end
    for i = 1, 3 do
        local c = value[i]
        if type(c) ~= "number" or c < 0 or c > 1 then return false end
    end
    return true
end

-- An option the settings window draws: kind picks the control, label is its English caption,
-- range needs min, max and step, select needs values as a list of { value = ..., label = ... }, or a function of the
-- feature's saved settings that returns such a list each time the menu opens, offset needs min and
-- max for both x and y, color needs themeKind, the theme's kind whose color it replaces. beside, the key of a toggle
-- declared before it, draws the option in that toggle's row. Each toggle can take one control or a color and a
-- timerSound; "enabled" is the feature's own checkbox in the head of its section. shown, a function of the
-- feature's saved settings, shows the option's control only while it returns true: a row that would do nothing in the
-- current setup goes, and the rows under it move up. A toggle's row hides with what stands beside it. onPicture, true,
-- gives the option no row: the tab's picture draws its control. half, true, gives a toggle half a row: two halves in a
-- row, side by side, as the box types of Lockpicking stand.
local function checkOption(id, defaults, option)
    local where = "feature " .. id .. " option " .. tostring(option.key)
    assert(type(option.key) == "string", where .. ": key must be a string")
    assert(KINDS[option.kind], where .. ": kind must be toggle, range, select, sound, offset, color or timerSound")
    assert(type(option.label) == "string", where .. ": label must be a string")
    assert(option.shown == nil or type(option.shown) == "function", where .. ": shown must be a function of db")
    assert(option.onPicture == nil or option.onPicture == true and option.beside == nil,
        where .. ": onPicture is true or nil, and an option on the picture stands beside nothing")
    assert(option.half == nil or option.half == true and option.kind == "toggle" and option.beside == nil,
        where .. ": half is true or nil, and only a toggle in a row of its own takes half a row")
    assert(defaults[option.key] ~= nil or DEFERS[option.kind], where .. ": defaults has no value for it")
    if option.kind == "range" then
        assert(type(option.min) == "number" and type(option.max) == "number" and type(option.step) == "number",
            where .. ": range needs min, max and step")
    elseif option.kind == "select" then
        assert(type(option.values) == "function" or type(option.values) == "table" and #option.values > 0,
            where .. ": select needs values, a list or a function of db that returns one")
    elseif option.kind == "offset" then
        assert(type(option.min) == "number" and type(option.max) == "number" and option.min <= 0 and option.max >= 0,
            where .. ": offset needs min and max around 0")
        assert(isOffset(option, defaults[option.key]), where .. ": the default must be { x = number, y = number }")
    elseif option.kind == "color" then
        assert(type(option.themeKind) == "string", where .. ": color needs themeKind, the theme's kind it replaces")
        assert(isColor(defaults[option.key]), where .. ": the default must be { r, g, b } from 0 to 1, or nil")
    end
end

-- The picture on the feature's tab in the settings window: one of { spell = spellID }, the spell's own icon from the
-- client; { file = texture path or FileDataID }; { atlas = atlas name }.
local ICONS = { spell = { number = true }, file = { string = true, number = true }, atlas = { string = true } }
local function checkIcon(id, icon)
    local where = "feature " .. id .. ": icon"
    assert(type(icon) == "table", where .. " must be { spell = id }, { file = texture } or { atlas = name }")
    local found = 0
    for key, value in pairs(icon) do
        assert(ICONS[key], where .. " has " .. tostring(key) .. "; it takes spell, file or atlas")
        assert(ICONS[key][type(value)], where .. "." .. key .. " has the wrong type")
        found = found + 1
    end
    assert(found == 1, where .. " needs exactly one of spell, file and atlas")
end

-- spec is { title = string, icon = see ICONS, description = string, defaults = table with enabled,
-- options = list or nil, tab = string or nil, status = function or nil }. title, icon and description make the
-- feature's section in the settings window; the description says in English, in one sentence, what the rogue gains.
-- tab names the place on the screen whose tab the feature stands on, one the settings window knows; without it the
-- feature has a tab of its own. status(db), asked each time the section is drawn, returns nil or { text = string,
-- button = string or nil, click = function or nil }: a line of what is true now, at the top of the section, with a
-- button that calls click. The
-- feature defines OnEnable(db), OnDisable() and OnSettings(db) on the returned object. OnDisable also runs after an
-- OnEnable that failed halfway, so it undoes only what exists. The three run at once, in combat too: the widgets and
-- anchors they use put off their own protected work until combat ends, so a /reload mid-fight shows the feature at
-- once. protected = true is for a feature whose three change secure frames themselves, such as the place of its secure
-- buttons: the registry runs them only out of combat.
function ns.platform.Feature(id, spec)
    assert(not byId[id], "feature registered twice: " .. id)
    assert(type(spec.title) == "string" and spec.title ~= "", "feature " .. id .. ": title must be a string")
    checkIcon(id, spec.icon)
    assert(spec.tab == nil or type(spec.tab) == "string" and spec.tab ~= "", "feature " .. id .. ": tab must be a place's id")
    assert(type(spec.description) == "string" and spec.description ~= "",
        "feature " .. id .. ": description must be a string that says why the feature exists")
    assert(type(spec.defaults.enabled) == "boolean", "feature " .. id .. ": defaults.enabled must be a boolean")
    assert(spec.protected == nil or spec.protected == true, "feature " .. id .. ": protected is true or nil")
    assert(spec.status == nil or type(spec.status) == "function", "feature " .. id .. ": status must be a function of db")
    local options = spec.options or {}
    -- Toggle key -> false for an empty row, the first control's kind, or true for a complete pair.
    local toggles = {}
    toggles.enabled = false
    for _, option in ipairs(options) do
        checkOption(id, spec.defaults, option)
        if option.beside ~= nil then
            local where = "feature " .. id .. " option " .. option.key .. ": beside"
            assert(option.kind ~= "toggle", where .. " takes no toggle; a toggle holds the row's label column")
            local first = toggles[option.beside]
            local pair = first == "color" and option.kind == "timerSound" or first == "timerSound" and option.kind == "color"
            assert(first == false or pair, where .. " needs an earlier toggle with room for this control")
            toggles[option.beside] = pair or option.kind
        end
        if option.kind == "toggle" and not option.onPicture then toggles[option.key] = false end
    end
    local feature = { id = id, title = spec.title, icon = spec.icon, description = spec.description,
        tab = spec.tab or id, defaults = spec.defaults, options = options, protected = spec.protected == true,
        status = spec.status, active = false, dirty = false, parts = {} }
    features[#features + 1] = feature
    byId[id] = feature
    return feature
end

local function get(id)
    local feature = assert(byId[id], "no feature " .. tostring(id))
    assert(feature.db, "RogueUIDB is not loaded yet")
    return feature
end

-- Whether features run on this character at all, as EnableAll was told: off on a class RogueUI is not for, where every
-- feature stays off whatever the player wants, and the settings still load and save.
local awake = false

-- db.enabled is what the player wants; a feature runs while the character is awake and it is wanted. What the feature
-- has is two flags: active, OnEnable finished and no OnDisable came since; dirty, an OnEnable ran, whole or in part,
-- and no OnDisable finished since, so something may be left to clean up. A feature is settled when it is active as it
-- should run, or off and clean.
local function runs(feature)
    return awake and feature.db.enabled
end

local function settled(feature)
    if runs(feature) then return feature.active end
    return not feature.dirty
end

local function try(fn)
    return xpcall(fn, geterrorhandler())
end

-- The feature whose OnEnable, OnSettings or OnDisable runs now, or nil. Parts handed to Own meanwhile are its own.
local running

local function within(feature, fn)
    local outer = running
    running = feature
    local ok = try(fn)
    running = outer
    return ok
end

-- Arms or disarms every part the feature owns; one that fails does not stop the rest.
local function arm(feature, on)
    for _, part in ipairs(feature.parts) do
        try(function()
            if on then part.Arm() else part.Disarm() end
        end)
    end
end

-- The parts go dead first, so a feature whose OnDisable fails still leaves nothing that acts.
local function stop(feature)
    feature.active = false
    arm(feature, false)
    if within(feature, function() feature:OnDisable() end) then feature.dirty = false end
end

-- An OnEnable that fails is cleaned up by OnDisable at once, and the feature stays inactive with its parts disarmed.
-- The parts come alive only once OnEnable got to the end.
local function start(feature)
    feature.dirty = true
    if within(feature, function() feature:OnEnable(feature.db) end) then
        feature.active = true
        arm(feature, true)
    else
        stop(feature)
    end
end

local converge

-- One more try after the gate's next event, once per feature however many tries failed before it.
local function retryLater(feature)
    if feature.retry then return end
    feature.retry = Gate.OnChange(function()
        feature.retry.Stop()
        feature.retry = nil
        converge(feature)
    end)
end

-- A failed cleanup is retried before a new start, so a start never runs twice over parts left behind.
local function reconcile(feature)
    if settled(feature) then return end
    if feature.dirty then stop(feature) end
    if runs(feature) and not feature.dirty then start(feature) end
    if not settled(feature) then retryLater(feature) end
end

-- Runs fn, the feature's own work, now, or for a protected feature when the gate allows "protected".
local function whenAllowed(feature, fn)
    if feature.protected then Gate.When("protected", fn) else fn() end
end

-- Brings the feature to the state db.enabled asks for, now or, for a protected feature, out of combat. Running it
-- again changes nothing, so a toggle repeated in combat queues harmless extra runs; the first one sees the final wish.
converge = function(feature)
    whenAllowed(feature, function() reconcile(feature) end)
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- A feature's settings from RogueUIDB. Each option's value is one value, so Store keeps a saved offset or color
-- whole; one that is no offset, or is out of the option's bounds, and one that is no color start over from the default.
local function settingsOf(feature)
    local whole = {}
    for _, option in ipairs(feature.options) do whole[option.key] = true end
    local db = Store.Feature(feature.id, feature.defaults, whole)
    for _, option in ipairs(feature.options) do
        local value = db[option.key]
        if (option.kind == "offset" and not isOffset(option, value)) or (option.kind == "color" and not isColor(value)) then
            db[option.key] = copy(feature.defaults[option.key])
        end
    end
    return db
end

-- Loads every feature's settings and, when running is true, starts the enabled ones; with running false no feature
-- ever starts. app/Init.lua calls it on ADDON_LOADED, once every feature has registered.
function ns.platform.EnableAll(running)
    awake = running == true
    for _, feature in ipairs(features) do
        feature.db = settingsOf(feature)
        converge(feature)
    end
end

-- Whether features run on this character, as EnableAll was told: for the settings window.
function ns.platform.Running()
    return awake
end

-- Every feature in load order, for the settings window. tab is the place whose tab the feature stands on, or its own
-- id for a tab of its own. db is the live settings table: read it, change it through SetOption.
function ns.platform.Features()
    local list = {}
    for _, feature in ipairs(features) do
        list[#list + 1] = { id = feature.id, title = feature.title, icon = feature.icon, description = feature.description,
            tab = feature.tab, options = feature.options, status = feature.status, db = feature.db }
    end
    return list
end

-- Tells every watcher that the feature's saved settings changed; one that fails stops no other.
local function tell(id)
    for _, fn in pairs(watchers) do try(function() fn(id) end) end
end

-- fn(id) runs after SetEnabled, SetOption or Reset saved a feature's settings, whether or not the feature heard of it
-- yet: for the settings window, which draws what is saved. Returns an object with Stop().
function ns.platform.WatchSettings(fn)
    local handle = {}
    watchers[handle] = fn
    function handle.Stop() watchers[handle] = nil end
    return handle
end

-- The wish is saved at once; the feature starts or stops now, or a protected one after combat. A feature that fails
-- to start is cleaned up and tried again after the gate's next event.
function ns.platform.SetEnabled(id, enabled)
    assert(type(enabled) == "boolean", "SetEnabled: enabled must be a boolean")
    local feature = get(id)
    feature.db.enabled = enabled
    converge(feature)
    tell(id)
end

-- Saves one declared option and tells the feature, now or, if it is protected, after combat. A stopped feature hears
-- of it on its next OnEnable.
function ns.platform.SetOption(id, key, value)
    local feature = get(id)
    local declared
    for _, option in ipairs(feature.options) do
        if option.key == key then declared = option end
    end
    assert(declared, "feature " .. id .. " has no option " .. tostring(key))
    assert(declared.kind ~= "offset" or isOffset(declared, value),
        "feature " .. id .. " option " .. key .. ": an offset is { x = number, y = number } within min and max")
    assert(declared.kind ~= "color" or isColor(value),
        "feature " .. id .. " option " .. key .. ": a color is { r, g, b }, each from 0 to 1, or nil for the theme's")
    feature.db[key] = value
    whenAllowed(feature, function()
        if feature.active then within(feature, function() feature:OnSettings(feature.db) end) end
    end)
    tell(id)
end

-- Puts the feature back to its defaults: enabled and every declared option, saved at once. A running feature that stays
-- on hears OnSettings, and the feature starts or stops, now or after combat, as with SetOption and SetEnabled. The rest
-- of db is the feature's own, such as the poison chosen for a hand, and stays; its places on the screen are the screen
-- anchor's to reset (ui.anchors.Reset).
function ns.platform.Reset(id)
    local feature = get(id)
    for _, option in ipairs(feature.options) do feature.db[option.key] = copy(feature.defaults[option.key]) end
    feature.db.enabled = feature.defaults.enabled
    whenAllowed(feature, function()
        if feature.active and feature.db.enabled then within(feature, function() feature:OnSettings(feature.db) end) end
    end)
    converge(feature)
    tell(id)
end

-- part.Arm() and part.Disarm() turn on and off what a widget does by itself, such as the action of a secure button.
-- The feature whose OnEnable or OnSettings runs now owns the part: the registry arms it once that feature is active and
-- disarms it whenever the feature stops or fails to start, so the feature never thinks of it. Both may come in
-- combat: a part that changes a secure frame waits at the gate itself.
-- A part made outside every feature's code has no owner and is armed at once. For shared/ui: the seal hides it above.
function ns.platform.Own(part)
    local feature = running
    if feature then feature.parts[#feature.parts + 1] = part end
    if not feature or feature.active then part.Arm() end
end
