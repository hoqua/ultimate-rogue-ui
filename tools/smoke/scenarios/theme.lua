-- Scenarios for shared/ui/Theme.lua: the closed lists every theme covers, Theme.Set restyling each widget on its own,
-- the theme each widget wears, and layout a widget derives from its skin following every theme switch.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot

local FLAT = "Interface\\Buttons\\WHITE8X8"

local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
local function rgb(call) return call and table.concat({ call[2], call[3], call[4] }, ",") end
-- The error fn raises, or nil if it raises none.
local function errorOf(fn)
    local ok, err = pcall(fn)
    return not ok and tostring(err) or nil
end
local function has(text, needle) return text ~= nil and text:find(needle, 1, true) ~= nil end
-- Every order of the themes, each order a list of names.
local function orders(names)
    if #names <= 1 then return { names } end
    local all = {}
    for i, first in ipairs(names) do
        local rest = {}
        for j, name in ipairs(names) do if j ~= i then rest[#rest + 1] = name end end
        for _, tail in ipairs(orders(rest)) do all[#all + 1] = { first, table.unpack(tail) } end
    end
    return all
end

-- A fresh key for each timer row a scenario adds to the shared list.
local rowsAdded = 0
local function rowKey()
    rowsAdded = rowsAdded + 1
    return "smoke" .. rowsAdded
end

-- One of every widget, each built and set up the same way every time, by name.
local BUILD = {
    energy = function(ui)
        local bar = ui.Bar(UIParent, { kind = "energy", text = true })
        bar:SetSize(180, 14)
        bar:SetMarks({ 35, 40, 60 })
        return bar
    end,
    flowing = function(ui)
        local bar = ui.Bar(UIParent, { kind = "energy", text = true, flow = true })
        bar:SetSize(200, 16)
        bar:SetRange(0, 100)
        bar:SetMarks({ 25 })
        bar:SetValue(70)
        return bar
    end,
    combo = function(ui)
        local bar = ui.Bar(UIParent, { kind = "combo" })
        bar:SetSize(160, 6)
        return bar
    end,
    duration = function(ui)
        local bar = ui.Bar(UIParent, { kind = "duration" })
        bar:SetSize(160, 6)
        return bar
    end,
    pips = function(ui)
        local pips = ui.Pips(UIParent, { count = 5 })
        pips:SetSize(100, 8)
        return pips
    end,
    sizedPips = function(ui)
        local pips = ui.Pips(UIParent, { count = 5 })
        pips:SetPipSize(14)
        pips:SetValue(2)
        return pips
    end,
    fewerPips = function(ui)
        local pips = ui.Pips(UIParent, { count = 6 })
        pips:SetSize(120, 10)
        pips:SetCount(4)
        return pips
    end,
    label = function(ui)
        local label = ui.Label(UIParent, {})
        label:SetTone("warn")
        return label
    end,
    bigLabel = function(ui)
        local label = ui.Label(UIParent, { size = "big" })
        label:SetTone("bad")
        return label
    end,
    indicator = function(ui) return ui.Indicator(UIParent, { icon = 132147, size = 14 }) end,
    crossedIndicator = function(ui)
        local indicator = ui.Indicator(UIParent, { icon = 132147, size = 14, crossed = true })
        indicator:SetSize(30, 30)
        return indicator
    end,
    slot = function(ui, data)
        return ui.AuraIcon(UIParent, { unit = "player", filter = "HELPFUL|PLAYER", spellIDs = data.spells.sliceAndDice })
    end,
    bigSlot = function(ui, data)
        return ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|PLAYER", spellIDs = data.spells.deathMark, size = "big" })
    end,
    row = function(ui)
        return ui.AuraIcon(UIParent, { unit = "player", filter = "HARMFUL", max = 6, grow = "LEFT" })
    end,
    enchant = function(ui) return ui.EnchantIcon(UIParent, { slot = "MainHand" }) end,
    list = function(ui)
        local list = ui.AuraList(UIParent, { max = 4 })
        list:SetAuras({ { icon = 136071, duration = 20, expirationTime = wow.now + 12, applications = 2 } })
        return list
    end,
    button = function(ui)
        local button = ui.ActionButton(UIParent, {})
        button:SetIcon(132273)
        return button
    end,
    timer = function(ui)
        local row = ui.TimerList("timers"):Row(rowKey(), { order = 90, kind = "sap", icon = 132310 })
        row:SetEnabled(true)
        row:SetTimer("Стражник", wow.now + 30, 45)
        return row
    end,
    auraTimer = function(ui, data)
        local row = ui.TimerList("timers"):AuraRow(rowKey(), { order = 5, unit = "player", filter = "HELPFUL|PLAYER",
            spellIDs = data.spells.sliceAndDice, kind = "sliceAndDice" })
        row:SetEnabled(true)
        return row.frame
    end,
    mover = function(ui)
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetSize(120, 30)
        ui.anchors.Screen(frame, { point = { "CENTER", "UIParent", "CENTER", 0, 0 } }, "Probe")
        return h.overlayOf(frame)
    end,
}
local function buildAll(ns)
    local w = {}
    for name, build in pairs(BUILD) do w[name] = build(ns.ui, ns.data) end
    return w
end

-- The look of a widget as text, one line per region shown: its place among the shown regions of the widget, type,
-- size, frame level, points with their relative frames by place, texture, color, font, masks, and the last call of
-- every setter the stub records. Hidden regions, such as another theme's extras, are left out. A widget restyled into a
-- theme must look like one built in it: whatever a skin or a derive left from an earlier theme shows up here.
local function look(widget)
    local places, order = {}, {}
    local function walk(obj, place)
        places[obj] = place
        order[#order + 1] = obj
        local n = 0
        for _, child in ipairs(obj.children) do
            if child.shown then
                n = n + 1
                walk(child, place .. "/" .. n .. child.objType)
            end
        end
    end
    walk(widget, "widget")
    local function show(v)
        if issecretvalue(v) then return "<secret>" end
        if type(v) ~= "table" then return tostring(v) end
        if v.objType then return places[v] or v.name or "outside" end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k]) end
        return "{" .. table.concat(parts, " ") .. "}"
    end
    local function maskPlaces(masks)
        local list = {}
        for mask in pairs(masks or {}) do list[#list + 1] = places[mask] or "outside" end
        table.sort(list)
        return table.concat(list, ",")
    end
    local lines = {}
    for _, obj in ipairs(order) do
        local fields = { places[obj], obj.objType, "size " .. show(obj.width) .. "x" .. show(obj.height),
            "level " .. show(obj.level), "alpha " .. show(obj.alpha), "texture " .. show(obj.texture),
            "color " .. show(obj.color), "font " .. show(obj.font), "fontObject " .. show(obj.fontObject),
            "masks " .. maskPlaces(obj.masks) }
        for _, p in ipairs(obj._points) do
            fields[#fields + 1] = "point " .. show({ p[1], p[2] or "parent", p[3], p[4], p[5] })
        end
        local last, names = {}, {}
        for _, call in ipairs(obj.calls) do
            if not last[call[1]] then names[#names + 1] = call[1] end
            last[call[1]] = call
        end
        table.sort(names)
        for _, name in ipairs(names) do
            fields[#fields + 1] = name .. show({ table.unpack(last[name], 2) })
        end
        lines[#lines + 1] = table.concat(fields, " | ")
    end
    return lines
end
-- The first line where the two looks differ, or nil.
local function difference(got, want)
    for i = 1, math.max(#got, #want) do
        if got[i] ~= want[i] then
            return "\n      restyled: " .. tostring(got[i]) .. "\n      built in:  " .. tostring(want[i])
        end
    end
end

-- Closed lists ------------------------------------------------------------------------------------------------
scenario("theme_every_kind_and_tone_paints_in_every_theme", function()
    local ns = boot(nil)
    local ui = ns.ui
    local kinds, tones = ui.Theme.Kinds(), ui.Theme.Tones()
    check(table.concat(kinds, ",") == "energy,combo,duration,health,sliceAndDice,rupture,garrote,exposeArmor,adrenalineRush,"
        .. "bladeFlurry,sap", "the kinds: " .. table.concat(kinds, ","))
    check(table.concat(tones, ",") == "normal,good,warn,bad", "the tones: " .. table.concat(tones, ","))
    kinds[1] = "ready"
    check(ui.Theme.Kinds()[1] == "energy", "the list handed out is a copy")
    for _, theme in ipairs(ui.Theme.Names()) do
        check(ui.Theme.Set(theme), theme)
        -- What the kinds promise beyond a bar: combo pips wear combo, aura timers wear duration.
        local pips = ui.Pips(UIParent, { count = 1 })
        local aura = ui.AuraIcon(UIParent, { unit = "player", filter = "HELPFUL" })
        local promised = {
            combo = rgb(lastCall(pips.pips[1].bar, "SetStatusBarColor")),
            duration = rgb(lastCall(aura.buttons[1].bar, "SetStatusBarColor")),
        }
        -- Timer rows wear their own kind.
        for _, kind in ipairs({ "sliceAndDice", "rupture", "garrote", "exposeArmor", "adrenalineRush", "bladeFlurry", "sap" }) do
            local row = ui.TimerList("timers"):Row(rowKey(), { order = 90, kind = kind, icon = 132310 })
            promised[kind] = rgb(lastCall(row.bar, "SetStatusBarColor"))
        end
        for _, kind in ipairs(ui.Theme.Kinds()) do
            local bar = ui.Bar(UIParent, { kind = kind })
            local color = rgb(lastCall(bar.status, "SetStatusBarColor"))
            check(ui.Theme.Applied(bar) == theme and color and not color:find("nil"),
                kind .. " bar painted in " .. theme .. ": " .. tostring(color))
            check(promised[kind] == nil or promised[kind] == color,
                kind .. " in " .. theme .. " is the color it promises: " .. color .. " vs " .. tostring(promised[kind]))
        end
        local seen = {}
        for _, tone in ipairs(ui.Theme.Tones()) do
            local label = ui.Label(UIParent, {})
            label:SetTone(tone)
            local color = rgb(lastCall(label.text, "SetTextColor"))
            check(ui.Theme.Applied(label) == theme and not seen[color], tone .. " has a color of its own in " .. theme)
            seen[color] = tone
        end
    end
    noErrors("painting every kind and tone")
end)

scenario("theme_unknown_kind_or_tone_errors_where_asked", function()
    -- Blizzard's own PowerBarColor knows RAGE; the closed list does not, in any theme.
    PowerBarColor.RAGE = { r = 1, g = 0, b = 0 }
    local ns = boot(nil)
    local ui = ns.ui
    local bars = 0
    for _, f in ipairs(wow.all()) do if rawget(f, "kind") then bars = bars + 1 end end
    for _, theme in ipairs(ui.Theme.Names()) do
        ui.Theme.Set(theme)
        for _, kind in ipairs({ "ready", "rage", "Energy" }) do
            -- Built the way a feature builds one, into a variable: a tail call would leave no caller to point at.
            local err = errorOf(function()
                local bar = ui.Bar(UIParent, { kind = kind })
                return bar
            end)
            check(has(err, 'Bar: unknown kind "' .. kind .. '"') and has(err, "energy, combo, duration"),
                kind .. " refused in " .. theme .. " with a message naming it: " .. tostring(err))
            check(has(err, "scenarios/theme.lua:"), "the error points at the caller, not a theme: " .. tostring(err))
        end
        check(has(errorOf(function() ui.Bar(UIParent, {}) end), "Bar: unknown kind nil"), "no kind refused")
    end
    local after = 0
    for _, f in ipairs(wow.all()) do if rawget(f, "kind") then after = after + 1 end end
    check(after == bars, "a refused kind builds no bar")

    local label = ui.Label(UIParent, {})
    local err = errorOf(function() label:SetTone("angry") end)
    check(has(err, 'Label:SetTone: unknown tone "angry"') and has(err, "normal, good, warn, bad")
        and has(err, "scenarios/theme.lua:"), "an unknown tone errors at the caller: " .. tostring(err))
    check(label.tone == "normal", "the tone stays")
    noErrors("refusing unknown names")
    for _, theme in ipairs(ui.Theme.Names()) do ui.Theme.Set(theme) end
    noErrors("switching themes after the refusals")
end)

scenario("theme_unknown_kind_in_a_feature_fails_its_start", function()
    wow.echoErrors = false
    local ns, made = h.bootWith(function(ns)
        local ui = ns.ui
        local f = ns.platform.Feature("zz-kind", { title = "Test", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
        local made = {}
        function f:OnEnable() made.bar = made.bar or ui.Bar(UIParent, { kind = "ready" }) end
        function f:OnDisable() end
        function f:OnSettings() end
        return made
    end)
    check(made.bar == nil, "no bar of an unknown kind")
    check(#wow.errors > 0, "the start failed")
    for _, err in ipairs(wow.errors) do
        check(has(err, 'Bar: unknown kind "ready"') and has(err, "scenarios/theme.lua:"),
            "the registry reports the feature's own line: " .. err)
    end
    wow.errors = {}
    for _, theme in ipairs(ns.ui.Theme.Names()) do check(ns.ui.Theme.Set(theme), theme) end
    noErrors("switching themes with that feature down")
end)

-- A theme file with one name of a closed list taken out fails to load, naming the theme and the name it misses.
scenario("theme_missing_a_name_fails_the_load", function()
    local FILES = { { "minimal", "Minimal" }, { "tech", "Tech" }, { "blizzard", "Blizzard" } }
    local NAMES = { "energy", "combo", "duration", "health", "sliceAndDice", "rupture", "garrote", "exposeArmor", "adrenalineRush",
        "bladeFlurry", "sap", "normal", "good", "warn", "bad" }
    for _, pair in ipairs(FILES) do
        local theme, file = pair[1], pair[2]
        for _, name in ipairs(NAMES) do
            local lines
            local err = errorOf(function()
                wow.load(h.repo, function(path, text)
                    if path ~= "shared/ui/themes/" .. file .. ".lua" then return text end
                    local cut
                    cut, lines = text:gsub("\n[ \t]*" .. name .. " = [^\n]*", "")
                    return cut
                end)
            end)
            check(lines == 1, file .. ".lua has one line for " .. name .. ", found " .. tostring(lines))
            check(has(err, "theme " .. theme .. " has no color for the") and has(err, '"' .. name .. '"'),
                theme .. " without " .. name .. " does not load: " .. tostring(err))
        end
    end
end)

scenario("theme_register_refuses_gaps_and_strays", function()
    local ns = boot(nil)
    local Theme = ns.ui.Theme
    local function skin() end
    local function complete()
        local colors = {}
        for _, kind in ipairs(Theme.Kinds()) do colors[kind] = { 1, 1, 1 } end
        return {
            colors = colors,
            tones = { normal = { 1, 1, 1 }, good = { 0, 1, 0 }, warn = { 1, 1, 0 }, bad = { 1, 0, 0 } },
            Bar = skin, Pips = skin, AuraIcon = skin, Label = skin, Indicator = skin, ActionButton = skin, TimerBar = skin, Mover = skin,
        }
    end
    local cases = {
        { "no skin for Pips", function(t) t.Pips = nil end, "theme broken has no skin for Pips" },
        { "no skin for timer rows", function(t) t.TimerBar = nil end, "theme broken has no skin for TimerBar" },
        { "a timer kind short", function(t) t.colors.sap = nil end, 'theme broken has no color for the kind "sap"' },
        { "no skin for Mover", function(t) t.Mover = nil end, "theme broken has no skin for Mover" },
        { "no tones", function(t) t.tones = nil end, "theme broken has no tones" },
        { "a tone short", function(t) t.tones.warn = nil end, 'theme broken has no color for the tone "warn"' },
        { "a color not rgb", function(t) t.colors.combo = { r = 1, g = 0, b = 0 } end, 'no color for the kind "combo"' },
        { "a stray kind", function(t) t.colors.ready = { 0, 1, 0 } end, 'gives colors a color for "ready", which is no kind' },
        { "a stray skin", function(t) t.AuraList = skin end, 'theme broken has "AuraList", which is no skin' },
    }
    for _, case in ipairs(cases) do
        local theme = complete()
        case[2](theme)
        local err = errorOf(function() Theme.Register("broken", theme) end)
        check(has(err, case[3]), case[1] .. ": " .. tostring(err))
    end
    check(has(errorOf(function() Theme.Register("tech", complete()) end), "theme registered twice: tech"), "one tech")
    check(table.concat(Theme.Names(), ",") == "blizzard,minimal,tech", "nothing refused got in")
end)

-- Theme.Set ----------------------------------------------------------------------------------------------------
-- Every widget the theme tracks wears a theme once it skinned it; those are all the frames with a theme recorded.
local function wearing(ns, theme)
    local list = {}
    for _, f in ipairs(wow.all()) do
        if ns.ui.Theme.Applied(f) == theme then list[#list + 1] = f end
    end
    return list
end

scenario("theme_set_restyles_around_a_failing_widget", function()
    local ns = boot(nil)
    local Theme = ns.ui.Theme
    local w = buildAll(ns)
    -- Every bar in the addon, the features' own included, and one bar whose fill refuses its texture, as a part a skin
    -- cannot style would.
    local bars = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") and rawget(f, "status") then bars[#bars + 1] = f end
    end
    local victim = w.combo
    victim.status.SetStatusBarTexture = function() error("broken part") end
    wow.echoErrors = false
    local ok, set = pcall(Theme.Set, "minimal")
    check(ok and set == true and Theme.Current() == "minimal", "Theme.Set goes through: " .. tostring(set))
    check(#wow.errors == 1 and has(wow.errors[1], "broken part"), "the failure reached the error handler: "
        .. table.concat(wow.errors, "; "))
    local flat = 0
    for _, bar in ipairs(bars) do
        local call = lastCall(bar.status, "SetStatusBarTexture")
        if bar ~= victim and call and call[2] == FLAT then flat = flat + 1 end
    end
    check(flat == #bars - 1, "every other bar in the flat look: " .. flat .. "/" .. #bars - 1)
    for name, widget in pairs(w) do
        if widget ~= victim then check(Theme.Applied(widget) == "minimal", name .. " wears minimal") end
    end
    check(Theme.Applied(victim) == nil, "the failing widget wears no theme")
    check(#wearing(ns, "blizzard") == 0, "nothing is left in the old theme")

    -- Still broken: every gate event tries it again, and leaves the others alone.
    local healthy = #w.energy.status.calls
    wow.fire("PLAYER_ENTERING_WORLD")
    check(#wow.errors == 2 and Theme.Applied(victim) == nil, "tried again after the gate's next event")
    check(#w.energy.status.calls == healthy, "a widget in the theme is not restyled again")
    -- Repaired: the next gate event dresses it.
    victim.status.SetStatusBarTexture = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#wow.errors == 2, "no more failures")
    check(Theme.Applied(victim) == "minimal" and lastCall(victim.status, "SetStatusBarTexture")[2] == FLAT,
        "the repaired widget wears minimal")
end)

-- The left edge of a button's icon crop: 0 in the Blizzard theme, 0.08 in minimal, 0.1 in tech.
local function crop(button)
    local call = lastCall(button.icon, "SetTexCoord")
    return call and call[2]
end

scenario("theme_failed_aura_skin_waits_for_the_gate_again", function()
    local ns = boot(nil)
    local Theme = ns.ui.Theme
    local w = buildAll(ns)
    wow.restrict("PvPMatch", true)
    Theme.Set("tech")
    check(crop(w.slot.buttons[1]) == 0 and crop(w.button) == 0.1, "aura buttons wait, others restyle")
    -- The row's first button refuses its swipe, so the skin stops there and the row's last button keeps the old look.
    local row = w.row.buttons
    local victim = row[1].cooldown
    victim.SetDrawSwipe = function() error("broken swipe") end
    wow.echoErrors = false
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    check(#wow.errors == 1 and has(wow.errors[1], "broken swipe"), "one try once the match is over: "
        .. table.concat(wow.errors, "; "))
    check(crop(row[10]) == 0, "the failing row stopped at its first button")
    check(crop(w.slot.buttons[1]) == 0.1 and crop(w.enchant.buttons[1]) == 0.1, "the other aura widgets in tech")
    victim.SetDrawSwipe = nil
    -- Combat: no aura button may be touched; the retry waits for the gate to allow it.
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.fire("PLAYER_ENTERING_WORLD")
    check(crop(row[10]) == 0 and #wow.errors == 1, "no try in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(crop(row[10]) == 0.1 and #wow.errors == 1, "the row restyled after combat")
    check(Theme.Applied(w.row) == "tech" and Theme.Applied(w.slot) == "tech", "both wear tech")
end)

-- A backdrop lays its edge out from the frame's size (Backdrop.lua:226), and a frame hanging from an aura button reads
-- its size secret while auras are secret. A /reload in a PvP match builds and skins the aura buttons before login, when
-- they are still open to the addon but their size is secret: in the game every icon's border threw "arithmetic on
-- local 'width' (a secret number value)". Now the border waits without an error, the rest of the skin lands, and the
-- widget wears the theme once the match is over.
scenario("theme_backdrop_waits_for_a_readable_size", function()
    wow.restrict("PvPMatch", true)
    RogueUIDB = nil
    local ns = wow.load(h.repo)
    wow.fire("ADDON_LOADED", "RogueUI")
    noErrors("skinning aura buttons before login in a match")
    local Theme = ns.ui.Theme
    local icons = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and rawget(f.parent, "buttons") and f.parent.buttons[1] then
            icons[#icons + 1] = f.parent
        end
    end
    check(#icons > 0, "aura icons built before login")
    local button = icons[1].buttons[1]
    check(issecretvalue(button.border:GetWidth()), "the stub reads a secret size inside an aura button now")
    check(crop(button) == 0 and button.border.backdrop == nil, "skinned, the border left for later")
    for _, icon in ipairs(icons) do check(Theme.Applied(icon) == nil, "so the icon wears no theme yet") end
    wow.login()
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    check(button.border.backdrop and button.border.backdrop.edgeFile == "Interface\\Tooltips\\UI-Tooltip-Border",
        "match over: the border's backdrop")
    for _, icon in ipairs(icons) do check(Theme.Applied(icon) == "blizzard", "every icon in the theme") end
end)

-- Layout derived from skins ---------------------------------------------------------------------------------
-- Pip i's left edge and width in a pips row.
local function places(pips)
    local list = {}
    for i = 1, pips.count do
        list[i] = tostring(pips.pips[i]._points[1][4]) .. "+" .. tostring(pips.pips[i].width)
    end
    return table.concat(list, " ")
end

scenario("theme_pips_spacing_follows_every_switch", function()
    local ns = boot(nil)
    local ui = ns.ui
    -- The themes' spacings differ, so a row that kept the last one would show.
    local fresh = {}
    for _, theme in ipairs(ui.Theme.Names()) do
        ui.Theme.Set(theme)
        fresh[theme] = places(BUILD.pips(ui))
    end
    check(fresh.minimal ~= fresh.blizzard and fresh.minimal ~= fresh.tech, "minimal spaces pips its own way")
    for _, themes in ipairs(orders(ui.Theme.Names())) do
        ui.Theme.Set(themes[1])
        local pips = BUILD.pips(ui)
        for i = 2, #themes + 1 do
            local theme = themes[(i - 1) % #themes + 1]
            ui.Theme.Set(theme)
            check(places(pips) == fresh[theme], table.concat(themes, ">") .. ": pips in " .. theme .. " at "
                .. places(pips) .. ", built there at " .. fresh[theme])
            pips:SetSize(100, 8)
            check(places(pips) == fresh[theme], "a resize keeps the theme's spacing")
        end
    end
    noErrors("switching pips through every order")
end)

scenario("theme_restyled_widgets_look_built_in_the_theme", function()
    local ns = boot(nil)
    local ui = ns.ui
    for _, themes in ipairs(orders(ui.Theme.Names())) do
        ui.Theme.Set(themes[1])
        local subjects = buildAll(ns)
        for i = 2, #themes + 1 do
            local theme = themes[(i - 1) % #themes + 1]
            ui.Theme.Set(theme)
            local fresh = buildAll(ns)
            local unlike = {}
            for name, widget in pairs(subjects) do
                local diff = difference(look(widget), look(fresh[name]))
                if diff then unlike[#unlike + 1] = name .. diff end
            end
            check(#unlike == 0, table.concat(themes, ">") .. ": restyled into " .. theme .. ", unlike built in it: "
                .. table.concat(unlike, "\n    "))
            for name, widget in pairs(subjects) do check(ui.Theme.Applied(widget) == theme, name .. " wears " .. theme) end
        end
    end
    noErrors("restyling every widget through every order")
end)
