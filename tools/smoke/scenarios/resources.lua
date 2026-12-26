-- Scenarios for features/resources and the combat mark of features/combat-indicator; the rest of Sap Helper has its
-- own in cant-sap.lua.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local overlayOf = h.overlayOf

local THEMES = { "blizzard", "minimal", "tech" }
local EASE, NOW = Enum.StatusBarInterpolation.ExponentialEaseOut, Enum.StatusBarInterpolation.Immediate
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local COSTS = { 25, 35, 40, 60 }
-- The default sizes (h.defaults): the width, a combo point's side, the health bar's height and the energy bar's, and
-- the stack of all three under the character, two pixels apart; the x of the points on their own.
local WIDTH, PIP, HEALTH, ENERGY = h.defaults.width, h.defaults.comboSize, h.defaults.healthHeight, h.defaults.height
local SOLO_X = h.defaults.soloX
local STACK = PIP + 2 + HEALTH + 2 + ENERGY

local function findAll(pred)
    local list = {}
    for _, f in ipairs(wow.all()) do if pred(f) then list[#list + 1] = f end end
    return list
end
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
local function count(set)
    local n = 0
    for _ in pairs(set or {}) do n = n + 1 end
    return n
end
-- The energy's frame is the frame resources puts at the top of the column, the one that holds the health bar; the bar
-- is the bar in it, and the pips are the one pips row in the addon, so other features' widgets do not get in the way.
local function resourcesWidgets()
    local holder
    for _, health in ipairs(findAll(function(f) return rawget(f, "kind") == "health" end)) do
        local at = health.parent and health.parent.parent
        if at and (at == h.column() or at == h.box("resources")) then holder = health.parent end
    end
    local bar
    for _, child in ipairs(holder and holder.children or {}) do
        if rawget(child, "kind") == "energy" then bar = child end
    end
    -- Two rows of points: the one under the character first, then the one on the target's plate.
    local pipsList = findAll(function(f) return rawget(f, "pips") and rawget(f, "spacing") end)
    check(bar and bar.kind == "energy" and #pipsList == 2,
        "the energy's frame with its bar, and two pips rows, got " .. #pipsList .. " rows")
    return holder, bar, pipsList[1], pipsList[2]
end
local function healthBar(token) return wow.plates[token].UnitFrame.HealthBarsContainer.healthBar end
local function castArea(token) return wow.plates[token].UnitFrame.CastBarsContainer end
local function setCombo(points)
    wow.combo = points
    wow.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end

-- Effects: every animation group under each pip, with how often it played; then which pips played which groups since.
local function groupsUnder(frame, into)
    into = into or {}
    for _, child in ipairs(frame.children) do
        if child.objType == "AnimationGroup" then into[child] = child.plays or 0 end
        groupsUnder(child, into)
    end
    return into
end
local function snapshot(pips)
    local taken = {}
    for i, pip in ipairs(pips.pips) do taken[i] = groupsUnder(pip) end
    return taken
end
local function playedSince(pips, taken)
    local played = {}
    for i, pip in ipairs(pips.pips) do
        for group, plays in pairs(groupsUnder(pip)) do
            if plays > ((taken[i] or {})[group] or 0) then
                played[i] = played[i] or {}
                played[i][group] = true
            end
        end
    end
    return played
end
local function which(played)
    local list = {}
    for i in pairs(played) do list[#list + 1] = i end
    table.sort(list)
    return table.concat(list, ",")
end

scenario("resources_default", function()
    boot(nil)
    local holder, bar, pips = resourcesWidgets()
    local health = findAll(function(f) return rawget(f, "kind") == "health" end)[1]
    local saved = UltimateRogueUIDB.features.resources
    check(saved.comboSize == PIP and saved.healthHeight == HEALTH and saved.height == ENERGY, "the default sizes")
    check(holder.width == WIDTH and holder.height == STACK, "compact stack")
    local x, y = wow.rect(holder)
    check(holder.parent == h.column() and holder.shown and x == 683 - WIDTH / 2 and y + STACK == 384 - 104,
        "the energy's frame at the top of the column, under the character")
    -- From the top: the points, health, the energy; health and energy the same size.
    for _, row in ipairs({ { pips, ENERGY + 2 + HEALTH + 2, PIP }, { health, ENERGY + 2, HEALTH }, { bar, 0, ENERGY } }) do
        local l, b, w, height = wow.rect(row[1])
        check(row[1].shown and row[1].parent == holder and l == x and b == y + row[2] and w == WIDTH and height == row[3],
            "full width rows with two pixel gaps")
    end
    for i, pip in ipairs(pips.pips) do
        local l, _, w = wow.rect(pip)
        check(l == x + (i - 1) * (WIDTH - PIP) / 4 and w == PIP, "even spacing to the edges, pip " .. i)
    end
    check(#bar.marks == 0, "no cost marks unless asked for")
    check(bar.text and bar.text.shown and issecretvalue(bar.text.text), "energy number shows the secret energy")
    check(issecretvalue(bar.status.value) and issecretvalue(bar.status.max) and bar.status.min == 0, "secret energy and max go to the bar")
    check(bar.status.interpolation == EASE, "the energy eases to each value")
    check(bar.clip.shown and bar.sheen.loop.playing, "a sheen glides in the fill")
    check(pips.pips[1].bar.value == 0, "no combo points yet")
    setCombo(wow.secret("cp"))
    check(issecretvalue(pips.pips[5].bar.value), "secret combo points reach every pip")
    wow.combo = 3
    wow.fire("COMBO_TARGET_CHANGED")
    check(pips.pips[2].bar.value == 3, "combo target change refreshes")
    noErrors("default resources")
end)

-- Every subset collapses to just its visible rows, including points whose energy bar has gone.
for _, only in ipairs({ "health", "energy", "combo", "none" }) do
    scenario("resources_only_" .. only, function()
        local ns = boot(nil)
        local holder, bar, pips = resourcesWidgets()
        local health = findAll(function(f) return rawget(f, "kind") == "health" end)[1]
        ns.ui.anchors.SetLocked(false)
        for _, key in ipairs({ "health", "energy", "combo" }) do
            if only ~= key then ns.platform.SetOption("resources", key, "hidden") end
        end
        check(health:IsVisible() == (only == "health") and bar:IsVisible() == (only == "energy")
            and pips:IsVisible() == (only == "combo"), "only " .. only .. " visible")
        check(holder.shown == (only ~= "none") and not overlayOf(holder), "no mover of its own")
        check((ns.ui.anchors.Column.Parts().resources == holder) == (only ~= "none"), "an empty stack leaves the column")
        if only ~= "none" then
            check(holder.width == WIDTH and holder.height == ({ health = HEALTH, energy = ENERGY, combo = PIP })[only],
                "no space reserved")
        end
        if only == "combo" then
            ns.platform.SetOption("resources", "comboOffset", { x = 5, y = -10 })
            local x, y = pips:GetCenter()
            check(x == 683 and y == 384 - 104 - PIP / 2 and holder.height == PIP and holder.width == WIDTH,
                "solo points on the screen: a saved offset leaves them in place")
        end
        noErrors("only " .. only)
    end)
end

scenario("resources_health_events", function()
    local ns = boot(nil)
    local health = findAll(function(f) return rawget(f, "kind") == "health" end)[1]
    check(issecretvalue(health.status.value) and issecretvalue(health.status.max), "health set on login")
    ns.platform.SetOption("resources", "healthText", true)
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(health) == theme, "health wears " .. theme)
        wow.combat = true
        local value, cap = wow.secret("new health"), wow.secret("new maximum")
        UnitHealth = function(unit) check(unit == "player", "player health"); return value end
        UnitHealthMax = function(unit) check(unit == "player", "player cap"); return cap end
        wow.fire("UNIT_HEALTH", "player")
        check(rawequal(health.status.value, value) and health.text.shown and issecretvalue(health.text.text)
            and rawget(health.text.text, "label") == "formatted %.0f%%", "secret health reaches the bar, its percent the text")
        cap = wow.secret("changed cap")
        wow.fire("UNIT_MAXHEALTH", "player")
        check(rawequal(health.status.max, cap), "new secret maximum reaches the bar")
        wow.combat = false
    end
    ns.platform.SetOption("resources", "healthText", false)
    check(not health.text.shown, "health value off")
    noErrors("health events")
end)

scenario("resources_migrate_defaults", function()
    local old = { width = 180, layout = { point = { "CENTER", "UIParent", "CENTER", 0, -88 } } }
    boot({ version = 5, features = { resources = old } })
    check(old.width == WIDTH and old.layout == nil and UltimateRogueUIDB.columnWidth == nil and old.health == "screen",
        "compact upgraded defaults, at the top of the column")
end)

scenario("resources_migrate_custom", function()
    local old = { width = 235, height = 22, comboSize = 20, energy = "plate", combo = "plate-bottom", text = false,
        layout = { point = { "CENTER", "UIParent", "CENTER", 48, -88 } }, comboOffset = { x = 0, y = -7 } }
    boot({ version = 5, features = { resources = old } })
    local holder = resourcesWidgets()
    check(holder.width == 235 and holder.height == HEALTH and holder.parent == h.column() and old.width == 235
        and UltimateRogueUIDB.features.trackers.width == 235 and UltimateRogueUIDB.columnWidth == nil,
        "health stays at the top of the column, the old width the resources' and the timers'")
    check(old.height == 22 and old.comboSize == 20 and not old.text and old.comboOffset.y == -7
        and old.energy == "plate" and old.combo == "hidden" and old.comboPlate == "below",
        "custom values survive, the points below the plate as the plate's row (migration 17)")
end)

-- Migration 17: points saved above or below the target's plate keep that place as the plate's row and leave the
-- character's; every other place stays, with no row on the plate.
for _, case in ipairs({
    { "plate-top", "hidden", "above" }, { "plate-bottom", "hidden", "below" },
    { "with-energy", "with-energy", "none" }, { "separate", "separate", "none" }, { "hidden", "hidden", "none" },
}) do
    scenario("resources_migrate_combo_" .. case[1], function()
        boot({ version = 16, features = { resources = { combo = case[1], comboOffset = { x = 3, y = -4 } } } })
        local saved = UltimateRogueUIDB.features.resources
        check(UltimateRogueUIDB.version >= 17 and saved.combo == case[2] and saved.comboPlate == case[3]
            and saved.comboOffset.x == 3 and saved.comboOffset.y == -4,
            case[1] .. ": " .. tostring(saved.combo) .. " and " .. tostring(saved.comboPlate))
        noErrors("migrating " .. case[1])
    end)
end

-- The stray ticks were cost marks on a fixed 100 while the bar ran to the real cap, drawn through the text; the text
-- sat on a 1px frame, half a pixel off. Now: no marks unless asked, notches on the bar's own range at the top edge,
-- and one text on the bar's centre in the theme's outlined font.
for _, theme in ipairs(THEMES) do
    scenario("resources_text_and_marks_" .. theme, function()
        -- A player who had the old marks on: that key is no option now, so the bar starts clean.
        local ns = boot({ version = 1, theme = theme, locked = true, features = { resources = { marks = true, comboHeight = 8 } } })
        local p = ns.platform
        local holder, bar = resourcesWidgets()
        check(#bar.marks == 0, "the old marks key shows no marks")
        check(UltimateRogueUIDB.features.resources.comboSize == PIP, "the pip size starts from its default")
        local text = bar.text
        local tp = text._points[1]
        check(#text._points == 1 and tp[1] == "CENTER" and tp[2] == bar and tp[3] == "CENTER" and not tp[4] and not tp[5],
            "the text on the bar's own centre, no offset")
        check(text.parent == bar.border and lastCall(text, "SetJustifyH")[2] == "CENTER", "centred over the border")
        check(lastCall(text, "SetWordWrap")[2] == false, "one line")
        check(text.fontObject == "TextStatusBarText" or (text.font and text.font[3] == "OUTLINE"),
            "an outlined status bar font: " .. tostring(text.fontObject))
        local labels = findAll(function(f) return rawget(f, "palette") and f.parent == bar end)
        check(#labels == 0, "no second number over the bar")

        -- The marks stand at what the abilities the player knows cost: Slice and Dice, Eviscerate, Sinister Strike, Backstab.
        for id, cost in pairs({ [5171] = 25, [2098] = 35, [1752] = 40, [53] = 60 }) do
            wow.known[id], wow.costs[id] = true, cost
        end
        p.SetOption("resources", "costMarks", true)
        check(#bar.marks == 4, "four cost marks")
        for i, mark in ipairs(bar.marks) do
            local track = bar.tracks[i]
            check(mark.shown and track.value == COSTS[i], "mark " .. i .. " at " .. COSTS[i])
            check(rawequal(track.max, bar.status.max) and track.min == 0, "mark " .. i .. " on the bar's own range")
            local mp = mark._points[1]
            check(mp[1] == "TOP" and mp[2] == track.fill and mp[3] == "TOPRIGHT", "mark " .. i .. " hangs from the top edge")
            check(mark.width <= 2 and mark.height <= 5, "mark " .. i .. " is a short notch, clear of the text: "
                .. mark.width .. "x" .. mark.height)
        end
        wow.fire("UNIT_MAXPOWER", "player", "ENERGY")
        check(rawequal(bar.tracks[3].max, bar.status.max), "a new cap moves the marks with the fill")
        p.SetOption("resources", "costMarks", false)
        for i = 1, 4 do check(not bar.marks[i].shown, "marks off") end
        p.SetOption("resources", "text", false)
        check(not text.shown, "energy number hidden")
        noErrors("text and marks")
    end)
end

-- Blizzard and Minimal draw round pips, Tech square ones; a pip is a square box either way, masked to a circle when
-- round, through every theme switch.
scenario("resources_pip_shapes", function()
    local ns = boot(nil)
    local _, _, pips = resourcesWidgets()
    local SHAPE = { blizzard = "round", minimal = "round", tech = "square" }
    for _, theme in ipairs({ "blizzard", "tech", "minimal", "tech", "blizzard", "minimal" }) do
        ns.ui.Theme.Set(theme)
        check(pips.shape == SHAPE[theme], theme .. " draws " .. SHAPE[theme] .. " pips")
        for i, pip in ipairs(pips.pips) do
            local fill = pip.bar:GetStatusBarTexture()
            check(pip.width == PIP and pip.height == PIP, theme .. ": pip " .. i .. " is a square box, its default size")
            check(lastCall(pip.bar, "SetOrientation")[2] == "VERTICAL", "pip " .. i .. " fills from the bottom")
            if SHAPE[theme] == "round" then
                check(count(pip.background.masks) == 1 and pip.background.masks[pip.backMask], theme .. ": round socket " .. i)
                check(count(fill.masks) == 1 and fill.masks[pip.fillMask], theme .. ": round fill " .. i)
                check(pip.backMask.texture == CIRCLE and pip.fillMask.texture == CIRCLE, "masked to a circle")
            else
                check(count(pip.background.masks) == 0 and count(fill.masks) == 0, theme .. ": square pip " .. i .. ", no mask")
            end
        end
    end
    ns.ui.Theme.Set("blizzard")
    local pip = pips.pips[1]
    check(pip.background.texture == "atlas:uf-roguecp-bg-dis" and lastCall(pip.bar, "SetStatusBarTexture")[2] == "uf-roguecp-icon-red",
        "blizzard: the client's rogue socket and gem")
    noErrors("pip shapes")
end)

-- A readable gain plays each new pip's effect along the change, a spend each emptied pip's own; the fill
-- switches on, never eased, as the client's ease left pips part full. A new target, a secret count or animations off play nothing.
for _, theme in ipairs(THEMES) do
    scenario("resources_pip_fill_animation_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local Theme = ns.ui.Theme
        local _, bar, pips = resourcesWidgets()
        local taken = snapshot(pips)
        setCombo(1)
        check(which(playedSince(pips, taken)) == "1", "the first point plays at once")
        check(pips.pips[1].bar.interpolation == NOW, "the fill switches on, never eased")

        taken = snapshot(pips)
        setCombo(3)
        check(which(playedSince(pips, taken)) == "2", "point 2 plays at once, point 3 waits its turn")
        wow.advance(0.5)
        local gained = playedSince(pips, taken)
        check(which(gained) == "2,3", "points 2 and 3 played: " .. which(gained))

        taken = snapshot(pips)
        setCombo(1)
        check(which(playedSince(pips, taken)) == "3", "spending starts from the last point")
        wow.advance(0.5)
        local spent = playedSince(pips, taken)
        check(which(spent) == "2,3", "points 3 and 2 spent: " .. which(spent))
        for group in pairs(spent[2]) do check(not gained[2][group], "spending plays an effect of its own") end

        taken = snapshot(pips)
        wow.combo = 4
        wow.fire("PLAYER_TARGET_CHANGED")
        wow.advance(0.5)
        check(which(playedSince(pips, taken)) == "" and pips.pips[4].bar.value == 4, "a new target's points show with no effect")
        check(pips.pips[4].bar.interpolation == NOW, "and at once")

        taken = snapshot(pips)
        setCombo(wow.secret("cp"))
        setCombo(5)
        wow.advance(0.5)
        check(which(playedSince(pips, taken)) == "" and pips.pips[5].bar.value == 5, "no effect from or to a secret count")

        Theme.SetAnimated(false)
        check(not Theme.Animated() and UltimateRogueUIDB.animations[theme] == false, "animations off, saved for " .. theme)
        check(not bar.clip.shown, "animations off: no sheen")
        taken = snapshot(pips)
        setCombo(2)
        wow.advance(0.5)
        check(which(playedSince(pips, taken)) == "", "animations off: no effects")
        check(pips.pips[3].bar.interpolation == NOW, "animations off: the fill switches at once")
        wow.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
        check(bar.status.interpolation == NOW, "animations off: the energy jumps")
        local other = theme == "tech" and "minimal" or "tech"
        Theme.Set(other)
        check(Theme.Animated() and bar.clip.shown, other .. " still animates")
        Theme.Set(theme)
        check(not Theme.Animated() and not bar.clip.shown, theme .. " is still off")
        Theme.SetAnimated(true)
        check(UltimateRogueUIDB.animations[theme] == nil and bar.clip.shown, "back on")
        taken = snapshot(pips)
        setCombo(3)
        check(which(playedSince(pips, taken)) == "3", "back on: effects again")
        noErrors("pip fill animation in " .. theme)
    end)
end

-- An effect waiting its turn plays only in the theme that asked for it.
scenario("resources_pip_effect_waits_for_its_theme", function()
    local ns = boot(nil)
    local _, _, pips = resourcesWidgets()
    local taken = snapshot(pips)
    setCombo(2)
    ns.ui.Theme.Set("tech")
    wow.advance(0.5)
    check(which(playedSince(pips, taken)) == "1", "point 2's blizzard effect dropped with the theme")
    noErrors("effect across a theme switch")
end)

-- A count that comes at once, on a target change or a combo target change, lands every pip on it fully drawn, even
-- while a gain or a spend still eases toward the same count; the effects still waiting their turn do not play. A row
-- hidden in the middle of a fill draws the count it holds once back. The owner's two pips stayed three quarters full
-- with nobody targeted (2026-12-18).
local function drawnAt(rows, points)
    for _, row in ipairs(rows) do
        for i, pip in ipairs(row.pips) do
            if not rawequal(pip.bar:GetInterpolatedValue(), points) then return false, i end
        end
    end
    return true
end
for _, theme in ipairs(THEMES) do
    scenario("resources_pips_land_on_an_instant_count_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local _, _, pips, platePips = resourcesWidgets()
        -- The row on the target's plate stays hidden here, and an instant count lands it too.
        local rows = { pips, platePips }
        local function lands(points, what)
            local ok, i = drawnAt(rows, points)
            check(ok, what .. ": pip " .. tostring(i) .. " drawn at " .. points .. " at once")
            wow.advance(1)
            ok, i = drawnAt(rows, points)
            check(ok, what .. ": pip " .. tostring(i) .. " still at " .. points .. " a second on")
        end

        setCombo(2)
        wow.advance(1)
        check(drawnAt({ pips }, 2), "two points drawn once the fill ends")
        setCombo(0)
        wow.combo = 0
        wow.fire("COMBO_TARGET_CHANGED")
        lands(0, "a spend, then the combo target change")

        setCombo(2)
        wow.advance(1)
        setCombo(0)
        wow.fire("PLAYER_TARGET_CHANGED")
        lands(0, "a spend, then the target lost")

        setCombo(1)
        wow.fire("COMBO_TARGET_CHANGED")
        lands(1, "the first point on a new target")

        setCombo(3)
        wow.fire("PLAYER_TARGET_CHANGED")
        lands(3, "a gain, then a target with the same points")

        wow.combo = 0
        wow.fire("PLAYER_TARGET_CHANGED")
        wow.advance(1)
        local taken = snapshot(pips)
        setCombo(3)
        wow.combo = 0
        wow.fire("PLAYER_TARGET_CHANGED")
        wow.advance(1)
        local played = which(playedSince(pips, taken))
        check(played == "1", "only the first point's effect played before the target went: " .. played)
        lands(0, "a gain, then the target lost")

        setCombo(2)
        ns.platform.SetOption("resources", "combo", "hidden")
        wow.advance(1)
        ns.platform.SetOption("resources", "combo", "with-energy")
        check(pips:IsVisible(), "the row is back")
        wow.advance(1)
        check(drawnAt({ pips }, 2), "a row hidden in the middle of a fill draws its count once back")
        noErrors("pips land on an instant count in " .. theme)
    end)
end

-- A fill that stops short ends on its count: the combo event comes again with the count unchanged in the middle of a
-- gain, and every pip still lands full. Four pips stayed seven tenths full on the owner's screen (2026-12-20).
for _, theme in ipairs(THEMES) do
    scenario("resources_a_stopped_fill_ends_on_its_count_" .. theme, function()
        boot({ version = 1, theme = theme, locked = true, features = {} })
        local _, _, pips = resourcesWidgets()
        setCombo(4)
        wow.advance(0.1)
        setCombo(4)
        wow.advance(1)
        local ok, i = drawnAt({ pips }, 4)
        check(ok, "pip " .. tostring(i) .. " drawn at 4 a second after the repeat")
        noErrors("a stopped fill in " .. theme)
    end)
end

-- /uri probe tells whether an Immediate value a bar already eases toward ends the ease on this client, and the combo
-- points the player holds apart from the target.
scenario("resources_probe_tells_how_an_ease_ends", function()
    boot(nil)
    SlashCmdList.ULTIMATEROGUEUI("probe")
    local lines = table.concat(UltimateRogueUIDB.probe.rest, "\n")
    check(lines:find("StatusBar Immediate to its own target: drawn 0, easing false, after SetToTargetValue 1", 1, true),
        "the stub's ease stops where it stands, and SetToTargetValue ends it")
    check(lines:find("combo UnitPower: ", 1, true), "the player's own combo points")
    noErrors("the ease probe")
end)

-- The combo animation the player picks: every choice the option offers plays on a gain and, with an effect of its own,
-- on a spend, in every theme; each choice but the theme's own draws something other than the theme's effect and other
-- than every other choice; None plays nothing.
local function comboChoices(ns)
    for _, feature in ipairs(ns.platform.Features()) do
        if feature.id == "resources" then
            for _, option in ipairs(feature.options) do
                if option.key == "comboEffect" then
                    local list = {}
                    for i, v in ipairs(option.values) do list[i] = v.value end
                    return list
                end
            end
        end
    end
end
-- What a set of animation groups does, as text: each animation's kind and the calls that set it up, a target by its
-- type. Two effects that move the same way read the same, whichever objects they play on.
local function motion(groups)
    local lines = {}
    for group in pairs(groups or {}) do
        for _, anim in ipairs(group.children) do
            local parts = { anim.animType }
            for _, call in ipairs(anim.calls) do
                local args = {}
                for i = 2, #call do
                    local v = call[i]
                    args[#args + 1] = type(v) == "table" and tostring(v.objType) or tostring(v)
                end
                parts[#parts + 1] = call[1] .. "(" .. table.concat(args, ",") .. ")"
            end
            lines[#lines + 1] = table.concat(parts, " ")
        end
    end
    table.sort(lines)
    return table.concat(lines, "; ")
end
for _, theme in ipairs(THEMES) do
    scenario("resources_combo_animation_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local p = ns.platform
        local _, _, pips = resourcesWidgets()
        local choices = comboChoices(ns)
        check(choices and choices[1] == "theme" and UltimateRogueUIDB.features.resources.comboEffect == "theme",
            "the theme's own animation comes first and by default")
        local seen = {}
        for _, choice in ipairs(choices) do
            p.SetOption("resources", "comboEffect", choice)
            wow.combo = 0
            wow.fire("PLAYER_TARGET_CHANGED")
            local taken = snapshot(pips)
            setCombo(1)
            local gained = playedSince(pips, taken)
            taken = snapshot(pips)
            setCombo(0)
            local spent = playedSince(pips, taken)
            if choice == "none" then
                check(which(gained) == "" and which(spent) == "", theme .. ": None plays nothing")
            else
                check(which(gained) == "1" and which(spent) == "1", theme .. " " .. choice .. ": plays on gain and spend")
                local gain, spend = motion(gained[1]), motion(spent[1])
                check(gain ~= spend, theme .. " " .. choice .. ": spending plays an effect of its own")
                for _, move in ipairs({ gain, spend }) do
                    check(seen[move] == nil, theme .. " " .. choice .. ": moves the same as " .. tostring(seen[move]))
                    seen[move] = choice
                end
            end
        end
        -- The widget's own effects work in any theme: one waiting its turn still plays after a theme switch.
        p.SetOption("resources", "comboEffect", "sparks")
        wow.combo = 0
        wow.fire("PLAYER_TARGET_CHANGED")
        local taken = snapshot(pips)
        setCombo(3)
        ns.ui.Theme.Set(theme == "tech" and "blizzard" or "tech")
        wow.advance(0.5)
        check(which(playedSince(pips, taken)) == "1,2,3", "sparks play on through a theme switch")
        noErrors("combo animations in " .. theme)
    end)
end

-- An unknown animation fails where it is asked for, and leaves the one in use.
scenario("resources_combo_animation_unknown", function()
    boot(nil)
    local _, _, pips = resourcesWidgets()
    check(throws(pips.SetEffect, pips, "confetti"), "an unknown animation errors")
    local taken = snapshot(pips)
    setCombo(1)
    check(which(playedSince(pips, taken)) == "1", "the theme's own still plays")
    noErrors("unknown animation")
end)

-- The full glow: lit on every pip while the count stands at the last pip, dark below it, through a StatusBar per pip
-- from count-1 to count, so a secret count lights it without Lua comparing; it breathes while the theme animates.
local function glowLit(pips)
    if not (pips.ready.shown and pips.shown) then return false end
    for i = 1, pips.count do
        local full = pips.pips[i].full
        if not (full.shown and full.parent == pips.ready and full.min == pips.count - 1 and full.max == pips.count) then
            return false
        end
        -- The client clamps a value past the top to a full bar.
        if full.value < full.max then return false end
    end
    return true
end
scenario("resources_full_combo_glow", function()
    local ns = boot(nil)
    local p = ns.platform
    local _, _, pips = resourcesWidgets()
    check(UltimateRogueUIDB.features.resources.comboFullGlow == true and pips.ready.shown, "the full glow is on by default")
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        setCombo(4)
        check(not glowLit(pips), theme .. ": four points, no glow")
        setCombo(5)
        check(glowLit(pips) and pips.ready.pulse.playing, theme .. ": five points, the row glows and breathes")
        setCombo(2)
        check(not glowLit(pips), theme .. ": spent, the glow leaves")
    end
    setCombo(wow.secret("cp"))
    for i = 1, 5 do
        local full = pips.pips[i].full
        check(issecretvalue(full.value) and full.min == 4 and full.max == 5, "a secret count reaches the glow of pip " .. i)
    end
    setCombo(5)
    ns.ui.Theme.SetAnimated(false)
    check(glowLit(pips) and not pips.ready.pulse.playing, "animations off: the glow stays lit, still")
    ns.ui.Theme.SetAnimated(true)
    check(pips.ready.pulse.playing, "animations on: it breathes again")
    p.SetOption("resources", "comboFullGlow", false)
    check(not pips.ready.shown and not pips.ready.pulse.playing, "turned off: no glow at five points")
    p.SetOption("resources", "comboFullGlow", true)
    check(glowLit(pips), "turned on again")
    pips:SetCount(4)
    check(glowLit(pips) and not pips.pips[5].full.shown, "four pips: five points still fill the last one")
    setCombo(3)
    check(not glowLit(pips), "four pips: three points, no glow")
    noErrors("full combo glow")
end)

-- On a plate with secret geometry every animation and the full glow play without reading or passing a secret size.
scenario("resources_combo_animation_on_secret_plate", function()
    local ns = boot(nil)
    local p = ns.platform
    local _, _, _, pips = resourcesWidgets()
    wow.plates.nameplate1 = wow.blizzardPlate({ secret = true })
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    p.SetOption("resources", "comboPlate", "above")
    wow.fire("PLAYER_TARGET_CHANGED")
    check(pips.parent == wow.plates.nameplate1 and issecretvalue(pips.pips[1]:GetWidth()), "the pips read secret sizes")
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        for _, choice in ipairs(comboChoices(ns)) do
            p.SetOption("resources", "comboEffect", choice)
            local taken = snapshot(pips)
            setCombo(1)
            setCombo(5)
            wow.advance(0.5)
            setCombo(0)
            wow.advance(0.5)
            local played = which(playedSince(pips, taken))
            check(played == (choice == "none" and "" or "1,2,3,4,5"), theme .. " " .. choice .. " on the plate: " .. played)
        end
    end
    wow.combat = true
    setCombo(wow.secret("cp"))
    check(issecretvalue(pips.pips[5].full.value), "a secret count in combat reaches the glow")
    noErrors("animations on a secret plate")
end)

-- The energy, its cap and every value derived from them stay the client's: nothing reads, compares or prints them.
scenario("resources_energy_stays_secret", function()
    local energy, cap = wow.secret("energy"), wow.secret("maxEnergy")
    UnitPower = function() return energy end
    UnitPowerMax = function() return cap end
    local ns = boot(nil)
    local p = ns.platform
    local _, bar = resourcesWidgets()
    p.SetOption("resources", "costMarks", true)
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        for _, on in ipairs({ false, true }) do
            ns.ui.Theme.SetAnimated(on)
            wow.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
            wow.fire("UNIT_MAXPOWER", "player", "ENERGY")
            wow.advance(0.1)
        end
    end
    p.SetOption("resources", "width", 240)
    p.SetOption("resources", "height", 22)
    p.SetOption("resources", "text", false)
    p.SetOption("resources", "text", true)
    check(rawequal(bar.status.value, energy) and rawequal(bar.text.text, energy), "the client's energy, untouched")
    check(rawequal(bar.status.max, cap), "the client's cap, untouched")
    for i, track in ipairs(bar.tracks) do check(rawequal(track.max, cap), "mark " .. i .. " on the client's cap") end
    noErrors("secret energy")
end)

-- Every energy x combo placement: where the energy's frame goes, and where the pips go: the top or bottom of the
-- energy's frame, a frame of their own on the screen, and the plate's own row above the target's plate or under its
-- cast bar. Under the plate the pips come first and the energy under them. Each row: energy, combo, comboPlate, the
-- energy's place, the place of the row checked.
local EXPECT = {
    { "screen", "with-energy", "none", "screen", "top" },
    { "screen", "below-energy", "none", "screen", "bottom" },
    { "screen", "separate", "none", "screen", "screen" },
    { "screen", "hidden", "above", "screen", "TOP" },
    { "screen", "hidden", "below", "screen", "BOTTOM" },
    { "plate", "with-energy", "none", "plate", "top" },
    { "plate", "below-energy", "none", "plate", "bottom" },
    { "plate", "separate", "none", "plate", "screen" },
    { "plate", "hidden", "above", "plate", "TOP" },
    { "plate", "hidden", "below", "plate", "BOTTOM" },
}

scenario("resources_placements", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, bar, screenPips, platePips = resourcesWidgets()
    local health = findAll(function(f) return rawget(f, "kind") == "health" end)[1]
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    ns.ui.anchors.SetLocked(false)
    local plate, hb, cast = wow.plates.nameplate1, healthBar("nameplate1"), castArea("nameplate1")
    for _, theme in ipairs(THEMES) do
        ns.ui.Theme.Set(theme)
        for _, row in ipairs(EXPECT) do
            local name = theme .. " " .. row[1] .. "/" .. row[2] .. "/" .. row[3]
            p.SetOption("resources", "energy", row[1])
            p.SetOption("resources", "combo", row[2])
            p.SetOption("resources", "comboPlate", row[3])
            local e = { row[1], row[2], row[4], row[5] }
            local pips = row[3] == "none" and screenPips or platePips
            holder = bar.parent
            local hp = holder._points[1]
            if e[3] == "plate" then
                local above = e[4] == "BOTTOM" and pips or cast
                check(holder.parent == plate and hp[1] == "TOP" and hp[2] == above and hp[3] == "BOTTOM" and hp[5] == -2,
                    name .. ": energy under the cast bar, or under the pips there, got " .. tostring(hp[1]) .. " " .. tostring(hp[5]))
                check(not overlayOf(holder) or not overlayOf(holder).shown, name .. ": no overlay on a plate")
            else
                check(holder.parent == h.box("resources") and hp[1] == "TOP" and not overlayOf(holder),
                    name .. ": energy in the column, unlocked in its box")
            end
            check(holder.shown and pips.shown, name .. ": both shown")
            local inside = e[4] == "top" or e[4] == "bottom"
            check(holder.height == ENERGY + (inside and 2 + PIP or 0) + (e[3] == "screen" and 2 + HEALTH or 0),
                name .. ": the frame fits what it holds: " .. holder.height)
            check(pips.height == PIP and pips.width == WIDTH, name .. ": the pips keep their size")
            local pp, bp = pips._points[1], bar._points[1]
            if inside then
                -- Over the bars on the screen: the points over the health, which stands over the energy.
                local above, below = pips, e[3] == "screen" and health or bar
                if e[4] == "bottom" then above, below = bar, pips end
                local _, y = wow.rect(above)
                local _, bottom, _, height = wow.rect(below)
                check(pips.parent == holder and y == bottom + height + 2, name .. ": rows in order")
                check(not overlayOf(pips) or not overlayOf(pips).shown, name .. ": no pips overlay")
            elseif e[4] == "screen" then
                check(pips.parent == UIParent and pp[1] == "CENTER" and pp[4] == SOLO_X and pp[5] == -88,
                    name .. ": pips on their own, left of the energy")
                check(overlayOf(pips).shown and overlayOf(pips).title.text == "Combo Points", name .. ": pips overlay")
                check(bp[1] == "TOP" and bp[2] == holder, name .. ": the bar leads its frame")
            elseif e[4] == "TOP" then
                check(pips.parent == plate and #pips._points == 1 and pp[1] == "BOTTOM" and pp[2] == hb and pp[3] == "TOP"
                    and pp[5] == 2, name .. ": pips above the plate")
                check(not overlayOf(pips), name .. ": the plate's row never takes a mover")
            else
                check(pips.parent == plate and #pips._points == 1 and pp[1] == "TOP" and pp[2] == cast and pp[3] == "BOTTOM"
                    and pp[5] == -2, name .. ": pips under the cast bar")
                check(not overlayOf(pips), name .. ": the plate's row never takes a mover")
            end
        end
    end

    -- Both rows at once: the points over the bars on the screen and the plate's row under its cast bar.
    p.SetOption("resources", "energy", "screen")
    p.SetOption("resources", "combo", "with-energy")
    p.SetOption("resources", "comboPlate", "below")
    holder = bar.parent
    check(screenPips.shown and screenPips.parent == holder and platePips.shown and platePips.parent == plate
        and platePips._points[1][2] == cast, "both rows at once: over the bars and under the cast bar")
    check(platePips.pipSize == screenPips.pipSize and platePips.effect == screenPips.effect
        and platePips.fullGlow == screenPips.fullGlow, "the same size and look")
    -- Locked, out of test mode, so the screen's row counts the player's points, not its sample.
    ns.ui.anchors.SetLocked(true)
    setCombo(4)
    check(screenPips.pips[4].bar.value == 4 and platePips.pips[4].bar.value == 4, "both count the same points")
    ns.ui.anchors.SetLocked(false)
    -- Energy and pips both on the plate follow the target, and hide without one.
    local pips = platePips
    p.SetOption("resources", "energy", "plate")
    p.SetOption("resources", "combo", "hidden")
    p.SetOption("resources", "comboPlate", "above")
    holder = bar.parent
    wow.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not holder.shown and not pips.shown, "no target: plate frames hidden")
    wow.plates.nameplate2 = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.target = "nameplate2"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(holder.shown and holder.parent == wow.plates.nameplate2 and holder._points[1][2] == wow.plates.nameplate2.unitFrame.castBar,
        "new target: energy moved under its Plater cast bar")
    check(pips.parent == wow.plates.nameplate2, "pips moved too")
    -- The target walks out of plate range: the plate goes away, then returns.
    wow.plates.nameplate2 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    check(not holder.shown and not pips.shown, "target plate removed: hidden")
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    check(holder.shown and pips.shown and holder.parent == wow.plates.nameplate2, "target plate back: shown on it")
    -- A plate with secret geometry refuses the anchor.
    wow.plates.nameplate3 = wow.forbiddenPlate()
    wow.target = "nameplate3"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not holder.shown and not pips.shown, "unreadable plate: hidden")
    -- Back to the screen: shown again even with no target.
    pips = screenPips
    p.SetOption("resources", "energy", "screen")
    p.SetOption("resources", "combo", "with-energy")
    p.SetOption("resources", "comboPlate", "none")
    holder = bar.parent
    check(holder.shown and pips.shown and holder.parent == h.box("resources") and pips.parent == holder,
        "back on the screen, unlocked in its box")
    noErrors("placements")
end)

-- Combo points under the energy bar, in every theme: the frame "Resources" holds the bar on top and the pips under it,
-- and the mover of its box covers both. Even oversized pips fit inside the bar width through theme changes.
local function box(frame)
    local l, b, w, hgt = wow.rect(frame)
    return { l, b, l + w, b + hgt }
end
local function within(inner, outer) return inner[1] >= outer[1] and inner[2] >= outer[2] and inner[3] <= outer[3] and inner[4] <= outer[4] end
local function same(a, c) return a[1] == c[1] and a[2] == c[2] and a[3] == c[3] and a[4] == c[4] end
local function checkBelow(holder, bar, pips, where)
    local hb, bb, pb = box(holder), box(bar), box(pips)
    check(pips.parent == holder and bar._points[1][1] == "TOP",
        where .. ": the bar on top, the pips at the bottom")
    check(within(bb, hb) and within(pb, hb) and bb[4] == hb[4] and pb[2] == hb[2] and bb[2] >= pb[4],
        where .. ": both inside the frame, the pips under the bar")
    check(holder.width == math.max(bar.width, pips.width) and holder.height == bar.height + 2 + pips.height,
        where .. ": the frame as big as both: " .. holder.width .. "x" .. holder.height)
    local own = h.box("resources")
    check(not overlayOf(holder) and overlayOf(own).shown and same(hb, box(own)),
        where .. ": the mover of its box covers the frame")
end

for _, theme in ipairs(THEMES) do
    scenario("resources_combo_below_energy_" .. theme, function()
        local ns = boot({ version = 2, theme = theme, locked = false, features = { resources = { combo = "below-energy", health = "hidden" } } })
        local holder, bar, pips = resourcesWidgets()
        checkBelow(holder, bar, pips, theme)
        local _, bottom = wow.rect(holder)
        check(holder.width == WIDTH and holder.height == ENERGY + 2 + PIP and bottom + holder.height == 384 - 104,
            theme .. ": at the top of the column")
        ns.platform.SetOption("resources", "width", 60)
        ns.platform.SetOption("resources", "comboSize", 32)
        check(pips.width == 60 and pips.side <= 12 and holder.width == pips.width, theme .. ": narrow bar fits all pips")
        checkBelow(holder, bar, pips, theme .. ", wide pips")
        for _, other in ipairs(THEMES) do
            ns.ui.Theme.Set(other)
            check(holder.width == 60 and pips.width == 60, theme .. " to " .. other .. ": the row keeps its width")
            checkBelow(holder, bar, pips, theme .. " to " .. other)
        end
        setCombo(3)
        check(pips.pips[3].bar.value == 3, theme .. ": the pips fill")
        noErrors("combo points under the energy in " .. theme)
    end)
end

scenario("resources_options", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, bar, pips = resourcesWidgets()
    p.SetOption("resources", "width", 250)
    p.SetOption("resources", "height", 24)
    p.SetOption("resources", "comboSize", 22)
    check(holder.width == 250 and holder.height == 22 + 2 + HEALTH + 2 + 24, "the frame follows the sizes")
    check(bar.width == 250 and bar.height == 24, "bar size")
    check(pips.height == 22 and pips.width == 250 and pips.pips[5].width == 22, "pip size")
    p.SetOption("resources", "combo", "separate")
    check(holder.height == HEALTH + 2 + 24 and pips.height == 22, "separate pips keep their size, the frame holds both bars")
    noErrors("options")
end)

scenario("resources_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, bar, pips, platePips = resourcesWidgets()
    p.SetEnabled("resources", false)
    check(not holder.shown and not pips.shown, "disabled: hidden")
    setCombo(4)
    check(pips.pips[1].bar.value == 0, "disabled: events stopped")
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.target = "nameplate1"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not holder.shown and not pips.shown, "disabled: plate events ignored")
    p.SetOption("resources", "comboPlate", "below")
    p.SetOption("resources", "text", false)
    p.SetEnabled("resources", true)
    p.SetEnabled("resources", true)
    resourcesWidgets()
    check(platePips.shown and platePips.parent == wow.plates.nameplate1 and platePips._points[1][1] == "TOP",
        "re-enabled: option from while off applied")
    p.SetEnabled("resources", false)
    check(not platePips.shown, "disabled: the plate's row hidden too")
    p.SetEnabled("resources", true)
    check(pips.pips[1].bar.value == 4 and not bar.text.shown, "re-enabled: values and text refreshed")
    p.SetEnabled("resources", false)
    p.SetEnabled("resources", true)
    wow.combo = 2
    wow.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    check(pips.pips[1].bar.value == 2, "one live subscription after cycles")
    noErrors("lifecycle")
end)

scenario("resources_in_combat", function()
    local ns = boot(nil)
    local p = ns.platform
    local holder, bar, pips, platePips = resourcesWidgets()
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    p.SetOption("resources", "energy", "plate")
    holder = bar.parent
    wow.combat = true
    wow.combo = wow.secret("cp")
    p.SetOption("resources", "combo", "hidden")
    p.SetOption("resources", "comboPlate", "above")
    check(not pips.shown, "options apply at once in combat: the points under the energy go")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(holder.shown and holder.parent == wow.plates.nameplate1, "target change in combat moves the energy to the plate")
    check(platePips.shown and platePips.parent == wow.plates.nameplate1, "and the points over the plate, in combat")
    check(issecretvalue(pips.pips[3].bar.value), "secret combo in combat")
    wow.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not holder.shown, "target lost in combat: hidden")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not pips.shown and platePips.parent == wow.plates.nameplate1 and platePips._points[1][1] == "BOTTOM",
        "after combat: the points over the plate alone")
    noErrors("in combat")
end)

local function indicatorsOf()
    -- The crossed-out Sap. The timer list's Sap rows wear Sap's icon too, never crossed.
    return findAll(function(f)
        return rawget(f, "cross") and f.cross.shown and f.icon.texture == C_Spell.GetSpellTexture(6770)
    end)
end
-- The crossed-out Sap in Sap Helper's slot on the token's plate; the slot stands in the row.
local function indicatorOn(token)
    for _, ind in ipairs(indicatorsOf()) do
        if ind.parent.parent == wow.plates[token] then return ind end
    end
end

scenario("combat_indicator", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.plates.nameplate2 = wow.platerPlate()
    wow.inCombat.nameplate1 = true
    wow.attackable.nameplate2 = false
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    local one = indicatorOn("nameplate1")
    check(one and one:IsVisible() and one.alphaFrom[1] == true, "in-combat enemy: shown at full alpha")
    local pt = one.parent._points[1]
    check(pt[1] == "RIGHT" and pt[2] == healthBar("nameplate1") and pt[3] == "LEFT" and pt[4] == -2,
        "left of the health bar, on its bottom edge")
    check(one.width == 16, "default size")
    local all = indicatorsOf()
    local two = all[1] == one and all[2] or all[1]
    check(#all == 2 and not two:IsVisible(), "not attackable: hidden")
    p.SetOption("combat-indicator", "attackableOnly", false)
    check(two:IsVisible() and two.alphaFrom[1] == false, "every plate when the filter is off; out of combat: alpha 0")
    wow.inCombat.nameplate2 = true
    wow.fire("UNIT_FLAGS", "nameplate2")
    check(two.alphaFrom[1] == true, "UNIT_FLAGS: now in combat")
    wow.fire("UNIT_FLAGS", "player")
    wow.fire("UNIT_FLAGS", "target")
    p.SetOption("combat-indicator", "side", "TOP")
    local top = one.parent._points[1]
    check(top[1] == "BOTTOM" and top[3] == "TOP" and top[5] == 2, "side TOP")
    p.SetOption("combat-indicator", "side", "RIGHT")
    local right = two.parent._points[1]
    check(right[1] == "LEFT" and right[2] == wow.plates.nameplate2.unitFrame.healthBar, "side RIGHT on Plater")
    p.SetOption("combat-indicator", "size", 24)
    check(one.width == 24 and two.height == 24, "size")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not one:IsVisible(), "plate removed: hidden")
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(not one:IsVisible(), "flags for a token without a plate do nothing")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(one:IsVisible() and #indicatorsOf() == 2, "token reused, no new indicator")
    noErrors("combat indicator")
end)

scenario("combat_indicator_secret_and_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.plates.nameplate3 = wow.forbiddenPlate()
    wow.combat = true
    wow.inCombat.nameplate1 = wow.secret("combat")
    wow.attackable.nameplate1 = wow.secret("attackable")
    wow.attackable.nameplate2 = "throw"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    local one, two = indicatorOn("nameplate1"), indicatorOn("nameplate2")
    check(one:IsVisible() and issecretvalue(one.alphaFrom[1]), "secret combat flag reaches the client untouched")
    check(two:IsVisible(), "UnitCanAttack refused: shown")
    check(#indicatorsOf() == 3, "three indicators")
    noErrors("secret, in combat")
    wow.combat = false
    p.SetEnabled("combat-indicator", false)
    for _, ind in ipairs(indicatorsOf()) do check(not ind:IsVisible(), "disabled: all hidden") end
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(not two:IsVisible() and not one:IsVisible(), "disabled: events ignored")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    p.SetEnabled("combat-indicator", true)
    p.SetEnabled("combat-indicator", true)
    check(one:IsVisible() and not two:IsVisible(), "re-enabled: plates on screen come back, removed ones stay hidden")
    check(#indicatorsOf() == 3, "no new indicators")
    noErrors("lifecycle")
end)

-- Health shows its number by default. Migration 14 turns on a saved "off", the old default, once; an "off" saved
-- after it stays.
scenario("resources_health_number_by_default", function()
    boot(nil)
    check(UltimateRogueUIDB.features.resources.healthText == true, "on by default")
end)

scenario("resources_health_number_migrates_once", function()
    boot({ version = 13, features = { resources = { healthText = false } } })
    check(UltimateRogueUIDB.features.resources.healthText == true and UltimateRogueUIDB.version >= 14, "the old default turned on")
end)

scenario("resources_health_number_off_stays_off", function()
    boot({ version = 14, features = { resources = { healthText = false } } })
    check(UltimateRogueUIDB.features.resources.healthText == false, "chosen after the migration: kept")
end)

-- Health and energy are the same height by default; migration 15 made them so at 16, the default then. It grows a saved
-- 14, the old default, once; a height the player chose stays, and a 14 saved after the migration stays too.
scenario("resources_health_height_migrates_once", function()
    boot({ version = 14, features = { resources = { healthHeight = 14, height = 16 } } })
    local holder, bar = resourcesWidgets()
    local health = findAll(function(f) return rawget(f, "kind") == "health" end)[1]
    check(UltimateRogueUIDB.features.resources.healthHeight == 16 and health.height == 16 and bar.height == 16
        and health.width == bar.width, "the old default grows to the energy's height and width")
    check(holder.height == PIP + 2 + 16 + 2 + 16, "the points, health and energy")
end)

scenario("resources_health_height_chosen_stays", function()
    boot({ version = 14, features = { resources = { healthHeight = 22 } } })
    check(UltimateRogueUIDB.features.resources.healthHeight == 22, "a chosen height stays")
end)

scenario("resources_health_height_after_the_migration_stays", function()
    boot({ version = 15, features = { resources = { healthHeight = 14 } } })
    check(UltimateRogueUIDB.features.resources.healthHeight == 14, "chosen after the migration: kept")
end)

-- The combo points on their own, saved at the old default 48 pixels left of the bars, make room for the cues; a place the
-- player chose stays.
scenario("resources_solo_points_make_room_for_the_cues", function()
    local function placed(x)
        return { version = 19, features = { resources = { comboLayout = { point = { "CENTER", "UIParent", "CENTER", x, -88 } } } } }
    end
    boot(placed(-208))
    check(UltimateRogueUIDB.features.resources.comboLayout.point[4] == SOLO_X, "the old default moves")
    boot(placed(-200))
    check(UltimateRogueUIDB.features.resources.comboLayout.point[4] == -200, "a dragged place stays")
end)
