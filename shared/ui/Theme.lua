-- The current theme and the live widgets it skins. Each widget records the theme it wears, and the theme restyles every
-- widget that does not wear the current one, on Set and after every gate event, so features never hear of themes.
local _, ns = ...
ns.ui = ns.ui or {}

local Store, Gate, Secret = ns.platform.Store, ns.platform.Gate, ns.platform.Secret

local Theme = {}
ns.ui.Theme = Theme

-- The closed lists every theme covers. A theme that misses a name does not register, so the gap fails when its file
-- loads; a widget asked for a name not listed fails where it was asked, in the feature.
-- SKINS: the widgets a theme skins.
local SKINS = { "Bar", "Pips", "AuraIcon", "Label", "Indicator", "ActionButton" }
-- KINDS: the colors a theme gives, by what they show. A Bar's kind is one of them; the theme also paints combo pips
-- in combo and aura timers in duration.
local KINDS = { "energy", "combo", "duration", "health" }
-- TONES: the colors a theme gives a Label's text, by what the text means.
local TONES = { "normal", "good", "warn", "bad" }

-- The timer list (widgets/TimerList.lua): its rows wear TimerBar, and each row's bar the kind of the timer it shows,
-- so every timer keeps a color of its own in every theme. A row may carry the player's own color, row.color, which
-- the TimerBar skin of every theme paints in place of its kind's.
SKINS[#SKINS + 1] = "TimerBar"
local TIMER_KINDS = { "sliceAndDice", "rupture", "garrote", "exposeArmor", "deathMark", "adrenalineRush", "bladeFlurry",
    "ghostlyStrike", "sap" }
for _, kind in ipairs(TIMER_KINDS) do
    KINDS[#KINDS + 1] = kind
end

local LISTS = { skin = SKINS, kind = KINDS, tone = TONES }

-- Movers: the frame shared/ui/anchors/Screen.lua lays over each screen frame while the frames are unlocked. Kept in a
-- block of its own, apart from the lists above, so names added to them merge without touching this one.
SKINS[#SKINS + 1] = "Mover"

local function listed(list, value)
    for _, name in ipairs(list) do
        if name == value then return true end
    end
    return false
end

local function quoted(value)
    return type(value) == "string" and '"' .. value .. '"' or tostring(value)
end

-- name -> theme, through Register only.
local themes = {}

-- Every widget the theme skins: widget -> its skin, such as "Bar", or false for one that only derives.
local live = setmetatable({}, { __mode = "k" })
-- The gate need a widget's skins wait for: "auraFrames" for aura buttons, "protected" for secure buttons.
local needs = setmetatable({}, { __mode = "k" })
-- What a widget derives from the values its skin set, run right after each skin: pips' places from the spacing.
local derives = setmetatable({}, { __mode = "k" })
-- The theme each widget wears: the name of the theme whose restyle last ran on it to the end. nil while a restyle
-- failed, or waits for the gate, or the widget grew parts no skin has reached yet.
local applied = setmetatable({}, { __mode = "k" })
-- Regions a theme added to a widget through Extra, by name. A skin starts with all of them hidden.
local extras = setmetatable({}, { __mode = "k" })
-- True once a skin running now left a part for later through Backdrop: the restyle then ends without the theme.
local unfinished = false

-- The name of the theme in use. The saved name can outlive its theme, for one removed in a later version.
function Theme.Current()
    return themes[Store.Get("theme")] and Store.Get("theme") or "blizzard"
end

-- Whether the current theme animates: bars that ease to a new value and carry a sheen, combo points that fill like
-- paint. The player turns it off per theme; a theme animates until then.
function Theme.Animated()
    local off = Store.Get("animations")
    return not (off and off[Theme.Current()] == false)
end

-- One restyle of one widget in the current theme: theme extras hidden, the skin, then what the widget derives from it.
-- A failure goes to the error handler and leaves the widget wearing no theme, so the next reconcile runs it again. A
-- skin that left a part for later (Backdrop) leaves it wearing no theme as well, without an error.
local function restyle(widget)
    local name = Theme.Current()
    local theme = themes[name]
    applied[widget] = nil
    unfinished = false
    local ok = xpcall(function()
        for _, region in pairs(extras[widget] or {}) do region:Hide() end
        if live[widget] then theme[live[widget]](widget) end
        local derive = derives[widget]
        if derive then derive(widget, theme) end
    end, geterrorhandler())
    if ok and not unfinished then applied[widget] = name end
    unfinished = false
end

-- Restyles the widget now if the gate allows its need. Otherwise it wears no theme until the reconcile after a gate
-- event that allows it; however many theme changes come meanwhile, it gets one restyle, in the theme of that moment.
local function apply(widget)
    local need = needs[widget]
    if need and not Gate.Allows(need) then
        applied[widget] = nil
        return
    end
    restyle(widget)
end

-- Restyles every widget that does not wear the current theme yet, each on its own: one that fails stops no other.
local function reconcile()
    local name = Theme.Current()
    for widget in pairs(live) do
        if applied[widget] ~= name then apply(widget) end
    end
end

-- After every gate event, once the waiting work ran: widgets that waited for the gate, and widgets whose restyle
-- failed, are restyled again, as the registry tries again a feature that failed to start.
Gate.OnChange(reconcile)

function Theme.Names()
    local names = {}
    for name in pairs(themes) do names[#names + 1] = name end
    table.sort(names)
    return names
end

-- The closed lists, as new tables: the bar kinds and the label tones every theme gives a color for.
function Theme.Kinds() return { unpack(KINDS) } end
function Theme.Tones() return { unpack(TONES) } end

-- The current theme's color of a kind, as a new { r, g, b }: what a timer row shows while the player gave it no color
-- of its own, for the settings window's swatch. An unknown kind errors at the caller.
function Theme.Color(kind)
    Theme.Check("kind", kind, "Theme.Color")
    local color = themes[Theme.Current()].colors[kind]
    return { color[1], color[2], color[3] }
end

-- The current theme's color of a tone as r, g, b: for text the client draws, such as a line in UIErrorsFrame or in
-- an item's tooltip. An unknown tone errors at the caller.
function Theme.ToneColor(tone)
    Theme.Check("tone", tone, "Theme.ToneColor")
    local color = themes[Theme.Current()].tones[tone]
    return color[1], color[2], color[3]
end

-- Countdowns: a timer's time turns to the warn tone in its last 5 seconds, where it starts showing tenths, and to the
-- bad tone in its last 2. Each step holds below its seconds; above the last the time wears the normal tone, the color
-- every theme's skin gives timer text.
local COUNTDOWN = { { below = 2, tone = "bad" }, { below = 5, tone = "warn" } }

local function countdownTone(left)
    for _, step in ipairs(COUNTDOWN) do
        if left < step.below then return step.tone end
    end
    return "normal"
end

-- The current theme's color of a countdown with left seconds to go, as r, g, b: for a countdown Lua draws itself.
function Theme.CountdownColor(left)
    local color = themes[Theme.Current()].tones[countdownTone(left)]
    return color[1], color[2], color[3]
end

-- A color curve holds no steps, only points it blends between, so each step ends a hair before the next begins. The
-- last point stands far out, for timers of hours.
local HAIR, FAR = 0.001, 86400

local function fillCountdown(curve, tones)
    curve:ClearPoints()
    local from = 0
    for _, step in ipairs(COUNTDOWN) do
        local c = tones[step.tone]
        curve:AddPoint(from, CreateColor(c[1], c[2], c[3], 1))
        curve:AddPoint(step.below - HAIR, CreateColor(c[1], c[2], c[3], 1))
        from = step.below
    end
    local c = tones.normal
    curve:AddPoint(from, CreateColor(c[1], c[2], c[3], 1))
    curve:AddPoint(FAR, CreateColor(c[1], c[2], c[3], 1))
end

-- { curve } once made, false where the client cannot make it.
local countdown

-- The client's color curve for the countdowns it draws, keyed on the seconds left: the colors of CountdownColor,
-- whose points follow every theme switch. One curve for every countdown. nil where the client has no color curves, so
-- its countdowns keep the skin's color. Made at the first call, once the saved theme is known.
function Theme.CountdownCurve()
    if countdown == nil then
        countdown = false
        if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor then
            local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
            if ok and curve and pcall(fillCountdown, curve, themes[Theme.Current()].tones) then
                countdown = { curve = curve }
                Theme.Track(countdown, nil, nil, function(holder, theme) fillCountdown(holder.curve, theme.tones) end)
            end
        end
    end
    return countdown and countdown.curve or nil
end

-- The theme the widget wears, or nil while its skin failed or waits at the gate. For checks; a feature never needs it.
function Theme.Applied(widget)
    return applied[widget]
end

-- given must have an { r, g, b } color for every name of the list, and no other name.
local function covers(theme, field, given, list, what)
    if type(given) ~= "table" then error("theme " .. theme .. " has no " .. field, 3) end
    for _, name in ipairs(list) do
        local c = given[name]
        if type(c) ~= "table" or type(c[1]) ~= "number" or type(c[2]) ~= "number" or type(c[3]) ~= "number" then
            error(("theme %s has no color for the %s %s in %s"):format(theme, what, quoted(name), field), 3)
        end
    end
    for name in pairs(given) do
        if not listed(list, name) then
            error(("theme %s gives %s a color for %s, which is no %s; the %ss are %s"):format(theme, field,
                quoted(name), what, what, table.concat(list, ", ")), 3)
        end
    end
end

-- For theme files, as they load. theme is { colors = { [kind] = { r, g, b } }, tones = { [tone] = { r, g, b } } } and a
-- skin function for each name in SKINS, skin(widget). A skin sets every part it uses, because the widget may come from
-- another theme's look. Refuses a theme that misses or adds a name, so the gap breaks the load.
function Theme.Register(name, theme)
    if themes[name] then error("theme registered twice: " .. tostring(name), 2) end
    for _, skin in ipairs(SKINS) do
        if type(theme[skin]) ~= "function" then error("theme " .. name .. " has no skin for " .. skin, 2) end
    end
    covers(name, "colors", theme.colors, KINDS, "kind")
    covers(name, "tones", theme.tones, TONES, "tone")
    for key in pairs(theme) do
        if key ~= "colors" and key ~= "tones" and not listed(SKINS, key) then
            error(("theme %s has %s, which is no skin; the skins are %s"):format(name, quoted(key),
                table.concat(SKINS, ", ")), 2)
        end
    end
    themes[name] = theme
end

-- For widgets: returns value if it is in the closed list of that name, "skin", "kind" or "tone", and otherwise errors
-- at the caller of the widget function that asked, so the message points into the feature. who names that function.
function Theme.Check(list, value, who)
    local names = assert(LISTS[list], "no list " .. tostring(list))
    if listed(names, value) then return value end
    error(("%s: unknown %s %s; the %ss are %s"):format(who, list, quoted(value), list, table.concat(names, ", ")), 3)
end

-- Widgets call this once when built. skin is the name in SKINS; need, a gate need or nil, makes every skin of this
-- widget wait for it. derive(widget, theme), or nil, rebuilds what the widget makes of the skin's values, such as a
-- layout from a spacing; it runs right after every skin, so a theme switch re-derives it too. With skin nil the widget
-- wears no skin and derive alone takes what it needs from the theme, as an edge takes a tone's color.
function Theme.Track(widget, skin, need, derive)
    if skin ~= nil or not derive then Theme.Check("skin", skin, "Theme.Track") end
    live[widget] = skin or false
    needs[widget] = need
    derives[widget] = derive
    apply(widget)
end

-- Re-skins one widget after it grew new parts, such as more marks on a bar, even if it wears the theme already.
Theme.Refresh = apply

-- Saves the theme and restyles every widget not in it yet. A widget whose skin fails wears no theme and is tried again
-- after the gate's next event; a widget whose need the gate refuses now follows after the event that allows it.
function Theme.Set(name)
    if not themes[name] then return false end
    Store.Set("theme", name)
    reconcile()
    return true
end

-- Saves whether the current theme animates, then restyles every widget as Set does, so a sheen comes or goes at once
-- and every widget reads the new answer from Animated.
function Theme.SetAnimated(on)
    local off = Store.Get("animations")
    if on then off[Theme.Current()] = nil else off[Theme.Current()] = false end
    Store.Set("animations", off)
    for widget in pairs(live) do applied[widget] = nil end
    reconcile()
end

-- Back to the default theme with every theme animating, then restyles every widget as SetAnimated does.
function Theme.Reset()
    Store.Reset("theme")
    Store.Reset("animations")
    for widget in pairs(live) do applied[widget] = nil end
    reconcile()
end

-- For skins: region inside parent, px in from every edge.
function Theme.Inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

-- For skins: the slash of a crossed indicator, corner to corner px inside the icon, top left to bottom right as
-- on a "no" sign, with its edge under it; width is its thickness as a share of the side.
function Theme.Slash(indicator, px, width, color, edgeColor)
    for _, line in ipairs({ indicator.slash, indicator.slashEdge }) do
        line:SetStartPoint("TOPLEFT", indicator, px, -px)
        line:SetEndPoint("BOTTOMRIGHT", indicator, -px, px)
    end
    indicator.slash:SetColorTexture(color[1], color[2], color[3], color[4])
    indicator.slashEdge:SetColorTexture(edgeColor[1], edgeColor[2], edgeColor[3], edgeColor[4])
    indicator.slashWidth = width
end

-- For skins, in place of frame:SetBackdrop(info): the backdrop, or none with nil. A backdrop lays its edge out from the
-- frame's width and height (Blizzard_SharedXML/Backdrop.lua:221-226), and those read secret while the frame hangs from
-- an aura button with auras secret, as before login in a key or a match, or from a plate with secret geometry; the
-- arithmetic then throws. Such a frame goes without a backdrop for now, and the widget wears no theme, without an
-- error: the reconcile after a later gate event restyles it again, and the backdrop comes once the size reads.
function Theme.Backdrop(frame, info)
    if info then
        local width, height = frame:GetSize()
        if Secret.Is(width) or Secret.Is(height) then
            frame:SetBackdrop(nil)
            unfinished = true
            return
        end
    end
    frame:SetBackdrop(info)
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
