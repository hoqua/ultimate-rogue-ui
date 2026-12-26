-- Scenarios for features/settings: the window, its tabs and pictures, the resets, its entries and /uri.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot
local bootWith, recorder = h.bootWith, h.recorder

-- Settings window ------------------------------------------------------------------------------------------
local function descendants(obj, out)
    out = out or {}
    for _, child in ipairs(obj.children) do
        out[#out + 1] = child
        descendants(child, out)
    end
    return out
end
local function findIn(root, pred)
    for _, obj in ipairs(descendants(root)) do if pred(obj) then return obj end end
end
local function countIn(root, pred)
    local n = 0
    for _, obj in ipairs(descendants(root)) do if pred(obj) then n = n + 1 end end
    return n
end
-- Opens the window with the mouse off it, so no section is under the mouse.
local function open()
    wow.cursor = { 1, 1 }
    SlashCmdList.ULTIMATEROGUEUI("")
    return UltimateRogueUISettingsFrame
end
-- The tab buttons, top down.
local function tabButtons()
    local list = {}
    for _, obj in ipairs(descendants(UltimateRogueUISettingsFrame)) do
        if obj.objType == "Button" and obj.label and obj.back then list[#list + 1] = obj end
    end
    table.sort(list, function(a, b) return a._points[1][5] > b._points[1][5] end)
    return list
end
local function tabFor(title)
    for _, button in ipairs(tabButtons()) do
        if button.label.text == title then return button end
    end
end
-- The page shown, and the only one.
local function shownPage()
    local page
    for _, child in ipairs(UltimateRogueUISettingsFrame.Inset.children) do
        if child.shown then
            check(not page, "one page shown")
            page = child
        end
    end
    return page
end
local function choose(title)
    local tab = tabFor(title)
    check(tab, "a tab titled " .. title)
    tab.scripts.OnClick(tab, "LeftButton")
    return shownPage()
end
-- The checkbox labelled text, the row captioned text, the button that says text, all within root.
local function checkboxIn(root, text)
    return findIn(root, function(o) return o.objType == "CheckButton" and o.Text.text == text end)
end
local function rowIn(root, text)
    local label = findIn(root, function(o) return o.objType == "FontString" and o.text == text end)
    check(label, "caption " .. text)
    return label.parent
end
local function buttonIn(root, text)
    return findIn(root, function(o) return o.objType == "Button" and o.text == text end)
end
local function controlIn(row, kind)
    return findIn(row, function(o) return o.objType == kind end)
end
local function sliderIn(row)
    return findIn(row, function(o) return rawget(o, "Slider") ~= nil end)
end
local function textIn(root, text)
    return findIn(root, function(o) return o.objType == "FontString" and o.text == text end)
end
-- The places on the screen, in the tab list's order after General, with the features on each in load order.
local PLACES = {
    { id = "resources", title = "Resources", features = { "resources" } },
    { id = "timers", title = "Timers", features = { "trackers", "sap" } },
    { id = "on-enemies", title = "CC", features = { "combat-indicator", "cc-portrait", "dr" } },
    { id = "stealth", title = "Stealth", features = { "stealth-guard" } },
    { id = "bags", title = "Bags & Weapons", features = { "weapons", "lockpick", "pick-pocket" } },
}
-- The title of the tab a feature stands on: its place's, or its own for a feature that names none.
local function tabTitleOf(ns, f)
    for _, place in ipairs(PLACES) do
        if place.id == f.tab then return place.title end
    end
    return f.title
end
-- The section on page whose head says title.
local function sectionOf(page, title)
    for _, section in ipairs(page.sections) do
        if findIn(section.head, function(o) return o.objType == "FontString" and o.text == title end) then return section end
    end
end
-- The section titled title on page, which must be there.
local function sectionTitled(page, title)
    local found = sectionOf(page, title)
    check(found, "a section titled " .. title)
    return found
end
-- The page of the tab a feature stands on, and the feature's section.
local function chooseFeature(ns, f)
    local page = choose(tabTitleOf(ns, f))
    return page, sectionTitled(page, f.title)
end
-- Puts the mouse on the middle of frame and lets a frame pass, so the window sees where it is.
local function hover(frame)
    local l, b, w, hgt = wow.rect(frame)
    wow.cursor = { l + w / 2, b + hgt / 2 }
    wow.advance(0.05)
end
-- The rows of a section, top down: the frames in its body; its buttons are not rows.
local function rowsOf(section)
    local list = {}
    for _, child in ipairs(section.body.children) do
        if child.objType == "Frame" then list[#list + 1] = child end
    end
    return list
end
-- The row that holds a feature option's control: its own, captioned with its label, or the row of the toggle it stands
-- beside, the first line of the section's head for "enabled".
local function optionRow(section, f, option)
    if not option.beside then return rowIn(section.body, option.label) end
    if option.beside == "enabled" then return section.line end
    for _, other in ipairs(f.options) do
        if other.key == option.beside then return checkboxIn(section.body, other.label).parent end
    end
end
-- A color option's swatch in row.
local function swatchIn(row)
    return findIn(row, function(o) return o.template == "ColorSwatchTemplate" end)
end
-- The stage on a page: the scene Preview.lua drew in the window's picture frame.
local function sceneOf(page)
    return page.picture.children[1]
end
local function lastCall(obj, name)
    for i = #obj.calls, 1, -1 do
        if obj.calls[i][1] == name then return obj.calls[i] end
    end
end

local FAKE_OPTIONS = {
    { key = "glow", kind = "toggle", label = "Glow" },
    { key = "scale", kind = "range", label = "Scale", min = 0.5, max = 2, step = 0.1 },
    { key = "count", kind = "range", label = "Targets", min = 1, max = 5, step = 1 },
    { key = "side", kind = "select", label = "Side", values = { { value = "LEFT", label = "Left" }, { value = "RIGHT", label = "Right" } } },
    { key = "mode", kind = "select", label = "Mode", values = { "big", "small" } },
    { key = "alert", kind = "sound", label = "Sound when it fades" },
    { key = "shift", kind = "offset", label = "Shift", min = -20, max = 20 },
}
local FAKE_DEFAULTS = { enabled = true, glow = false, scale = 1, count = 2, side = "LEFT", mode = "big", alert = "alarm3",
    shift = { x = 0, y = 0 } }
local function bootSettings()
    return bootWith(function(ns)
        return {
            fake = recorder(ns, "fake", FAKE_DEFAULTS, FAKE_OPTIONS),
            later = recorder(ns, "later", { enabled = false }),
        }
    end)
end

scenario("settings_window_every_kind", function()
    local before = {}
    for k in pairs(_G) do before[k] = true end
    local ns, logs = bootSettings()
    local w = open()
    check(w and w.shown and w.template == "ButtonFrameTemplate", "/uri opens a ButtonFrameTemplate window")
    check(w.TitleText.text == "Ultimate Rogue UI" and w.portrait, "titled, with a portrait")
    check(UISpecialFrames[1] == "UltimateRogueUISettingsFrame", "Escape closes it")
    noErrors("opening")

    -- General on top, then the places, then a tab for each feature that names no place, in load order.
    local buttons = tabButtons()
    local titles = { "General", "Resources", "Timers", "CC", "Stealth", "Bags & Weapons", "Restock", "PvP Coach", "Test fake",
        "Test later" }
    check(#buttons == #titles, "General, the places and a tab per feature with no place: " .. #buttons)
    for i, title in ipairs(titles) do
        check(buttons[i].label.text == title, "tab " .. i .. " is " .. title .. ": " .. tostring(buttons[i].label.text))
    end
    check(buttons[1]._points[1][5] - buttons[2]._points[1][5] > buttons[2]._points[1][5] - buttons[3]._points[1][5],
        "General stands apart from the features")
    check(textIn(shownPage(), "General"), "it opens on General")

    local page = choose("Test fake")
    check(textIn(page, "Test fake") and textIn(page, "Test."), "the page shows the title and the description")
    check(findIn(page, function(o) return o.objType == "Texture" and o.texture == "Interface\\Icons\\Ability_Stealth" end),
        "and the icon")

    -- toggle
    local glow = checkboxIn(page, "Glow")
    check(glow and glow:GetChecked() == false, "toggle reads db")
    glow:Click()
    check(UltimateRogueUIDB.features.fake.glow == true and logs.fake[#logs.fake] == "settings", "toggle writes through SetOption")

    -- range: value text, rounding to step, no write when the value did not change
    local scale = sliderIn(rowIn(page, "Scale"))
    check(scale.Labels[MinimalSliderWithSteppersMixin.Label.Right].text == "1.0", "value text with step's decimals: " .. tostring(scale.Labels[2].text))
    check(scale.Slider.min == 0.5 and scale.Slider.max == 2 and math.abs(scale.Slider.step - 0.1) < 1e-9, "min, max, step")
    local writes = #logs.fake
    scale:SetValue(1.26)
    check(math.abs(UltimateRogueUIDB.features.fake.scale - 1.3) < 1e-9, "rounded to the step: " .. UltimateRogueUIDB.features.fake.scale)
    check(scale.Labels[2].text == "1.3", "value text follows")
    scale:SetValue(1.28)
    check(#logs.fake == writes + 1, "a drag inside one step writes once")
    local count = sliderIn(rowIn(page, "Targets"))
    check(count.Labels[2].text == "2", "integer step shows no decimals")
    count:SetValue(5)
    check(UltimateRogueUIDB.features.fake.count == 5, "range saved")

    -- select, keyed and bare values
    local side = controlIn(rowIn(page, "Side"), "DropdownButton")
    check(side.text == "Left", "keyed select shows the label of db's value")
    side:Pick("Right")
    check(UltimateRogueUIDB.features.fake.side == "RIGHT" and side.text == "Right", "keyed select saves value")
    local mode = controlIn(rowIn(page, "Mode"), "DropdownButton")
    check(mode.text == "big", "bare value is its own label")
    mode:Pick("small")
    check(UltimateRogueUIDB.features.fake.mode == "small", "bare select saved")

    -- sound: presets plus "No sound"
    local alert = controlIn(rowIn(page, "Sound when it fades"), "DropdownButton")
    local choices = alert:Choices()
    check(choices[1] == "No sound" and #choices == #ns.data.sounds + 1, "sound choices: " .. table.concat(choices, ","))
    check(alert.text == "Alarm clock", "sound shows the preset label")
    alert:Pick("Bell")
    check(UltimateRogueUIDB.features.fake.alert == "bell", "sound saved")

    -- offset: four arrows in the control column, the value and "0", within the option's bounds
    local shiftRow = rowIn(page, "Shift")
    local arrows, zero, shown = {}, buttonIn(shiftRow, "0"), nil
    for _, o in ipairs(descendants(shiftRow)) do
        if o.objType == "Button" and o ~= zero then arrows[#arrows + 1] = o end
        if o.objType == "FontString" and o.text == "0, 0" then shown = o end
    end
    check(#arrows == 4 and zero and shown, "offset: four arrows, the value and 0")
    local glowX = checkboxIn(page, "Glow")._points[1][4]
    check(arrows[1]._points[1][4] > glowX and arrows[1]._points[1][4] == scale._points[1][4],
        "offset: the arrows start in the control column, like the other controls")
    for _ = 1, 3 do arrows[4].scripts.OnClick(arrows[4], "LeftButton") end
    check(UltimateRogueUIDB.features.fake.shift.x == 0 and UltimateRogueUIDB.features.fake.shift.y == -3 and shown.text == "0, -3",
        "offset: down three, saved and shown")
    wow.shift = true
    for _ = 1, 3 do arrows[2].scripts.OnClick(arrows[2], "LeftButton") end
    wow.shift = false
    check(UltimateRogueUIDB.features.fake.shift.x == 20 and shown.text == "20, -3", "offset: Shift right stops at max")
    zero.scripts.OnClick(zero, "LeftButton")
    check(UltimateRogueUIDB.features.fake.shift.x == 0 and UltimateRogueUIDB.features.fake.shift.y == 0 and shown.text == "0, 0",
        "offset: 0 puts it back")

    -- enable checkbox, and the tab greys while the feature is off
    local enabled = checkboxIn(page, "Enabled")
    check(enabled and enabled:GetChecked() == true, "Enabled shows db.enabled")
    enabled:Click()
    check(UltimateRogueUIDB.features.fake.enabled == false and logs.fake[#logs.fake] == "disable", "unchecking disables the feature")
    local fakeTab = tabFor("Test fake")
    check(lastCall(fakeTab.icon, "SetDesaturated")[2] == true, "a feature that is off has a grey icon")
    local laterTab = tabFor("Test later")
    check(laterTab.label.fontObject == "GameFontDisable", "and grey text while its tab is not chosen")
    page = choose("Test later")
    checkboxIn(page, "Enabled"):Click()
    check(logs.later[1] == "enable", "checking enables a stopped feature")
    check(laterTab.label.fontObject == "GameFontHighlight" and lastCall(laterTab.icon, "SetDesaturated")[2] == false,
        "on and chosen: lit")
    check(fakeTab.label.fontObject == "GameFontDisable", "the other tab stays grey")
    noErrors("using every kind of control")

    -- Globals: the window's frame name and what the addon already had. Weapons and lockpick name their secure
    -- buttons so macros can /click them, and app/Bindings.lua names their keys; those are theirs, not the window's.
    local added = {}
    for k in pairs(_G) do
        local name = tostring(k)
        if not before[k] and k ~= "UltimateRogueUIDB" and not name:match("^SLASH_ULTIMATEROGUEUI[12]$") and not name:match("^UltimateRogueUISmoke")
            and not name:match("^UltimateRogueUIWeapons") and not name:match("^UltimateRogueUILockpick")
            and not name:match("^BINDING_NAME_CLICK UltimateRogueUI") and name ~= "BINDING_HEADER_ULTIMATEROGUEUI" then
            added[#added + 1] = name
        end
    end
    table.sort(added)
    check(table.concat(added, ",") == "UltimateRogueUISettingsFrame",
        "only the window's name is new: " .. table.concat(added, ","))
end)

-- Every option of every feature has its control in the feature's section, once, and nowhere else: a row of its own in
-- the section's body, captioned with its label; beside a toggle, in that toggle's row without a caption; beside
-- "enabled", in the head's first line; on the picture, no row. General's section holds its seven rows, the Timers
-- section starts with the timer list's default sound, and a feature with a status starts with its status line.
scenario("settings_every_option_in_exactly_one_section", function()
    local ns = boot(nil)
    local w = open()
    local rows, options = 0, 7 + 1
    for _, f in ipairs(ns.platform.Features()) do
        local page, section = chooseFeature(ns, f)
        local extra = (f.id == "trackers" and 1 or 0) + (f.status and 1 or 0)
        local own = extra
        for _, option in ipairs(f.options) do
            if option.beside then
                check(not textIn(page, option.label) and optionRow(section, f, option),
                    f.id .. "." .. option.key .. ": in its toggle's row, without a caption")
            else
                own = own + 1
                local row = rowsOf(section)[own]
                check(countIn(row, function(o) return o.objType == "FontString" and o.text == option.label end) == 1,
                    f.id .. "." .. option.key .. ": row " .. own .. " is its control")
            end
        end
        check(#rowsOf(section) == own, f.id .. ": a row per option of its own")
        -- The timer list's sound row is counted once up front; a status line counts as a row of its own.
        options = options + own - (f.id == "trackers" and 1 or 0)
    end
    for _, child in ipairs(w.Inset.children) do
        for _, section in ipairs(child.sections or {}) do rows = rows + #rowsOf(section) end
    end
    check(rows == options, "no row on any page but these: " .. rows .. " rows for " .. options .. " options")
    noErrors("visiting every section")
end)

-- Six tabs, one per place on the screen after General, each with a section per feature there in load order: its
-- icon, its title, its own Enabled and its sentence of why. Every section is open, its rows under its head and the
-- next section under them: nothing to expand or collapse, no caret, no head to click.
scenario("settings_eight_tabs_every_section_open", function()
    local ns = boot(nil)
    open()
    local byId = {}
    for _, f in ipairs(ns.platform.Features()) do byId[f.id] = f end
    local buttons = tabButtons()
    check(#buttons == 8 and buttons[1].label.text == "General" and buttons[7].label.text == "Restock"
        and buttons[8].label.text == "PvP Coach",
        "General, five places, then Restock and PvP Coach, the features with a tab of their own: " .. #buttons)
    for i, place in ipairs(PLACES) do
        check(buttons[i + 1].label.text == place.title, "tab " .. i + 1 .. ": " .. place.title)
        local page = choose(place.title)
        check(#page.sections == #place.features, place.title .. ": a section per feature")
        for n, id in ipairs(place.features) do
            local f, section = byId[id], page.sections[n]
            check(f.tab == place.id and section.feature.id == id, place.title .. ": section " .. n .. " is " .. id)
            check(textIn(section.head, f.title) and textIn(section.head, f.description), id .. ": its title and why")
            local want = f.icon.atlas and "atlas:" .. f.icon.atlas or f.icon.file or C_Spell.GetSpellTexture(f.icon.spell)
            check(findIn(section.head, function(o) return o.objType == "Texture" and o.texture == want end), id .. ": its icon")
            check(countIn(section.head, function(o) return o.objType == "CheckButton" and o.Text.text == "Enabled" end) == 1,
                id .. ": its own Enabled")
            local shown = false
            for _, row in ipairs(rowsOf(section)) do shown = shown or row:IsVisible() end
            -- Sap keeps its options in its head, beside its checkbox.
            shown = shown or id == "sap"
            check(section.body:IsVisible() and shown, id .. ": open")
            check(not section.head.scripts.OnClick, id .. ": its head opens nothing")
            local _, headBottom = wow.rect(section.head)
            local _, bodyBottom, _, bodyHeight = wow.rect(section.body)
            check(bodyBottom + bodyHeight <= headBottom + 1e-6, id .. ": its rows under its head")
            local before = page.sections[n - 1]
            if before then
                local _, _, _, headHeight = wow.rect(section.head)
                local _, aboveBottom = wow.rect(before.body)
                check(headBottom + headHeight < aboveBottom, id .. ": under the rows of " .. before.feature.id)
            end
        end
        check(not findIn(page, function(o) return o.objType == "Texture" and tostring(o.texture):find("ListExpand") end),
            place.title .. ": no caret")
    end
    check(not tabFor("Sap") and not tabFor("Sap Helper") and not tabFor("Lockpicking"), "no tab per feature")
    check(not tabFor("On Enemies"), "the tab of the enemies' control is CC")
    noErrors("visiting the places")
end)

-- Each section's Enabled and Reset act on its own feature: the others on the tab keep what they had.
scenario("settings_sections_act_on_their_own_feature", function()
    local ns = boot(nil)
    open()
    local p = ns.platform
    -- One option of each feature off its default, so a reset shows which feature it reached.
    local CHANGE = {
        resources = { "costMarks", true }, trackers = { "rupture", false }, sap = { "sound", "bell" },
        ["combat-indicator"] = { "side", "TOP" }, ["pick-pocket"] = { "size", 24 }, ["cc-portrait"] = { "caster", false },
        dr = { "anchor", "nameplate" },
        ["stealth-guard"] = { "sound", false }, weapons = { "warnMinutes", 10 }, lockpick = { "autoDelete", true },
    }
    for _, place in ipairs(PLACES) do
        local page = choose(place.title)
        for _, section in ipairs(page.sections) do
            for _, id in ipairs(place.features) do
                p.SetOption(id, CHANGE[id][1], CHANGE[id][2])
                p.SetEnabled(id, true)
            end
            local id = section.feature.id
            section.enable:Click()
            for _, other in ipairs(place.features) do
                check(UltimateRogueUIDB.features[other].enabled == (other ~= id), id .. "'s Enabled: " .. other)
            end
            section.reset:Click()
            for _, other in ipairs(place.features) do
                local db, key = UltimateRogueUIDB.features[other], CHANGE[other][1]
                check(db.enabled == true, id .. "'s reset: " .. other .. " on")
                check((db[key] == CHANGE[other][2]) == (other ~= id), id .. "'s reset: " .. other .. "." .. key)
            end
            check(section.enable:GetChecked(), id .. ": the checkbox shows it")
        end
        for _, id in ipairs(place.features) do p.SetEnabled(id, false) end
        check(tabFor(place.title).label.fontObject == "GameFontHighlight", place.title .. ": chosen")
        choose("General")
        check(tabFor(place.title).label.fontObject == "GameFontDisable", place.title .. ": grey once all are off")
        p.SetEnabled(place.features[#place.features], true)
        check(tabFor(place.title).label.fontObject == "GameFontNormal", place.title .. ": not grey while one is on")
    end
    noErrors("Enabled and reset per section")
end)

-- Every section's reset is the game's undo icon at the right of its head's first line, General's too, and says what it
-- resets; no "Reset to defaults" button stands under the rows.
scenario("settings_reset_in_each_section_head", function()
    boot(nil)
    local w = open()
    local titles = { "General" }
    for _, place in ipairs(PLACES) do titles[#titles + 1] = place.title end
    titles[#titles + 1] = "Restock"
    local seen = 0
    for _, title in ipairs(titles) do
        local page = choose(title)
        for _, section in ipairs(page.sections) do
            local name = section.feature and section.feature.title or "General"
            local reset = section.reset
            check(reset and reset.objType == "Button" and reset.parent == section.head, name .. ": the reset in the head")
            check(lastCall(reset, "SetNormalAtlas")[2] == "common-icon-undo", name .. ": the game's undo icon")
            local hl, hb, hw, hh = wow.rect(section.head)
            local rl, rb, rw, rh = wow.rect(reset)
            check(rl + rw <= hl + hw and rl + rw >= hl + hw - 10, name .. ": at the head's right")
            check(rb >= hb + hh - 30 - 1e-6 and rb + rh <= hb + hh + 1e-6, name .. ": on the head's first line")
            -- No control in the head, such as Sap's sound and speaker beside its Enabled, runs under the reset.
            for _, o in ipairs(descendants(section.head)) do
                if o ~= reset and o.parent ~= reset and o.objType ~= "FontString" and o.objType ~= "Texture"
                    and o.objType ~= "Frame" and o.shown and wow.rect(o) then
                    local ol, ob, ow, oh = wow.rect(o)
                    check(ol + ow <= rl or ob >= rb + rh or ob + oh <= rb,
                        ("%s: a %s at %g..%g under the reset at %g"):format(name, o.objType, ol, ol + ow, rl))
                end
            end
            reset.scripts.OnEnter(reset)
            check(GameTooltip.shown and GameTooltip.text == "Reset " .. name .. " to defaults", name .. ": "
                .. tostring(GameTooltip.text))
            reset.scripts.OnLeave(reset)
            check(not buttonIn(section.body, "Reset to defaults"), name .. ": no reset under the rows")
            seen = seen + 1
        end
    end
    check(seen == 12 and not buttonIn(w, "Reset to defaults"), "twelve sections, no old reset anywhere: " .. seen)
    noErrors("the resets in the heads")
end)

-- The timer list's default sound heads the Timers section as "Default sound", not General; each timer's own sound
-- starts with "Default", which rings it. The Timers section's reset brings it back, Sap's leaves it.
scenario("settings_default_sound_heads_the_timers", function()
    local ns = boot(nil)
    open()
    local general = choose("General")
    check(not textIn(general, "Timer sound") and not textIn(general, "Default sound"), "no timer sound on General")
    local page = choose("Timers")
    local timers, sap = sectionOf(page, "Timers"), sectionOf(page, "Sap")
    local first = rowsOf(timers)[1]
    check(textIn(first, "Default sound"), "the first row of Timers: Default sound")
    local menu = controlIn(first, "DropdownButton")
    check(menu.text == "Alarm clock" and menu:Choices()[1] == "No sound", "it shows the list's sound")
    menu:Pick("Bell")
    check(UltimateRogueUIDB.listSounds.timers == "bell" and ns.ui.TimerList("timers"):Sound() == "bell", "the same saved value")
    local dropdowns = 0
    for _, o in ipairs(descendants(page)) do
        if o.objType == "DropdownButton" and o ~= menu and o:Choices()[1] ~= nil and o.text ~= nil then
            local choices = o:Choices()
            if choices[2] == "No sound" then
                dropdowns = dropdowns + 1
                check(choices[1] == "Default" and o.text == "Default", "a timer's sound follows the default: " .. o.text)
            end
        end
    end
    check(dropdowns >= 8, "every timer's sound, Sap's too: " .. dropdowns)
    check(not findIn(page, function(o) return o.objType == "FontString" and o.text == "Same as all timers" end),
        "no Same as all timers")
    sap.reset:Click()
    check(UltimateRogueUIDB.listSounds.timers == "bell", "Sap's reset leaves the default sound")
    timers.reset:Click()
    check(UltimateRogueUIDB.listSounds.timers == nil and menu.text == "Alarm clock", "the Timers reset brings it back")
    noErrors("the default sound")
end)

-- Every description is one sentence of at most 90 characters that says what the rogue gains.
scenario("settings_descriptions_one_sentence", function()
    local ns = boot(nil)
    open()
    local general = shownPage().sections[1]
    local about = { general = findIn(general.head, function(o) return o.objType == "FontString" and o.text:find("so ") end) }
    check(about.general, "General says why too")
    local texts = { general = about.general.text }
    for _, f in ipairs(ns.platform.Features()) do texts[f.id] = f.description end
    for id, value in pairs(texts) do
        check(#value <= 90, id .. ": at most 90 characters: " .. #value)
        check(value:find("%.$") and not value:find("%. ") and not value:find("\n"), id .. ": one sentence: " .. value)
        check(value:find("so you", 1, true) or value:find("so one", 1, true), id .. ": says what you gain: " .. value)
    end
    noErrors("reading the descriptions")
end)

scenario("settings_tab_switching", function()
    local ns = boot(nil)
    local w = open()
    local general = shownPage()
    local sapTab, generalTab = tabFor("Timers"), tabFor("General")
    check(generalTab.back.shown and generalTab.back.texture == "atlas:Options_List_Active", "General lit at first")
    local page = choose("Timers")
    check(page ~= general and not general.shown and page.shown, "one page at a time")
    check(sapTab.back.shown and sapTab.back.texture == "atlas:Options_List_Active", "the chosen tab is lit")
    check(not generalTab.back.shown and generalTab.label.fontObject == "GameFontNormal", "the other goes dark")
    check(sapTab.label.fontObject == "GameFontHighlight", "the chosen tab's text is white, as in the game's settings")
    local timers = tabFor("CC")
    timers.scripts.OnEnter(timers)
    check(timers.back.shown and timers.back.texture == "atlas:Options_List_Hover", "a tab under the mouse lights up")
    timers.scripts.OnLeave(timers)
    check(not timers.back.shown, "and goes dark again")
    -- Tab icons: each place's from the game.
    local ICONS = { Resources = "atlas:uf-roguecp-icon-red", Timers = C_Spell.GetSpellTexture(5171), CC = C_Spell.GetSpellTexture(408),
        Stealth = C_Spell.GetSpellTexture(1784), ["Bags & Weapons"] = C_Spell.GetSpellTexture(ns.data.poisons[1].spellID) }
    for title, want in pairs(ICONS) do
        check(tabFor(title).icon.texture == want, title .. " tab icon: " .. tostring(tabFor(title).icon.texture))
    end
    -- Pages are built once.
    local n = #descendants(w)
    choose("General")
    choose("Timers")
    check(shownPage() == page and #descendants(w) == n, "switching back reuses the pages")
    -- Closing keeps the tab; a feature turned off elsewhere shows grey.
    w:Hide()
    open()
    check(shownPage() == page, "reopening shows the last tab")
    choose("General")
    for _, id in ipairs({ "trackers", "sap" }) do ns.platform.SetEnabled(id, false) end
    check(sapTab.label.fontObject == "GameFontDisable", "Timers turned off elsewhere: its tab greys at once")
    noErrors("switching tabs")
end)

-- The window and every part of every page stay on a 1366x768 screen at the default UI scale, with any section open,
-- every row showing without scrolling, the column of sections left of the stage.
scenario("settings_window_fits_1366x768", function()
    local ns = boot(nil)
    local w = open()
    local wl, wb, ww, wh = wow.rect(w)
    check(wl >= 0 and wb >= 0 and wl + ww <= 1366 and wb + wh <= 768, ("the window on the screen: %s %s %s %s"):format(wl, wb, ww, wh))
    local function inside(obj, what)
        local l, b, width, height = wow.rect(obj)
        check(l, what .. " has a place")
        check(l >= wl - 1e-6 and b >= wb - 1e-6 and l + width <= wl + ww + 1e-6 and b + height <= wb + wh + 1e-6,
            ("%s inside the window: %s %s %s %s"):format(what, l, b, width, height))
        return l, b, width, height
    end
    for _, button in ipairs(tabButtons()) do inside(button, "tab " .. button.label.text) end
    local insetLeft = wow.rect(w.Inset)
    local listLeft, _, listWidth = wow.rect(tabButtons()[1])
    check(listLeft + listWidth <= insetLeft, "the tab list left of the pages")
    local titles = { "General" }
    for _, place in ipairs(PLACES) do titles[#titles + 1] = place.title end
    titles[#titles + 1] = "Restock"
    local everything = buttonIn(w, "Reset all settings...")
    local el, eb, ew, eh = inside(everything, "the reset of everything")
    local _, lastTabBottom = wow.rect(tabButtons()[#tabButtons()])
    check(el + ew <= insetLeft and eb + eh < lastTabBottom, "the reset of everything under the tab list")
    for _, title in ipairs(titles) do
        local page = choose(title)
        inside(page, title .. " page")
        local pl, pb, _, ph = inside(page.picture, title .. " stage")
        local cl, cb, cw = inside(page.column, title .. ": the sections")
        check(cl + cw <= pl and cb >= pb, title .. ": the sections left of the stage, above its bottom")
        -- Every section open with every row it may show: the heads, the rows and the gaps still fit the stage's height,
        -- so no page needs a scroll bar. Two sections stand 20 apart, a rule across the gap.
        local most = 0
        for i, section in ipairs(page.sections) do
            local what = title .. ", " .. (section.feature and section.feature.id or "general")
            inside(section.head, what .. ": its head")
            inside(section.reset, what .. ": its reset")
            most = most + section.head.height + (i > 1 and 20 or 0)
            -- Two half rows, such as the box types of Lockpicking, share a row.
            local halves = 0
            for _, row in ipairs(rowsOf(section)) do
                if row.width < cw then halves = halves + 1 else most = most + row.height end
                if row:IsVisible() then inside(row, what .. ": a row") end
            end
            most = most + math.ceil(halves / 2) * 30
        end
        check(most <= ph, ("%s: every row shown fits: %d of %d"):format(title, most, ph))
    end
    noErrors("on a small screen")
end)

-- The picture follows every saved change: on the nameplate the parts stack under the cast bar in list order.
scenario("settings_preview_follows_options", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local section = page.sections[1]
    local scene = sceneOf(page)
    check(scene and scene.pips and scene.bar and scene.plate and scene.you, "the Resources page has the stage")
    local function top(obj) local _, b, _, height = wow.rect(obj); return b + height end
    local function bottom(obj) return select(2, wow.rect(obj)) end
    -- Directly under, or under your name when above is you.
    local function under(item, above, what)
        local gap = bottom(above) - top(item)
        check(gap >= 0 and gap < (above == scene.you and 16 or 5), what .. ": " .. gap)
    end
    check(#rowsOf(section) == 19 and textIn(page, "Height") and textIn(page, "Size"), "nineteen rows with labelled sliders")
    check(scene.you.objType == "PlayerModel" and scene.you.unit == "player", "your 3D model")
    check(scene.enemy.objType == "PlayerModel" and lastCall(scene.enemy, "SetDisplayInfo")[2] == 2029
        and not lastCall(scene.enemy, "SetCreature") and not rawget(scene.enemy, "unit"), "Edwin VanCleef by his display ID")
    under(scene.pips, scene.you, "the points open the stack, under you")
    under(scene.health, scene.pips, "by default the health under the points")
    under(scene.bar, scene.health, "and the energy under it")
    local combo = controlIn(rowIn(page, "Combo points"), "DropdownButton")
    local onPlate = controlIn(rowIn(page, "Combo points on target nameplate"), "DropdownButton")
    local energy = controlIn(rowIn(page, "Energy bar"), "DropdownButton")
    check(not scene.platePips.shown, "no points on the plate by default")
    onPlate:Pick("Below")
    under(scene.platePips, scene.plate.cast, "points below the plate: right under the cast bar")
    under(scene.pips, scene.you, "and the points under you stay")
    under(scene.bar, scene.health, "the energy stays under you, under the health")
    combo:Pick("Hidden")
    energy:Pick("Below target nameplate")
    under(scene.platePips, scene.plate.cast, "both on the plate: the points under the cast bar")
    under(scene.bar, scene.platePips, "the energy under the points")
    onPlate:Pick("None")
    combo:Pick("Below the bars")
    under(scene.bar, scene.plate.cast, "points below the energy: the energy under the cast bar")
    under(scene.pips, scene.bar, "the points under the energy")
    onPlate:Pick("Above")
    check(bottom(scene.platePips) > top(scene.plate), "points above the plate")
    combo:Pick("Separate on screen")
    check(top(scene.pips) < bottom(scene.you), "separate: the points on the screen")
    sliderIn(rowIn(page, "Width")):SetValue(300)
    check(scene.bar.width == 300 and scene.health.width == 300, "the bars take the resources' width")
    check(scene.timers.rupture.width == h.defaults.width, "the timer rows keep theirs")
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(24)
    check(scene.pips.pipSize == 24, "the points take their size")
    checkboxIn(page, "Show energy value"):Click()
    check(scene.bar.text.shown == false, "the value text goes")
    checkboxIn(page, "Energy cost marks"):Click()
    check(#scene.bar.marks == 4, "cost marks on the bar")
    -- What the section adds shows only while it is on: by default the Riposte and Kick cues alone.
    local fill = scene.health.status:GetStatusBarTexture()
    check(scene.cue.shown and scene.cue._points[1][2] == scene.bar and scene.cue.width == scene.bar.height - 6
        and scene.cue._points[1][5] == 0, "energy on the plate: the Riposte cue left of it, within its band")
    local side = scene.cue.width
    check(scene.kick.shown and scene.kick._points[1][2] == scene.bar and scene.kick._points[1][4] == -4 - side - 8
        and scene.kick.width == side, "the Kick cue left of the Riposte cue")
    check(not scene.swing.shown and not (scene.bar.ready and scene.bar.ready.clip.shown)
        and not (scene.health.low and scene.health.low.shown), "no swing, no light, no pulse by default")
    check(lastCall(fill, "SetVertexColor")[2] == 0.12, "most of the health: the theme's health color")
    wow.known[53], wow.costs[53] = true, 60
    controlIn(rowIn(page, "Light the energy at the cost of"), "DropdownButton"):Pick("Backstab (60)")
    local ready = scene.bar.ready
    check(ready and ready.clip.shown and ready.meter.min == 59 and ready.meter.max == 60, "the light at Backstab's cost")
    checkboxIn(page, "Swing timer under the bars"):Click()
    check(scene.swing.shown, "the swing timer")
    under(scene.swing, scene.health, "the swing closes the stack")
    sliderIn(rowIn(page, "Pulse below this health % (0: never)")):SetValue(30)
    local r, g = select(2, table.unpack(lastCall(fill, "SetVertexColor")))
    check(scene.health.low.shown and scene.health.low.alpha == 1 and r == 1 and g == 0.1,
        "the pulse on: the health under it, in the bad tone, pulsing")
    checkboxIn(page, "Riposte cue after a parry"):Click()
    check(not scene.cue.shown and scene.kick._points[1][4] == -4, "the Riposte cue off: the Kick cue by the bar")
    checkboxIn(page, "Kick cue when the target casts"):Click()
    check(not scene.kick.shown, "the Kick cue off")
    check(scene.bar.alpha == 1 and not scene.off.shown, "on: drawn in full")
    section.enable:Click()
    check(not scene.bar.shown and not scene.pips.shown and scene.off.shown, "off: gone, and it says so")
    noErrors("changing Resources")
end)

-- The offsets move the parts in the Resources picture as in the game: on the screen, where an offset saved earlier
-- still counts though its arrows are gone, the points the energy holds go with it, and in the stack under the plate the
-- points take the energy along up or down but not sideways.
scenario("settings_preview_follows_offsets", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local scene = sceneOf(page)
    local function arrows(label)
        local row, list = label == "Energy bar offset" and checkboxIn(page, "Energy cost marks").parent or rowIn(page, label), {}
        for _, o in ipairs(descendants(row)) do
            if o.objType == "Button" and o.text ~= "0" then list[#list + 1] = o end
        end
        check(#list == 4, label .. ": four arrows")
        return list
    end
    local function click(button, times)
        wow.shift = true
        for _ = 1, times do button.scripts.OnClick(button, "LeftButton") end
        wow.shift = false
    end
    local function at(obj) local x, y = wow.rect(obj); return { x, y } end
    local function moved(obj, from, dx, dy, what)
        local now = at(obj)
        -- A part on the plate takes the plate's scale, as small as the stage's room for it and the cues beside it.
        local scale = obj:GetEffectiveScale()
        check(math.abs(now[1] - from[1] - dx * scale) < 1e-6 and math.abs(now[2] - from[2] - dy * scale) < 1e-6,
            ("%s: moved %g, %g, wanted %g, %g"):format(what, (now[1] - from[1]) / scale, (now[2] - from[2]) / scale, dx, dy))
    end
    local combo, energy = arrows("Combo points offset"), arrows("Energy bar offset")
    local LEFT, RIGHT, UP, DOWN = 1, 2, 3, 4
    check(not combo[1]:IsVisible() and not energy[1]:IsVisible(), "on the screen: no arrows")
    -- On the screen, the points over the energy: the energy moves both; the points' offset moves only the plate's row.
    local pips, bar = at(scene.pips), at(scene.bar)
    ns.platform.SetOption("resources", "energyOffset", { x = 20, y = 0 })
    moved(scene.bar, bar, 20, 0, "energy right: the bar")
    moved(scene.pips, pips, 20, 0, "energy right: the points it holds")
    ns.platform.SetOption("resources", "comboOffset", { x = 0, y = 10 })
    moved(scene.bar, bar, 20, 0, "points up: the bar stays")
    moved(scene.pips, pips, 20, 0, "points up: the points the energy holds stay")
    -- Both under the plate, the points first: the points' move down takes the energy along, sideways it does not.
    controlIn(rowIn(page, "Combo points on target nameplate"), "DropdownButton"):Pick("Below")
    controlIn(rowIn(page, "Energy bar"), "DropdownButton"):Pick("Below target nameplate")
    check(combo[1]:IsVisible() and energy[1]:IsVisible(), "on the plate: both offsets' arrows")
    click(combo[DOWN], 1)
    click(energy[LEFT], 2)
    pips, bar = at(scene.platePips), at(scene.bar)
    click(combo[DOWN], 1)
    click(combo[LEFT], 1)
    moved(scene.platePips, pips, -10, -10, "on the plate: the points")
    moved(scene.bar, bar, 0, -10, "on the plate: the energy goes down with them, not sideways")
    noErrors("moving the offsets")
end)

-- The CC icon's offset arrows move the icon on the target's body a pixel a click, ten with Shift, and the picture with
-- it; "0" and the tab's reset put it back, and the reset turns the feature back on.
scenario("settings_cc_offset_arrows_move_the_icon", function()
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    local icon
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "target" and f.slots.UltimateRogueUI
            and f.slots.UltimateRogueUI.filter == "HARMFUL|CROWD_CONTROL" and f.parent.parent == plate then icon = f.parent end
    end
    local function at() local p = icon._points[1]; return p[4], p[5] end
    check(icon and icon.shown and select(2, at()) == -100, "on the target's body")
    open()
    local page = choose("CC")
    local section = sectionTitled(page, "Crowd control on enemies")
    local scene = sceneOf(page)
    local row = rowIn(section.body, "Offset on the body")
    local arrows = {}
    for _, o in ipairs(descendants(row)) do
        if o.objType == "Button" and o.text ~= "0" then arrows[#arrows + 1] = o end
    end
    check(#arrows == 4, "four arrows")
    local LEFT, RIGHT, UP, DOWN = 1, 2, 3, 4
    local function picture()
        local p = scene.cc._points[1]
        return p[4], p[5]
    end
    arrows[DOWN].scripts.OnClick(arrows[DOWN], "LeftButton")
    local x, y = at()
    check(x == 0 and y == -101, "down a pixel: " .. x .. ", " .. y)
    wow.shift = true
    arrows[UP].scripts.OnClick(arrows[UP], "LeftButton")
    arrows[UP].scripts.OnClick(arrows[UP], "LeftButton")
    arrows[RIGHT].scripts.OnClick(arrows[RIGHT], "LeftButton")
    wow.shift = false
    arrows[LEFT].scripts.OnClick(arrows[LEFT], "LeftButton")
    x, y = at()
    check(x == 9 and y == -81, "up 20 and right 9 with Shift and without: " .. x .. ", " .. y)
    local px, py = picture()
    check(px == 9 and py == 19 and scene.cc._points[1][2] == scene.enemy, "the picture follows: " .. px .. ", " .. py)
    check(textIn(row, "9, 19"), "the row shows the offset")
    buttonIn(row, "0"):Click()
    check(select(2, at()) == -100 and UltimateRogueUIDB.features["cc-portrait"].offset.y == 0, "0: back on the body")
    -- The section's reset turns the feature back on, with no offset.
    section.enable:Click()
    arrows[UP].scripts.OnClick(arrows[UP], "LeftButton")
    check(not icon.shown, "off: hidden")
    section.reset:Click()
    local db = UltimateRogueUIDB.features["cc-portrait"]
    check(db.enabled and db.offset.x == 0 and db.offset.y == 0, "reset: on, no offset")
    check(icon.parent == plate and select(2, at()) == -100 and icon.shown, "reset: the icon back on the body")
    noErrors("moving the CC icon")
end)

-- CC on the stage: the enemy's model, drawn from its display ID, with its nameplate over its head and the icon big on
-- the middle of its body, with its time; a second enemy, a beast, with a teammate's icon while every nameplate shows
-- it. No target frame and no portrait: the icon shows only on bodies.
scenario("settings_cc_picture", function()
    boot(nil)
    open()
    local page = choose("CC")
    local section = sectionTitled(page, "Crowd control on enemies")
    local scene = sceneOf(page)
    check(not checkboxIn(page, "On the target's portrait") and not checkboxIn(page, "On the enemy's body"),
        "no portrait or body toggle")
    local function box(obj)
        local l, b, w, hgt = wow.rect(obj)
        return { left = l, bottom = b, right = l + w, top = b + hgt, x = l + w / 2, y = b + hgt / 2 }
    end
    local model, plate, cc = box(scene.enemy), box(scene.plate), box(scene.cc)
    check(lastCall(scene.beast, "SetDisplayInfo")[2] == 5027 and not rawget(scene.beast, "unit"), "the beast by its display ID")
    check(plate.bottom > model.top - 20 and math.abs(plate.x - model.x) < 0.01, "the nameplate over its head")
    check(math.abs(cc.x - model.x) < 0.01 and math.abs(cc.y - model.y) < 0.01, "the icon on the middle of the model")
    check(math.abs(cc.right - cc.left - 56) < 1e-6, "big, as in the game")
    local time = findIn(scene.cc, function(o) return o.objType == "FontString" and o.text == "3.2" end)
    check(time and time.shown, "with its time")
    for _, o in ipairs(descendants(page.picture)) do
        local art = type(o.texture) == "string" and o.texture or ""
        check(not art:find("portrait:", 1, true) and not art:find("TargetFrame", 1, true)
            and not art:find("CircleMask", 1, true), "no target frame, portrait or round icon: " .. art)
    end
    check(scene.beastCc.shown and scene.beastCc.caster.text == "Vale", "the beast's icon, a teammate's")
    local every = checkboxIn(section.body, "On every enemy nameplate")
    every:Click()
    check(not scene.beastCc.shown and scene.beast.shown, "only the target's icon; the beast stays")
    every:Click()
    local caster = checkboxIn(section.body, "Show caster name")
    caster:Click()
    check(not scene.cc.caster.shown and not scene.beastCc.caster.shown, "no names")
    caster:Click()
    checkboxIn(section.body, "Only my crowd control"):Click()
    check(scene.beastCc.caster.text == scene.cc.caster.text and scene.beastCc.caster.text ~= "Vale", "only yours")
    local size = sliderIn(rowIn(section.body, "Icon size"))
    size:SetValue(96)
    check(math.abs(select(3, wow.rect(scene.cc)) - 96) < 1e-6 and math.abs(select(3, wow.rect(scene.beastCc)) - 96) < 1e-6,
        "both body icons grow")
    check(scene.missing.text == "", "no missing-picture note: " .. tostring(scene.missing.text))
    noErrors("the CC picture")
end)

-- The stage puts the frames where they stand on the screen by default: the timer list centred under you, Death Mark
-- one of its rows in the debuff hue, the Stealth frame right of the column's top and the weapon buttons under it,
-- and combo points on their own left of the energy. The Stealth frame goes through its three moments, one at a time.
scenario("settings_preview_shows_the_default_layout", function()
    local ns = boot(nil)
    open()
    local function box(obj)
        local l, b, w, hgt = wow.rect(obj)
        return { left = l, bottom = b, right = l + w, top = b + hgt, x = l + w / 2 }
    end
    local page = choose("Resources")
    local scene = sceneOf(page)
    local you, rows = box(scene.you), box(scene.rows)
    check(math.abs(rows.x - you.x) < 0.01 and rows.top < you.bottom, "the timers centred under you")
    local mark, garrote = scene.timers.deathMark, scene.timers.garrote
    local markBox = box(mark)
    check(mark.shown and math.abs(markBox.left - rows.left) < 0.01 and math.abs(markBox.right - rows.right) < 0.01
        and math.abs(markBox.top - box(garrote).bottom) < 0.01, "Death Mark a row of the list, under Garrote")
    local function hue(row)
        for i = #row.bar.calls, 1, -1 do
            local call = row.bar.calls[i]
            if call[1] == "SetStatusBarColor" then return table.concat({ call[2], call[3], call[4] }, ",") end
        end
    end
    check(hue(mark) and hue(mark) == hue(scene.timers.rupture) and hue(mark) ~= hue(scene.timers.sliceAndDice),
        "in the debuff hue, as Rupture")
    check(scene.mark == nil and scene.markCaption == nil, "no icon beside the list")
    local before = scene.rows:GetHeight()
    ns.platform.SetOption("trackers", "deathMark", false)
    check(not mark.shown and scene.timers.adrenalineRush.shown and math.abs(before - scene.rows:GetHeight()) < 0.01,
        "off: the next timer takes its row, six rows still")
    ns.platform.SetOption("trackers", "deathMark", true)
    check(mark.shown and not scene.timers.adrenalineRush.shown, "on again")
    local weapons, stealth, bar = box(scene.weapons), box(scene.stealth), box(scene.bar)
    check(stealth.left > bar.right and stealth.top <= you.bottom and weapons.top < stealth.bottom
        and math.abs(stealth.left - weapons.left) < 0.01, "Stealth right of the column's top, the weapons under it")
    local fight, blocked, bleeding = table.unpack(scene.moments)
    local stealthChip, vanishChip = box(fight.stealth), box(fight.vanish)
    check(fight.stealth.edge.tone == "bad" and fight.vanish.edge.tone == "warn" and stealthChip.right < vanishChip.left,
        "in combat: Stealth in bad, Vanish beside it, warn for a DoT")
    check(math.abs((stealthChip.right - stealthChip.left) - (vanishChip.right - vanishChip.left)) < 0.01
        and math.abs(stealthChip.top - vanishChip.top) < 0.01 and math.abs(stealthChip.bottom - vanishChip.bottom) < 0.01,
        "in combat: Stealth and Vanish one size, in one row")
    check(fight.stealth.icon.texture == C_Spell.GetSpellTexture(ns.data.spells.stealth[1]), "Stealth's own icon")
    local counted = findIn(fight.stealth, function(o) return o.objType == "FontString" and o.text == "4" end)
    check(counted ~= nil, "in combat: Stealth counts the seconds to leaving combat")
    check(blocked.stealth.edge.tone == "bad" and not blocked.vanish and bleeding.stealth.edge.tone == "bad"
        and bleeding.vanish.edge.tone == "warn", "blocked or marked: Stealth bad, no Vanish; a bleed: Stealth bad, Vanish warn")
    for _, ranks in ipairs({ ns.data.spells.faerieFire, ns.data.spells.huntersMark, ns.data.spells.rupture }) do
        local texture = C_Spell.GetSpellTexture(ranks[1])
        check(findIn(scene.stealth, function(o) return o.objType == "Texture" and o.texture == texture end) == nil,
            "no debuff icon in any moment")
    end
    local shown = scene.moment
    check(scene.moments[shown].shown and #scene.moments == 3, "one moment at a time")
    for n, moment in ipairs(scene.moments) do check(moment.shown == (n == shown), "moment " .. n) end
    wow.advance(3.1)
    check(scene.moment == shown % 3 + 1 and scene.moments[scene.moment].shown and not scene.moments[shown].shown,
        "then the next")
    controlIn(rowIn(page, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local pips
    pips, bar = box(scene.pips), box(scene.bar)
    check(pips.right < bar.left and pips.bottom < bar.top and pips.top > bar.bottom, "combo points left of the energy")
    noErrors("the default layout on the stage")
end)

-- A timer's bar color on the Timers tab: the swatch beside its checkbox shows the theme's color and opens the game's
-- color picker; each turn of the wheel saves and paints the row and the picture, Cancel brings back what was there,
-- and picking the color it opened with keeps what was there. The color stays through a theme switch. Right-click brings
-- the theme's back, and the tab's reset every timer's own color and sound.
scenario("settings_timer_color_and_sound", function()
    local ns = boot(nil)
    open()
    local page = choose("Timers")
    local timers = sectionTitled(page, "Timers")
    local swatch = swatchIn(checkboxIn(page, "Rupture").parent)
    local db = UltimateRogueUIDB.features.trackers
    local list = ns.ui.TimerList("timers")
    local rupture, sample = list.byKey.rupture.frame, sceneOf(page).timers.rupture
    local function shows(c) return c and table.concat(c, ",") end
    local function wears(bar)
        local c = lastCall(bar, "SetStatusBarColor")
        return c and table.concat({ c[2], c[3], c[4] }, ",")
    end
    local function themes() return shows(ns.ui.Theme.Color("rupture")) end
    local clicks = lastCall(swatch, "RegisterForClicks")
    check(clicks[2] == "LeftButtonUp" and clicks[3] == "RightButtonUp", "swatch accepts both mouse buttons")
    check(shows(swatch.Color.vertex) == themes(), "the swatch starts with the theme's color")
    swatch.scripts.OnClick(swatch, "LeftButton")
    check(ColorPickerFrame.shown and db.ruptureColor == nil, "the picker opens on the theme's color and saves nothing")
    wow.pickColor(1, 0.5, 0)
    check(shows(db.ruptureColor) == "1,0.5,0" and shows(swatch.Color.vertex) == "1,0.5,0", "a turn of the wheel saves and shows")
    check(wears(rupture.bar) == "1,0.5,0" and wears(sample.bar) == "1,0.5,0", "the row and the picture wear it")
    check(wears(list.byKey.garrote.frame.bar) == shows(ns.ui.Theme.Color("garrote")), "Garrote keeps the theme's")
    wow.colorCancel()
    check(db.ruptureColor == nil and wears(rupture.bar) == themes() and wears(sample.bar) == themes(),
        "Cancel: the theme's color again")
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.pickColor(0.2, 0.6, 1)
    wow.colorOkay()
    check(shows(db.ruptureColor) == "0.2,0.6,1" and not ColorPickerFrame.shown, "Okay keeps it")
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.pickColor(0.3, 0.3, 0.3)
    wow.pickColor(0.2, 0.6, 1)
    wow.colorOkay()
    check(shows(db.ruptureColor) == "0.2,0.6,1", "back to the color it opened with: the same value")
    local general = choose("General")
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("Tech")
    check(wears(rupture.bar) == "0.2,0.6,1", "tech: the player's color stays")
    page = choose("Timers")
    check(shows(swatch.Color.vertex) == "0.2,0.6,1", "and the swatch shows it")
    swatch.scripts.OnClick(swatch, "RightButton")
    check(db.ruptureColor == nil and shows(swatch.Color.vertex) == themes() and wears(rupture.bar) == themes(),
        "right-click: tech's Rupture color")
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.colorOkay()
    check(db.ruptureColor == nil, "opened and closed: still the theme's")
    -- The section's reset: every timer's own color and sound give way to the theme's and the list's.
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.pickColor(1, 0, 0)
    wow.colorOkay()
    local sound = controlIn(checkboxIn(page, "Rupture").parent, "DropdownButton")
    sound:Pick("Bell")
    check(db.ruptureSound == "bell" and shows(db.ruptureColor) == "1,0,0", "Rupture's own color and sound")
    timers.reset:Click()
    check(db.ruptureColor == nil and db.ruptureSound == nil and wears(rupture.bar) == themes(), "reset: both gone")
    check(shows(swatch.Color.vertex) == themes() and sound.text == "Default", "the page shows it")
    -- Sap on the same tab: its color in its head beside its checkbox, and its own section's reset covers it.
    local sap = sectionOf(page, "Sap")
    local sapSwatch = swatchIn(sap.line)
    sapSwatch.scripts.OnClick(sapSwatch, "LeftButton")
    wow.pickColor(0, 1, 0)
    wow.colorOkay()
    check(wears(list.byKey.sap1.bar) == "0,1,0", "Sap's rows wear it")
    check(wears(sceneOf(page).sap.bar) == "0,1,0", "and Sap's row in the picture")
    timers.reset:Click()
    check(wears(list.byKey.sap1.bar) == "0,1,0", "the Timers reset leaves Sap's color")
    sap.reset:Click()
    check(UltimateRogueUIDB.features.sap.color == nil and wears(list.byKey.sap1.bar) == shows(ns.ui.Theme.Color("sap")),
        "Sap's reset: Sap's color the theme's")
    noErrors("picking colors")
end)

-- The Timers picture shows the timer list in the game's order, one Sap row, the named one, and at most six rows:
-- Sap, Rupture, Garrote, Death Mark, Slice and Dice, Expose Armor. Timers turned off make room for the ones after
-- them, down to Ghostly Strike, last and green.
scenario("settings_timers_picture_one_sap_six_rows", function()
    local ns = boot(nil)
    open()
    local scene = sceneOf(choose("Timers"))
    local function shownRows()
        local rows = {}
        for _, child in ipairs(scene.rows.children) do
            if child.shown then rows[#rows + 1] = child end
        end
        table.sort(rows, function(a, b) return select(2, wow.rect(a)) > select(2, wow.rect(b)) end)
        local names = {}
        for i, row in ipairs(rows) do names[i] = row.name.text end
        return table.concat(names, ", "), rows
    end
    check(shownRows() == "Defias Mystic, Rupture, Garrote, Death Mark, Slice and Dice, Expose Armor",
        "one Sap row, then the game's order, six rows: " .. shownRows())
    for _, key in ipairs({ "rupture", "garrote", "deathMark", "sliceAndDice" }) do
        ns.platform.SetOption("trackers", key, false)
    end
    local names, rows = shownRows()
    check(names == "Defias Mystic, Expose Armor, Adrenaline Rush, Blade Flurry, Ghostly Strike",
        "the rest move up: " .. names)
    local r, g, b = 0, 0, 0
    for i = #rows[5].bar.calls, 1, -1 do
        local call = rows[5].bar.calls[i]
        if call[1] == "SetStatusBarColor" then r, g, b = call[2], call[3], call[4]; break end
    end
    check(g > r + 0.2 and g > b + 0.2, "Ghostly Strike green: " .. r .. "," .. g .. "," .. b)
    noErrors("the timers picture")
end)

-- Walks every value of every option of every feature, one change at a time from the defaults, on the tab the feature
-- stands on, and calls visit(scene, what) at the defaults, with each feature turned off, and after each change: each
-- choice of a select or a sound, a toggle flipped, a range at its most and its least, a color picked and given back.
local function walkEveryValue(ns, visit)
    for _, f in ipairs(ns.platform.Features()) do
        local page, section = chooseFeature(ns, f)
        local scene = sceneOf(page)
        check(scene and scene.missing, f.id .. " has a picture")
        local function seen(what) visit(scene, f.id .. " " .. what) end
        seen("defaults")
        section.enable:Click()
        seen("turned off")
        section.enable:Click()
        for _, option in ipairs(f.options) do
            local row = optionRow(section, f, option)
            if option.kind == "select" or option.kind == "sound" or option.kind == "timerSound" then
                local menu = controlIn(row, "DropdownButton")
                local was = menu.text
                for _, choice in ipairs(menu:Choices()) do
                    menu:Pick(choice)
                    seen(option.key .. " = " .. choice)
                end
                menu:Pick(was)
            elseif option.kind == "toggle" then
                local box = checkboxIn(section.body, option.label)
                box:Click()
                seen(option.key .. " flipped")
                box:Click()
            elseif option.kind == "range" then
                local control = sliderIn(row)
                local was = f.db[option.key]
                control:SetValue(option.max)
                seen(option.key .. " at most")
                control:SetValue(option.min)
                seen(option.key .. " at least")
                control:SetValue(was)
            elseif option.kind == "color" then
                local swatch = swatchIn(row)
                swatch.scripts.OnClick(swatch, "LeftButton")
                wow.pickColor(0.2, 0.4, 0.6)
                wow.colorOkay()
                seen(option.key .. " picked")
                swatch.scripts.OnClick(swatch, "RightButton")
                seen(option.key .. " back to the theme")
            end
        end
    end
end

-- Every value of every option of every feature has a picture: the note that names a gap stays empty throughout.
scenario("settings_preview_knows_every_value", function()
    local ns = boot(nil)
    open()
    walkEveryValue(ns, function(scene, what)
        check(scene.missing.text == "", what .. ": " .. tostring(scene.missing.text))
    end)
    noErrors("turning every option")
end)

scenario("settings_dr_used_categories", function()
    boot(nil)
    open()
    local page = choose("CC")
    local section = sectionTitled(page, "Diminishing Returns")
    local scene = sceneOf(page)
    check(#rowsOf(section) == 1 and rowIn(section.body, "Position"), "only the position setting remains")
    check(scene.cells.width == 3 * 28, "three used categories in 28px columns")
    local icons = 0
    for _, child in ipairs(scene.cells.children) do
        if child.icon then
            icons = icons + 1
            check(child._points[1][4] == (icons - 0.5) * 28, "each icon centred in its column")
        end
    end
    check(icons == 3, "no icon for unused Blind")
    -- The tones say what the next control does: 50% still holds, 25% is risky, immune fails.
    local tones = {}
    for _, child in ipairs(scene.cells.children) do
        if rawget(child, "tone") then tones[#tones + 1] = child.text.text .. "=" .. child.tone end
    end
    check(table.concat(tones, ",") == "50%=normal,25%=warn,0%=bad", "the theme's tones: " .. table.concat(tones, ","))
    -- The immune cell is crossed out, and every cell carries its seconds to the reset.
    local crossed, times = {}, {}
    for _, child in ipairs(scene.cells.children) do
        if child.icon then
            crossed[#crossed + 1] = tostring(child.cross.shown)
            for _, part in ipairs(child.children) do
                if rawget(part, "tone") and part.text then times[#times + 1] = part.text.text end
            end
        end
    end
    check(table.concat(crossed, ",") == "false,false,true", "only immune crossed: " .. table.concat(crossed, ","))
    check(table.concat(times, ",") == "12,7,15", "seconds on the icons: " .. table.concat(times, ","))
    local position = controlIn(rowIn(page, "Position"), "DropdownButton")
    check(scene.cells._points[1][2] == scene.picked and scene.sapSlot._points[1][2] == scene.cells,
        "on every plate by default: past Pick Pocket's mark, Sap Helper's slot last, as in the game")
    position:Pick("On screen")
    check(scene.cells._points[1][2] == scene.world, "on the screen")
    position:Pick("On target nameplate")
    check(scene.cells._points[1][2] == scene.picked, "cells move back beside the plate")
    noErrors("DR preview")
end)

-- On the stage Pick Pocket's mark stands beside the target's health bar where Sap Helper's marks stand, on their side:
-- next to the bar, Sap Helper's slot, where Sap shows crossed out or plain, past it; either alone takes the spot next to
-- the bar.
scenario("settings_pick_pocket_picture_beside_sap_helper", function()
    local ns = boot(nil)
    open()
    local scene = sceneOf(choose("Bags & Weapons"))
    local picked, fighting, plate = scene.picked, scene.sapSlot, scene.plate
    local function nextTo(mark, side)
        local p = mark._points[1]
        local want = ({ LEFT = { "RIGHT", "LEFT" }, RIGHT = { "LEFT", "RIGHT" } })[side]
        return mark.shown and p[1] == want[1] and p[2] == plate and p[3] == want[2]
    end
    local function past(side)
        local p = fighting._points[1]
        return fighting.shown and p[2] == (side == "LEFT" and scene.cells or picked) and p[1] == (side == "LEFT" and "RIGHT" or "LEFT")
    end
    check(nextTo(picked, "LEFT") and past("LEFT"), "by default: Pick Pocket next to the bar, the DR cells, Sap Helper's mark last")
    ns.platform.SetOption("combat-indicator", "side", "RIGHT")
    check(nextTo(picked, "RIGHT") and past("RIGHT"), "Sap Helper on the right: both on the right")
    ns.platform.SetEnabled("combat-indicator", false)
    check(nextTo(picked, "LEFT") and not fighting.shown, "Sap Helper off: Pick Pocket alone, on the left")
    ns.platform.SetEnabled("combat-indicator", true)
    ns.platform.SetEnabled("pick-pocket", false)
    check(nextTo(fighting, "RIGHT") and not picked.shown, "Pick Pocket off: Sap Helper's mark next to the bar")
    check(scene.cells._points[1][2] == plate and scene.cells._points[1][1] == "RIGHT",
        "Sap Helper on the right: the DR cells alone left of the plate")
    noErrors("Pick Pocket beside Sap Helper on the stage")
end)

-- Picture geometry. A box is { left, bottom, right, top } in UIParent units.
local function boxOf(l, b, w, hgt) return { left = l, bottom = b, right = l + w, top = b + hgt } end
local function union(a, b)
    if not a then return b end
    if not b then return a end
    return { left = math.min(a.left, b.left), bottom = math.min(a.bottom, b.bottom), right = math.max(a.right, b.right),
        top = math.max(a.top, b.top) }
end
local function meet(a, b)
    local m = { left = math.max(a.left, b.left), bottom = math.max(a.bottom, b.bottom), right = math.min(a.right, b.right),
        top = math.min(a.top, b.top) }
    if m.right - m.left > 0.5 and m.top - m.bottom > 0.5 then return m end
end
local function showBox(a) return ("%.0f..%.0f x %.0f..%.0f"):format(a.left, a.right, a.bottom, a.top) end

-- What a font string covers: the stub knows no glyphs, so a character is 0.6 of the font's size wide and a line its
-- size and 3 tall. A width set on the string wraps the text into it. The size comes from SetFont, or from the name of
-- the font object: Small 10, Large 16, Huge 20, otherwise 12.
local function fontSize(text)
    if rawget(text, "font") then return text.font[2] end
    local name = tostring(rawget(text, "fontObject") or "")
    return name:find("Huge") and 20 or name:find("Large") and 16 or name:find("Small") and 10 or 12
end
local function textBox(text)
    local value = tostring(rawget(text, "text") or "")
    if value == "" then return nil end
    local size = fontSize(text)
    local lines, natural = 0, 0
    for line in (value .. "\n"):gmatch("([^\n]*)\n") do
        lines = lines + 1
        natural = math.max(natural, #line * size * 0.6)
    end
    local width, height = rawget(text, "width"), rawget(text, "height")
    if width and width > 0 then
        lines = math.max(lines, math.ceil(natural / width))
    else
        width = natural
    end
    if not (height and height > 0) then height = lines * (size + 3) end
    local keepW, keepH = rawget(text, "width"), rawget(text, "height")
    text.width, text.height = width, height
    local l, b, w, hgt = wow.rect(text)
    text.width, text.height = keepW, keepH
    if l then return boxOf(l, b, w, hgt) end
end

local function blend(region)
    local call = lastCall(region, "SetBlendMode")
    return call and call[2]
end
-- A region that draws: a texture with a file, an atlas or a color, a font string with text, a status bar, a model, a
-- frame with a backdrop. A mask draws nothing, nor does a plain frame.
local function draws(o)
    if o.objType == "Texture" then return o.texture ~= nil or o.color ~= nil end
    return o.objType == "FontString" or o.objType == "StatusBar" or o.objType == "PlayerModel"
        or rawget(o, "backdrop") ~= nil
end
-- Light added over the picture, as glows are: an ADD texture, or a status bar whose fill is one.
local function isLight(o)
    if blend(o) == "ADD" then return true end
    local fill = o.objType == "StatusBar" and rawget(o, "fill")
    return fill and blend(fill) == "ADD" or false
end
local function staticBox(o)
    if o.objType == "FontString" then return textBox(o) end
    local l, b, w, hgt = wow.rect(o)
    if l and w > 0 and hgt > 0 then return boxOf(l, b, w, hgt) end
end
-- The chain from o up to stop, stop left out.
local function chain(o, stop)
    local list = {}
    while o and o ~= stop do
        list[#list + 1] = o
        o = o.parent
    end
    return list
end
-- Whether o shows at rest: shown with every parent up to stop, and no alpha of 0 on the way, which only an animation
-- lifts, as with an effect waiting for its turn.
local function atRest(o, stop)
    for _, a in ipairs(chain(o, stop)) do
        if rawget(a, "alpha") == 0 then return false end
        local from = rawget(a, "alphaFrom")
        if from and from[1] == false and from[3] == 0 then return false end
    end
    return true
end
local function shownUpTo(o, stop)
    for _, a in ipairs(chain(o, stop)) do
        if not a.shown then return false end
    end
    return true
end

-- The animation groups that play: those played since played was taken (a table of group -> plays, see playsIn), and
-- the loops that run. An effect built for an animation chosen earlier stays, but no longer plays.
local function playsIn(root)
    local plays = {}
    for _, o in ipairs(descendants(root)) do
        if o.objType == "AnimationGroup" then plays[o] = rawget(o, "plays") or 0 end
    end
    return plays
end
local function plays(group, played)
    if (rawget(group, "plays") or 0) > (played[group] or 0) then return true end
    local looping = lastCall(group, "SetLooping")
    return group.playing == true and looping ~= nil and looping[2] ~= "NONE"
end

-- The largest scale one group's Scale animations on target reach, their steps in order, each step starting where the
-- one before ended.
local function peakScale(anims)
    table.sort(anims, function(x, y) return x.order < y.order end)
    local now, peak, i = 1, 1, 1
    while anims[i] do
        local order, ends = anims[i].order, now
        while anims[i] and anims[i].order == order do
            peak = math.max(peak, now * anims[i].from, now * anims[i].to)
            ends = math.max(ends, now * anims[i].to)
            i = i + 1
        end
        now = ends
    end
    return peak
end

-- How far the animations that move region could take it: every Scale, Rotation and Translation animation of a group
-- that plays, whose target is region or one of its parents, the target being the group's owner when the animation
-- names none. From region outward, each target's own animations act on the box: a scale grows it about the target's
-- centre by the most any of its groups reaches; a rotation by the box's diagonal; a translation sweeps it along the
-- offset. Then each parent that clips its children cuts the box to its own.
local function reach(region, stop, box, played)
    local ancestors = chain(region, stop)
    local on = {}
    for _, a in ipairs(ancestors) do on[a] = { scale = 1, moves = {} } end
    for _, owner in ipairs(ancestors) do
        for _, group in ipairs(owner.children) do
            if group.objType == "AnimationGroup" and plays(group, played) then
                local scales = {}
                for _, anim in ipairs(group.children) do
                    local target = lastCall(anim, "SetTarget")
                    target = target and target[2] or owner
                    local at = on[target]
                    if at then
                        if anim.animType == "Scale" then
                            local from, to = lastCall(anim, "SetScaleFrom"), lastCall(anim, "SetScaleTo")
                            scales[target] = scales[target] or {}
                            table.insert(scales[target], { order = (lastCall(anim, "SetOrder") or { nil, 1 })[2],
                                from = from and from[2] or 1, to = to and to[2] or 1 })
                        elseif anim.animType == "Rotation" then
                            at.rotate = true
                        elseif anim.animType == "Translation" then
                            local offset = lastCall(anim, "SetOffset")
                            if offset then table.insert(at.moves, { offset[2], offset[3] }) end
                        end
                    end
                end
                for target, anims in pairs(scales) do on[target].scale = math.max(on[target].scale, peakScale(anims)) end
            end
        end
    end
    for _, a in ipairs(ancestors) do
        local at = on[a]
        local l, b, w, hgt = wow.rect(a)
        local x, y = l and l + w / 2, l and b + hgt / 2
        if at.scale > 1 and x then
            local f = at.scale
            box = union(box, { left = x + (box.left - x) * f, right = x + (box.right - x) * f,
                bottom = y + (box.bottom - y) * f, top = y + (box.top - y) * f })
        end
        if at.rotate then
            local cx, cy = (box.left + box.right) / 2, (box.bottom + box.top) / 2
            local half = math.sqrt((box.right - box.left) ^ 2 + (box.top - box.bottom) ^ 2) / 2
            box = union(box, { left = cx - half, right = cx + half, bottom = cy - half, top = cy + half })
        end
        local swept = box
        for _, move in ipairs(at.moves) do
            local scale = a:GetEffectiveScale()
            local dx, dy = move[1] * scale, move[2] * scale
            swept = union(swept, { left = box.left + dx, right = box.right + dx, bottom = box.bottom + dy,
                top = box.top + dy })
        end
        box = swept
        local clips = lastCall(a, "SetClipsChildren")
        if a ~= region and clips and clips[2] then
            local l, b, w, hgt = wow.rect(a)
            if l then box = meet(box, boxOf(l, b, w, hgt)) end
            if not box then return nil end
        end
    end
    return box
end

-- The parts of the stage: each frame, texture and text in its world, each one in the column under you, and each text
-- and frame on the scene itself, such as the notes. A part's name is the scene's field that holds it, or its text.
local function partsOf(scene)
    local names = {}
    for key, value in pairs(scene) do
        if type(value) == "table" and rawget(value, "objType") then names[value] = key end
    end
    local list = {}
    local function add(o)
        if o == scene.world or not o.shown or o.objType == "AnimationGroup" then return end
        local name = names[o] or (o.objType == "FontString" and ("%q"):format(tostring(o.text))) or o.objType
        list[#list + 1] = { obj = o, name = name }
    end
    for _, o in ipairs(scene.world.children) do
        if o == scene.column then
            for _, part in ipairs(o.children) do add(part) end
        else
            add(o)
        end
    end
    for _, o in ipairs(scene.children) do add(o) end
    return list
end

-- Everything in the picture stays MARGIN pixels inside its frame, effects at their furthest included; parts do not
-- cover one another at rest, light such as glows aside, unless allowed names the pair; and no text covers another.
local MARGIN = 6
local function laidOut(scene, what, allowed, played)
    local check = os.getenv("SOFT") and function(c, m) if not c then io.stderr:write(m, "\n") end end or check
    allowed = allowed or {}
    local fl, fb, fw, fh = wow.rect(scene.parent)
    local scale = scene:GetEffectiveScale()
    local frame = boxOf(fl + MARGIN * scale, fb + MARGIN * scale, fw - 2 * MARGIN * scale, fh - 2 * MARGIN * scale)
    local bodies, texts = {}, {}
    for _, part in ipairs(partsOf(scene)) do
        local body
        for _, o in ipairs({ part.obj, table.unpack(descendants(part.obj)) }) do
            if draws(o) and shownUpTo(o, scene) then
                local box = staticBox(o)
                local far = box and reach(o, scene, box, played)
                if far then
                    check(far.left >= frame.left - 1e-6 and far.right <= frame.right + 1e-6 and far.bottom >= frame.bottom - 1e-6
                        and far.top <= frame.top + 1e-6, ("%s: %s of %s reaches %s, outside the picture's %s"):format(what,
                        o.objType, part.name, showBox(far), showBox(frame)) .. (os.getenv("SOFT") and (" " .. tostring(o.texture) .. " box " .. showBox(box)) or ""))
                end
                if box and atRest(o, scene) and not isLight(o) then
                    body = union(body, box)
                    if o.objType == "FontString" then texts[#texts + 1] = { box = box, name = part.name, text = o.text } end
                end
            end
        end
        if body then bodies[#bodies + 1] = { box = body, name = part.name } end
    end
    for i = 1, #bodies do
        for j = i + 1, #bodies do
            local a, b = bodies[i], bodies[j]
            local pair = a.name < b.name and a.name .. "+" .. b.name or b.name .. "+" .. a.name
            local m = meet(a.box, b.box)
            check(not m or allowed[pair], ("%s: %s %s covers %s %s"):format(what, a.name, showBox(a.box), b.name, showBox(b.box)))
        end
    end
    for i = 1, #texts do
        for j = i + 1, #texts do
            local a, b = texts[i], texts[j]
            check(not meet(a.box, b.box), ("%s: the text %q in %s %s covers %q in %s %s"):format(what, a.text, a.name,
                showBox(a.box), b.text, b.name, showBox(b.box)))
        end
    end
end

-- The parts the stage puts over one another on purpose: the CC icon on the middle of each enemy's body.
local OVERLAPS = { ["cc+enemy"] = true, ["beast+beastCc"] = true, ["box+slot"] = true }

-- Plays the points of an animated picture through a full row and back, so every effect the chosen animation draws is
-- built and sized by the points it plays on.
local function playThrough(scene)
    local tick = scene.scripts.OnUpdate
    if not tick then return end
    for _ = 1, 6 do
        tick(scene, 2)
        wow.advance(0.5)
    end
end

-- The stage stays inside its frame and keeps its parts apart, with any section lit, at every value the walk above turns,
-- with the chosen animation played through and each moment of the Stealth frame. Resources goes further: every energy
-- and combo placement, at the defaults and with the bar and the points at their biggest, the glow and each animation
-- on. General: each theme, animation off, every column width and scale.
scenario("settings_pictures_stay_inside_and_apart", function()
    local ns = boot(nil)
    open()
    local function fits(scene, what)
        local played = playsIn(scene)
        playThrough(scene)
        for moment = 1, #scene.moments do
            scene:ShowMoment(moment)
            laidOut(scene, what .. ", Stealth moment " .. moment, OVERLAPS, played)
        end
    end
    walkEveryValue(ns, fits)

    local enemies = choose("CC")
    local helper = sectionTitled(enemies, "Sap Helper")
    local side = controlIn(rowIn(helper.body, "Nameplate side"), "DropdownButton")
    sliderIn(rowIn(helper.body, "Icon size")):SetValue(40)
    for _, edge in ipairs(side:Choices()) do
        side:Pick(edge)
        fits(sceneOf(enemies), "Sap Helper at 40, " .. edge)
    end
    helper.reset:Click()

    -- Lockpicking's grid, every box queued, one by one.
    local bags = choose("Bags & Weapons")
    local lockpick = sectionTitled(bags, "Lockpicking")
    checkboxIn(lockpick.body, "Queue new boxes for deletion"):Click()
    for key, cell in pairs(sceneOf(bags).boxes.cells) do
        checkboxIn(lockpick.body, cell.option.label):Click()
        fits(sceneOf(bags), "lockpick, queued up to " .. key)
    end
    lockpick.reset:Click()

    local page = choose("Resources")
    local scene = sceneOf(page)
    local energy = controlIn(rowIn(page, "Energy bar"), "DropdownButton")
    local combo = controlIn(rowIn(page, "Combo points"), "DropdownButton")
    local effect = controlIn(rowIn(page, "Combo animation"), "DropdownButton")
    local health = controlIn(rowIn(page, "Health bar"), "DropdownButton")
    local onPlate = controlIn(rowIn(page, "Combo points on target nameplate"), "DropdownButton")
    -- Every place of every part, with the plate's row of points in each place of plates, or where it stands.
    local function everyPlace(how, plates)
        for _, e in ipairs(energy:Choices()) do
            energy:Pick(e)
            for _, c in ipairs(combo:Choices()) do
                combo:Pick(c)
                for _, cp in ipairs(plates or { false }) do
                    if cp then onPlate:Pick(cp) end
                    for _, hp in ipairs(health:Choices()) do
                        health:Pick(hp)
                        fits(scene, ("resources %s, health %s, energy %s, combo %s, on the plate %s"):format(how, hp,
                            e, c, cp or "as it stands"))
                    end
                end
            end
        end
    end
    everyPlace("at the defaults", onPlate:Choices())
    choose("Resources")
    sliderIn(rowIn(page, "Width")):SetValue(400)
    sliderIn(checkboxIn(page, "Show energy value").parent):SetValue(40)
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(32)
    sliderIn(checkboxIn(page, "Show health percent").parent):SetValue(40)
    check(scene.pips.fullGlow, "full glow enabled for the animation walk")
    -- Everything the section adds on at once: the swing timer, the pulse, the light, beside the Riposte cue.
    checkboxIn(page, "Swing timer under the bars"):Click()
    sliderIn(rowIn(page, "Pulse below this health % (0: never)")):SetValue(50)
    wow.known[1758], wow.costs[1758] = true, 40
    controlIn(rowIn(page, "Light the energy at the cost of"), "DropdownButton"):Pick("Sinister Strike (40)")
    energy:Pick("On screen")
    health:Pick("On screen")
    -- Both rows of points at once: the plate's under its cast bar, the other wherever the walk puts it.
    onPlate:Pick("Below")
    check(scene.swing.shown and scene.cue.shown and scene.kick.shown, "the swing and the cues in the walk")
    for _, choice in ipairs(effect:Choices()) do
        effect:Pick(choice)
        everyPlace("at the biggest, " .. choice)
    end

    local general = choose("General")
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    for _, name in ipairs(theme:Choices()) do
        theme:Pick(name)
        fits(scene, "general, theme " .. name)
    end
    checkboxIn(general, "Animation"):Click()
    fits(scene, "general, animation off")
    local narrow, wide = ns.ui.anchors.Column.Widths()
    local small, big = ns.ui.anchors.Scales()
    for _, width in ipairs({ narrow, h.defaults.width, wide }) do
        for _, scale in ipairs({ small, 1, big }) do
            -- The timers as wide as the resources, then the other way round from them.
            ns.platform.SetOption("resources", "width", width)
            ns.platform.SetOption("trackers", "width", scale == 1 and narrow + wide - width or width)
            sliderIn(rowIn(general, "Scale")):SetValue(scale)
            choose("General")
            fits(scene, ("general, column %d wide, scale %g"):format(width, scale))
            choose("Resources")
            fits(scene, ("under you, column %d wide, scale %g"):format(width, scale))
            choose("General")
        end
    end
    noErrors("laying out the stage")
end)

-- The stage lights what the mouse is on: over a section, its head or any of its rows, that feature's parts show in
-- full with its labels, every other feature's parts dimmed and their labels hidden; with the mouse anywhere else, every
-- feature on the tab is lit. On General every part shows in full, with no label.
scenario("settings_stage_lights_the_section_under_the_mouse", function()
    local ns = boot(nil)
    open()
    local scene = sceneOf(shownPage())
    -- lit: the set of feature ids lit, nil for every part.
    local function lights(lit, what)
        for owner, frames in pairs(scene.parts) do
            for _, frame in ipairs(frames) do
                check((frame.alpha == 1) == (lit == nil or lit[owner] == true),
                    what .. ": " .. owner .. " at " .. tostring(frame.alpha))
            end
        end
        for owner, labels in pairs(scene.labels) do
            for _, label in ipairs(labels) do
                check(not label.shown or (lit ~= nil and lit[owner]), what .. ": no label of " .. owner)
            end
        end
    end
    lights(nil, "General")
    check(scene.motion.shown and scene.lock.shown, "General: the theme's two states")
    for _, place in ipairs(PLACES) do
        local page = choose(place.title)
        local tab = {}
        for _, id in ipairs(place.features) do tab[id] = true end
        lights(tab, place.title .. ", the mouse off the window: the whole tab")
        check(not scene.motion.shown, place.title .. ": no General state")
        for _, section in ipairs(page.sections) do
            local id = section.feature.id
            check(scene.parts[id] and #scene.parts[id] > 0, id .. ": has parts on the stage")
            hover(section.head)
            lights({ [id] = true }, place.title .. ", the mouse over the head of " .. id)
            local last
            for _, row in ipairs(rowsOf(section)) do
                if row.shown then last = row end
            end
            if last then
                hover(last)
                lights({ [id] = true }, place.title .. ", the mouse over the last row of " .. id)
                -- A control in a row takes the mouse from the row, and the light stays.
                local control = findIn(last, function(o) return o.objType ~= "FontString" and o.objType ~= "Texture" end)
                if control and wow.rect(control) then
                    hover(control)
                    lights({ [id] = true }, place.title .. ", the mouse over a control of " .. id)
                end
            end
        end
        -- Between two sections the light stays on the upper one rather than flicker to the whole tab.
        local upper, lower = page.sections[1], page.sections[2]
        if lower then
            local l, b = wow.rect(upper.body)
            local _, hb, _, hh = wow.rect(lower.head)
            wow.cursor = { l + 10, (b + hb + hh) / 2 }
            wow.advance(0.05)
            lights({ [upper.feature.id] = true }, place.title .. ", the mouse between two sections")
        end
        hover(page.picture)
        lights(tab, place.title .. ", the mouse on the picture: the whole tab")
        wow.cursor = { 1, 1 }
        wow.advance(0.05)
        lights(tab, place.title .. ", the mouse off the window")
    end
    -- A label shows next to its part while its feature is lit.
    local page = choose("Timers")
    check(scene.labels.trackers == nil, "Timers lit: no caption, every row names itself")
    noErrors("lighting the stage")
end)

-- The pictures are drawn by the theme's widgets: a theme switch restyles them, round points become square, and the
-- general picture shows the animation, the lock and the scale.
scenario("settings_preview_wears_the_theme", function()
    local ns = boot(nil)
    open()
    local general = shownPage()
    local overview = sceneOf(general)
    check(overview.pips.shape == "round" and ns.ui.Theme.Applied(overview.pips) == "blizzard", "round points in blizzard")
    local resources = sceneOf(choose("Resources"))
    check(resources == overview and resources.pips.shape == "round", "one stage on every tab")
    choose("General")
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("Tech")
    check(overview.pips.shape == "square" and resources.pips.shape == "square", "square points in tech")
    check(ns.ui.Theme.Applied(resources.bar) == "tech", "the bar wears tech")
    check(overview.motion.text:find("^Animation on"), "animation on")
    checkboxIn(general, "Animation"):Click()
    check(overview.motion.text:find("^Animation off"), "the picture says the animation is off")
    -- Every timer on fills the stage, so the picture shows the screen's scale where it is smaller than its own.
    sliderIn(rowIn(general, "Scale")):SetValue(0.5)
    check(math.abs(overview.column.scale - 0.5) < 1e-6, "the column takes the scale: " .. overview.column.scale)
    check(overview.lock.text == "Frames locked", "locked")
    buttonIn(general, "Move frames"):Click()
    check(overview.lock.text:find("unlocked"), "the picture says the frames are unlocked")
    SlashCmdList.ULTIMATEROGUEUI("lock")
    check(UltimateRogueUISettingsFrame.shown and overview.lock.text == "Frames locked", "locked: the window back")
    -- The sample moves while the page shows: the points change as in a fight.
    local points = overview.pips.points
    wow.advance(1.6)
    check(overview.pips.points ~= points, "the points move")
    noErrors("switching the theme")
end)

-- A pick plays the preset once, the speaker beside every sound dropdown plays the saved one again, "No sound" is
-- silent, all through platform.Sound.
scenario("settings_sound_pick_plays_and_speaker_replays", function()
    local ns = boot(nil)
    open()
    local speakers = 0
    local function speakerOf(row)
        local menu = controlIn(row, "DropdownButton")
        return findIn(row, function(o) return o.objType == "Button" and o._points[1] and o._points[1][2] == menu end), menu
    end
    for _, f in ipairs(ns.platform.Features()) do
        local _, section = chooseFeature(ns, f)
        for _, option in ipairs(f.options) do
            if option.kind == "sound" or option.kind == "timerSound" then
                check(speakerOf(optionRow(section, f, option)), f.id .. "." .. option.key .. ": a speaker beside the dropdown")
                speakers = speakers + 1
            end
        end
    end
    check(speakers >= 10, "sound options found: " .. speakers)
    local page = choose("Timers")
    local speaker, menu = speakerOf(sectionOf(page, "Sap").line)
    check(lastCall(speaker, "SetNormalAtlas")[2] == "voicechat-icon-speaker", "the game's speaker icon")
    local played = #wow.sounds
    menu:Pick("Bell")
    check(#wow.sounds == played + 1 and wow.sounds[#wow.sounds].file == 566558 and wow.sounds[#wow.sounds].channel == "Master",
        "a pick plays the preset once")
    check(UltimateRogueUIDB.features.sap.sound == "bell", "and saves it")
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(#wow.sounds == played + 2 and wow.sounds[#wow.sounds].file == 566558, "the speaker plays it again")
    menu:Pick("No sound")
    check(UltimateRogueUIDB.features.sap.sound == false and #wow.sounds == played + 2, "No sound plays nothing")
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(#wow.sounds == played + 2, "nor does the speaker")
    -- A timer's own sound follows the timer list's until it gets one: the pick and the speaker play the list's.
    check(menu:Choices()[1] == "Default", "a timer's sound starts with the list's")
    menu:Pick("Default")
    check(UltimateRogueUIDB.features.sap.sound == nil and wow.sounds[#wow.sounds].file == 567458 and #wow.sounds == played + 3,
        "Default saves nil and plays the list's alarm3")
    local listSpeaker, listMenu = speakerOf(rowIn(sectionOf(page, "Timers").body, "Default sound"))
    check(listMenu.text == "Alarm clock" and listMenu:Choices()[1] == "No sound", "Timers: the timer list's sound")
    listMenu:Pick("Flag taken")
    check(UltimateRogueUIDB.listSounds.timers == "flagTaken" and wow.sounds[#wow.sounds].file == 569200, "picked and played")
    listSpeaker.scripts.OnClick(listSpeaker, "LeftButton")
    check(wow.sounds[#wow.sounds].file == 569200 and #wow.sounds == played + 5, "its speaker plays it again")
    page = choose("Timers")
    speaker = speakerOf(sectionOf(page, "Sap").line)
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(wow.sounds[#wow.sounds].file == 569200, "Sap's speaker plays the list's new sound")
    speaker.scripts.OnEnter(speaker)
    check(GameTooltip.shown and GameTooltip.text == "Play the sound", "the speaker says what it does")
    speaker.scripts.OnLeave(speaker)
    noErrors("playing sounds")
end)

-- Reset to defaults in a feature's section: its options, enabled and its places on the screen; the rest of its
-- settings, such as the chosen poisons, stay.
scenario("settings_reset_feature_to_defaults", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local section = sectionOf(page, "Resources")
    local db = UltimateRogueUIDB.features.resources
    -- Combo points on their own, and a drag saved another place for them; the next settings change puts them there.
    controlIn(rowIn(page, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local frame = h.screenFrame("Combo Points")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 96, 96 }
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(20)
    check(frame._points[1][4] == 96, "moved")
    checkboxIn(page, "Energy cost marks"):Click()
    sliderIn(rowIn(page, "Width")):SetValue(250)
    section.enable:Click()
    check(db.enabled == false, "off")
    section.reset:Click()
    check(db.enabled == true and db.comboSize == h.defaults.comboSize and db.costMarks == false
        and db.combo == "with-energy" and db.width == h.defaults.width, "options back, the width too")
    check(db.comboLayout.point[4] == h.defaults.soloX and db.comboLayout.point[5] == -88, "the place back")
    check(h.overlayOf(frame).pinned == false and frame.parent ~= UIParent, "the points back with the energy")
    check(section.enable:GetChecked() and not checkboxIn(page, "Energy cost marks"):GetChecked(),
        "the checkboxes show it")
    check(controlIn(rowIn(page, "Combo points"), "DropdownButton").text == "Above the bars", "the dropdown shows it")
    check(sliderIn(checkboxIn(page, "Glow at full combo points").parent).Labels[2].text == tostring(h.defaults.comboSize),
        "the slider shows it")
    check(sceneOf(page).bar.width == h.defaults.width and sceneOf(page).bar.shown, "the picture shows it")
    check(tabFor("Resources").label.fontObject == "GameFontHighlight", "the tab is lit")
    -- Weapons: the warning goes back, the poisons picked for each hand stay.
    local weapons = sectionOf(choose("Bags & Weapons"), "Poisons & Buffs")
    local wdb = UltimateRogueUIDB.features.weapons
    wdb.choice[16] = 8928
    sliderIn(rowIn(weapons.body, "Warn before it ends (min, 0: never)")):SetValue(10)
    weapons.reset:Click()
    check(wdb.warnMinutes == 3 and wdb.choice[16] == 8928, "the warning back, the chosen poison kept")
    -- Another feature's settings stay as they are.
    check(UltimateRogueUIDB.features.dr.enabled == true, "untouched")
    noErrors("resetting features")
end)

-- In combat a reset saves at once and the page shows it; the features and their frames take it at once too.
scenario("settings_reset_in_combat_applies_at_once", function()
    local ns, logs = bootSettings()
    open()
    local resources = choose("Resources")
    controlIn(rowIn(resources, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local frame = h.screenFrame("Combo Points")
    UltimateRogueUIDB.features.resources.comboLayout.point = { "CENTER", "UIParent", "CENTER", 96, 96 }
    sliderIn(checkboxIn(resources, "Glow at full combo points").parent):SetValue(20)
    local page = choose("Test fake")
    controlIn(rowIn(page, "Side"), "DropdownButton"):Pick("Right")
    checkboxIn(page, "Enabled"):Click()
    local heard = #logs.fake
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    sectionOf(page, "Test fake").reset:Click()
    check(UltimateRogueUIDB.features.fake.side == "LEFT" and UltimateRogueUIDB.features.fake.enabled == true, "saved at once")
    check(checkboxIn(page, "Enabled"):GetChecked() and controlIn(rowIn(page, "Side"), "DropdownButton").text == "Left",
        "the page shows the defaults at once")
    check(#logs.fake == heard + 1 and logs.fake[#logs.fake] == "enable",
        "the feature starts again at once: " .. table.concat(logs.fake, ","))
    resources = choose("Resources")
    sectionOf(resources, "Resources").reset:Click()
    check(UltimateRogueUIDB.features.resources.comboLayout.point[4] == h.defaults.soloX, "the place saved at once")
    check(not h.overlayOf(frame).pinned and UltimateRogueUIDB.features.resources.combo == "with-energy",
        "the points back with the energy at once")
    noErrors("resetting in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#logs.fake == heard + 1, "nothing more after combat: " .. table.concat(logs.fake, ","))
    noErrors("after combat")
end)

-- General's own reset, in its head, covers the theme, the animation, the lock, the scale, the column's place and the
-- parts' own places.
-- "Reset all settings...", under the tab list and on no page, asks first and then resets the timer list's
-- default sound and the features too.
scenario("settings_reset_everything_asks_first", function()
    local ns = boot(nil)
    local w = open()
    local general = shownPage()
    local list = ns.ui.TimerList("timers")
    local everything = buttonIn(w, "Reset all settings...")
    check(everything, "one control for the whole window")
    for _, child in ipairs(w.Inset.children) do
        check(not buttonIn(child, "Reset all settings...") and not buttonIn(child, "Reset everything..."),
            "on no page")
    end
    check(not buttonIn(w, "Reset to defaults"), "no reset button with that text anywhere")
    local function mess()
        controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("Tech")
        checkboxIn(general, "Animation"):Click()
        buttonIn(general, "Move frames"):Click()
        sliderIn(rowIn(general, "Scale")):SetValue(1.3)
        list:SetSound("bell")
        UltimateRogueUIDB.column.point = { "TOP", "UIParent", "CENTER", 40, 40 }
        local mover = h.overlayOf(h.box("timers"))
        wow.cursor = { 683, 384 }
        mover.scripts.OnDragStart(mover)
        wow.cursor = { 683 + 64, 384 }
        wow.advance(0.05)
        mover.scripts.OnDragStop(mover)
        check(type(UltimateRogueUIDB.column.free) == "table", "the parts free")
        ns.platform.SetOption("sap", "sound", "bell")
        ns.platform.SetEnabled("dr", false)
    end
    local function generalIsDefault(when)
        check(UltimateRogueUIDB.theme == "blizzard" and ns.ui.Theme.Current() == "blizzard", when .. ": the default theme")
        check(next(UltimateRogueUIDB.animations) == nil and ns.ui.Theme.Animated(), when .. ": every theme animates")
        check(UltimateRogueUIDB.locked == true and ns.ui.anchors.IsLocked(), when .. ": locked")
        check(ns.ui.anchors.Scale() == 1 and UltimateRogueUIDB.scale == 1 and h.column().scale == 1, when .. ": scale 1")
        local point = UltimateRogueUIDB.column.point
        check(point[1] == "TOP" and point[4] == 0 and point[5] == -104, when .. ": the column in its place")
        check(h.column()._points[1][1] == "TOP" and h.column()._points[1][4] == 0, when .. ": and on the screen there")
        check(UltimateRogueUIDB.column.free == nil and ns.ui.anchors.Column.Parts().timers.parent == h.column(),
            when .. ": the parts back in the column")
        check(controlIn(rowIn(general, "Theme"), "DropdownButton").text == "Blizzard"
            and buttonIn(general, "Move frames") and checkboxIn(general, "Animation"):GetChecked()
            and sliderIn(rowIn(general, "Scale")).Labels[2].text == "1.0", when .. ": the page shows it")
    end
    mess()
    general.sections[1].reset:Click()
    generalIsDefault("General's reset")
    check(UltimateRogueUIDB.features.sap.sound == "bell" and UltimateRogueUIDB.features.dr.enabled == false, "the features keep theirs")
    check(list:Sound() == "bell", "the timers keep their default sound")

    mess()
    everything:Click()
    local popup = wow.popups[#wow.popups]
    check(popup and popup.which == "ULTIMATEROGUEUI_RESET_ALL" and popup.shown, "it asks first")
    local dialog = StaticPopupDialogs.ULTIMATEROGUEUI_RESET_ALL
    check(dialog.button1 == "Reset everything" and dialog.button2 == "Cancel" and dialog.hideOnEscape, "yes or cancel")
    check(UltimateRogueUIDB.theme == "tech" and UltimateRogueUIDB.features.sap.sound == "bell", "nothing reset before the answer")
    popup:Hide()
    check(UltimateRogueUIDB.theme == "tech", "cancelled: nothing reset")
    everything:Click()
    check(wow.acceptPopup("ULTIMATEROGUEUI_RESET_ALL"), "accepted")
    generalIsDefault("everything reset")
    check(list:Sound() == "alarm3" and UltimateRogueUIDB.listSounds.timers == nil, "the timers ring alarm3 again")
    check(UltimateRogueUIDB.features.sap.sound == nil and UltimateRogueUIDB.features.dr.enabled == true
        and UltimateRogueUIDB.features.resources.comboSize == h.defaults.comboSize, "every feature back to its defaults")
    check(tabFor("CC").label.fontObject == "GameFontNormal", "the tabs show it")
    noErrors("resetting everything")
end)

scenario("settings_theme_and_lock", function()
    local ns = bootSettings()
    SlashCmdList.ULTIMATEROGUEUI("config")
    local w = UltimateRogueUISettingsFrame
    local general = shownPage()
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    check(table.concat(theme:Choices(), ",") == "Blizzard,Minimal,Tech", "themes from Theme.Names")
    check(theme.text == "Blizzard", "current theme shown")
    theme:Pick("Tech")
    check(ns.ui.Theme.Current() == "tech" and UltimateRogueUIDB.theme == "tech", "theme set")
    local move = buttonIn(general, "Move frames")
    check(move and ns.ui.anchors.IsLocked(), "locked by default")
    move:Click()
    check(ns.ui.anchors.IsLocked() == false, "the button unlocks")
    local overlay = h.overlayOf(h.box("timers"))
    check(overlay.shown and not w.shown, "unlock shows the overlay, and the window steps aside")
    -- /uri lock, then reopen: the button follows.
    SlashCmdList.ULTIMATEROGUEUI("lock")
    check(w.shown and move.text == "Move frames", "/uri lock brings the window back")
    SlashCmdList.ULTIMATEROGUEUI("unlock")
    SlashCmdList.ULTIMATEROGUEUI("")
    check(w.shown and move.text == "Lock frames", "opened while unlocked: the button locks")
    move:Click()
    check(ns.ui.anchors.IsLocked() and w.shown and move.text == "Move frames", "and it does")
    SlashCmdList.ULTIMATEROGUEUI("theme minimal")
    w.CloseButton.scripts.OnClick(w.CloseButton)
    check(not w.shown, "close button hides")
    SlashCmdList.ULTIMATEROGUEUI("")
    check(move.text == "Move frames" and theme.text == "Minimal", "reopen rereads lock and theme")
    noErrors("theme and lock")
end)

-- The animation checkbox is the current theme's: off in one theme, on in the others, and a theme pick rereads it.
scenario("settings_animation_per_theme", function()
    local ns = bootSettings()
    SlashCmdList.ULTIMATEROGUEUI("config")
    local general = shownPage()
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    local animate = checkboxIn(general, "Animation")
    check(animate and animate:GetChecked() == true and ns.ui.Theme.Animated(), "themes animate by default")
    animate:Click()
    check(not ns.ui.Theme.Animated() and UltimateRogueUIDB.animations.blizzard == false, "off for blizzard, saved")
    theme:Pick("Tech")
    check(animate:GetChecked() == true and ns.ui.Theme.Animated(), "tech still animates")
    theme:Pick("Blizzard")
    check(animate:GetChecked() == false, "back to blizzard: off")
    animate:Click()
    check(ns.ui.Theme.Animated() and UltimateRogueUIDB.animations.blizzard == nil, "on again")
    noErrors("animation checkbox")
end)

scenario("settings_in_combat", function()
    local ns, logs = bootSettings()
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    local w = open()
    local footer = findIn(w, function(o) return o.objType == "FontString" and type(o.text) == "string" and o.text:find("^In combat") end)
    check(w.shown and footer, "opens in combat with the footer note")
    local page = choose("Test fake")
    checkboxIn(page, "Enabled"):Click()
    checkboxIn(page, "Glow"):Click()
    controlIn(rowIn(page, "Side"), "DropdownButton"):Pick("Right")
    check(UltimateRogueUIDB.features.fake.enabled == false and UltimateRogueUIDB.features.fake.side == "RIGHT", "saved at once")
    check(#logs.fake == 2 and logs.fake[2] == "disable", "the feature stops at once, in combat too")
    local general = choose("General")
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("Tech")
    buttonIn(general, "Move frames"):Click()
    check(ns.ui.anchors.IsLocked() and w.shown and footer.text == "In combat: frames move only out of combat",
        "combat: the frames stay locked, the window stays, and the footer says why")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(footer.text == "", "footer cleared after combat")
    check(#logs.fake == 2, "nothing more after combat: " .. table.concat(logs.fake, ","))
    noErrors("after combat")
end)

scenario("settings_reopen_no_duplicates", function()
    local ns = bootSettings()
    local w = open()
    local page = choose("Test fake")
    local n = #descendants(w)
    ns.platform.SetEnabled("later", true)
    ns.platform.SetOption("fake", "count", 4)
    w:Hide()
    open()
    check(#descendants(w) == n, "reopening reuses the tabs and pages")
    check(sliderIn(rowIn(page, "Targets")).Labels[2].text == "4", "the page rereads db")
    local later = choose("Test later")
    check(checkboxIn(later, "Enabled"):GetChecked() == true, "a feature enabled elsewhere shows checked")
    -- A section's body is as tall as its rows shown, and its reset stands in its head.
    local section, total = page.sections[1], 0
    for _, row in ipairs(rowsOf(section)) do
        if row.shown then total = total + row.height end
    end
    check(section.body.height == total and total > 0 and section.reset.parent == section.head,
        "the body holds its rows, the head its reset")
    noErrors("reopening")
end)

-- The scale stands on General, the widths in their sections: the resources' Width on Resources, the timers' on
-- Timers. Each slider shows its range and value, sets it on the step, moves only its own part, and rereads it on
-- reopening. General has no column width.
scenario("settings_scale_and_widths", function()
    local ns = boot(nil)
    open()
    local general = shownPage()
    local anchors = ns.ui.anchors
    local scale = sliderIn(rowIn(general, "Scale"))
    check(scale.Slider.min == 0.5 and scale.Slider.max == 1.5 and scale.Slider.step == 0.1 and scale.Labels[2].text == "1.0",
        "scale 0.5 to 1.5 by 0.1, at 1")
    check(not textIn(general, "Column width"), "no column width on General")
    scale:SetValue(1.24)
    check(anchors.Scale() == 1.2 and UltimateRogueUIDB.scale == 1.2 and h.column().scale == 1.2, "a move sets the scale on the step")
    local byId = {}
    for _, f in ipairs(ns.platform.Features()) do byId[f.id] = f end
    local list, docked = ns.ui.TimerList("timers"), anchors.Column.Parts()
    local function widthIn(id)
        local _, section = chooseFeature(ns, byId[id])
        return sliderIn(rowIn(section.body, "Width"))
    end
    for _, id in ipairs({ "resources", "trackers" }) do
        local width = widthIn(id)
        check(width.Slider.min == 60 and width.Slider.max == 400 and width.Slider.step == 5
            and width.Labels[2].text == tostring(h.defaults.width), id .. ": width 60 to 400 by 5, at " .. h.defaults.width)
    end
    widthIn("resources"):SetValue(203)
    check(UltimateRogueUIDB.features.resources.width == 205 and docked.resources.width == 205 and list.root.width == h.defaults.width,
        "the resources' width on the step, the timers keep theirs")
    widthIn("trackers"):SetValue(152)
    check(UltimateRogueUIDB.features.trackers.width == 150 and list.root.width == 150 and docked.resources.width == 205,
        "the timers' width on the step, the resources keep theirs")
    anchors.SetScale(0.8)
    ns.platform.SetOption("trackers", "width", 300)
    UltimateRogueUISettingsFrame:Hide()
    open()
    check(sliderIn(rowIn(choose("General"), "Scale")).Labels[2].text == "0.8" and widthIn("trackers").Labels[2].text == "300",
        "reopening rereads them")
    noErrors("setting the scale and the widths in the window")
end)

scenario("settings_entries_and_slash", function()
    local ns = boot(nil)
    local category = wow.addonCategories and wow.addonCategories[1]
    check(category and category.name == "Ultimate Rogue UI", "AddOns page registered")
    local button = findIn(category.frame, function(o) return o.objType == "Button" end)
    button:Click()
    check(UltimateRogueUISettingsFrame and UltimateRogueUISettingsFrame.shown, "the page's button opens the window")
    UltimateRogueUISettingsFrame:Hide()
    local entry = AddonCompartmentFrame.registeredAddons[1]
    check(entry and entry.text == "Ultimate Rogue UI", "compartment entry")
    entry.func({}, { buttonName = "LeftButton" }, {})
    check(UltimateRogueUISettingsFrame.shown, "compartment opens the window")
    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("help")
    local out = table.concat(wow.printed, "\n")
    check(out:find("/uri config", 1, true) and out:find("/uri probe", 1, true) and out:find("/uri help", 1, true), "help lists commands")
    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("nonsense")
    check(#wow.printed > 3, "unknown command prints help")
    SlashCmdList.ULTIMATEROGUEUI("theme tech")
    check(ns.ui.Theme.Current() == "tech", "theme command kept")
    SlashCmdList.ULTIMATEROGUEUI("unlock")
    check(ns.ui.anchors.IsLocked() == false, "unlock kept")
    -- Without the settings feature /uri falls back to help.
    EventRegistry.callbacks["UltimateRogueUI.OpenSettings"] = nil
    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("")
    check(#wow.printed > 3, "no window: help")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

-- What the window leans on: the registry's icon, description, watchers and reset, and the resets of the ui layer.
scenario("feature_declares_icon_and_description", function()
    bootWith(function(ns)
        local function try(id, spec)
            spec.title = spec.title or "Test"
            spec.defaults = { enabled = true }
            return not throws(ns.platform.Feature, id, spec)
        end
        local good = { file = "Interface\\Icons\\Ability_Stealth" }
        check(not try("a", { description = "Why." }), "no icon: refused")
        check(not try("b", { icon = { spell = 1784, file = "x" }, description = "Why." }), "two pictures: refused")
        check(not try("c", { icon = { spell = "Stealth" }, description = "Why." }), "a spell by name: refused")
        check(not try("d", { icon = { atlas = 5 }, description = "Why." }), "an atlas by number: refused")
        check(not try("e", { icon = { texture = "x" }, description = "Why." }), "an unknown key: refused")
        check(not try("f", { icon = good }), "no description: refused")
        check(not try("g", { icon = good, description = "" }), "an empty description: refused")
        check(try("h", { icon = { spell = 1784 }, description = "Why." }), "a spell icon")
        check(try("i", { icon = { atlas = "uf-roguecp-icon-red" }, description = "Why." }), "an atlas icon")
        check(try("j", { icon = good, description = "Why." }), "a file icon")
        local listed = {}
        for _, f in ipairs(ns.platform.Features()) do listed[f.id] = f end
        check(listed.h and listed.h.icon.spell == 1784 and listed.h.description == "Why.", "Features() gives them out")
        check(not listed.a and not listed.g, "refused features are not registered")
    end)
end)

scenario("feature_reset_and_watchers", function()
    local ns, log = bootWith(function(ns)
        return recorder(ns, "fake", { enabled = true, glow = false, side = "LEFT", alert = "alarm3",
            layout = { point = { "CENTER", "UIParent", "CENTER", 0, 0 } } }, {
            { key = "glow", kind = "toggle", label = "Glow" },
            { key = "side", kind = "select", label = "Side", values = { { value = "LEFT", label = "Left" }, { value = "RIGHT", label = "Right" } } },
            { key = "alert", kind = "sound", label = "Sound" },
        })
    end)
    local p = ns.platform
    local heard, failing = {}, 0
    local watch = p.WatchSettings(function(id) heard[#heard + 1] = id end)
    p.WatchSettings(function()
        failing = failing + 1
        error("a broken watcher")
    end)
    wow.echoErrors = false
    p.SetOption("fake", "glow", true)
    p.SetOption("fake", "side", "RIGHT")
    p.SetEnabled("fake", false)
    check(table.concat(heard, ",") == "fake,fake,fake", "every saved change heard: " .. table.concat(heard, ","))
    check(failing == 3 and #wow.errors == 3, "a failing watcher is reported and stops no other")
    local db = UltimateRogueUIDB.features.fake
    db.layout.point = { "CENTER", "UIParent", "CENTER", 50, 50 }
    p.Reset("fake")
    check(db.enabled == true and db.glow == false and db.side == "LEFT" and db.alert == "alarm3", "options and enabled back")
    check(db.layout.point[4] == 50, "the place is the screen anchor's, not the registry's")
    check(#heard == 4 and heard[4] == "fake", "the reset heard")
    check(log[#log] == "enable", "a feature reset to on starts: " .. table.concat(log, ","))
    -- A running feature hears its new settings once.
    p.SetOption("fake", "glow", true)
    local n = #log
    p.Reset("fake")
    check(#log == n + 1 and log[#log] == "settings", "a running feature hears OnSettings: " .. table.concat(log, ","))
    watch.Stop()
    p.SetOption("fake", "glow", true)
    check(#heard == 6, "a stopped watcher hears nothing more: " .. #heard)
end)

-- The screen anchor resets a layout whether its frame shows a mover, hangs elsewhere, or does not exist yet; a table
-- with no default point is left alone.
scenario("anchors_reset_layouts", function()
    -- The column, at a place an older version let the player drag it to.
    local ns = boot({ version = 16, column = { point = { "TOP", "UIParent", "CENTER", 64, 64 } } })
    local anchors = ns.ui.anchors
    local column = h.column()
    check(column._points[1][4] == 64 and UltimateRogueUIDB.column.point[4] == 64, "the column moved")
    check(anchors.Reset(UltimateRogueUIDB.column) == true, "the column's layout resets")
    check(UltimateRogueUIDB.column.point[4] == 0 and column._points[1][4] == 0 and column._points[1][5] == -104,
        "to its default, frame and all")
    -- Combo points on their own, then back in the energy's frame: only the saved point changes.
    local db = UltimateRogueUIDB.features.resources
    ns.platform.SetOption("resources", "combo", "separate")
    local frame = h.screenFrame("Combo Points")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 64, 64 }
    ns.platform.SetOption("resources", "comboSize", 16)
    check(frame._points[1][4] == 64, "combo points moved")
    check(anchors.Reset(db.comboLayout) == true and frame._points[1][4] == h.defaults.soloX,
        "combo points back at their default")
    ns.platform.SetOption("resources", "combo", "with-energy")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 64, 64 }
    local before = frame._points[1]
    check(anchors.Reset(db.comboLayout) == true and db.comboLayout.point[4] == h.defaults.soloX, "saved point reset")
    check(frame._points[1] == before, "the frame stays with the energy")
    -- A feature that never started: its layout resets all the same.
    local weapons = UltimateRogueUIDB.features.weapons
    check(anchors.Reset(weapons.choice) == false, "a table with no default point is no layout")
    -- The lock.
    anchors.SetLocked(false)
    anchors.ResetLock()
    check(anchors.IsLocked() and UltimateRogueUIDB.locked == true, "the lock back on")
    -- The theme.
    ns.ui.Theme.Set("tech")
    ns.ui.Theme.SetAnimated(false)
    ns.ui.Theme.Reset()
    check(ns.ui.Theme.Current() == "blizzard" and ns.ui.Theme.Animated() and next(UltimateRogueUIDB.animations) == nil, "the theme back")
    noErrors("resetting layouts")
end)

-- /uri probe --------------------------------------------------------------------------------------------------
local function probed(phase, name)
    for _, line in ipairs(UltimateRogueUIDB.probe[phase] or {}) do
        if line:find("^" .. name .. ": ") then return line:sub(#name + 3) end
    end
end

scenario("probe_reads_auras_only_when_readable", function()
    local ns = boot(nil)
    wow.addAura("player", { spellId = 9080, name = "Hamstring", icon = 1, duration = 10, expirationTime = wow.now + 10 })
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    local reads = wow.auraReads
    SlashCmdList.ULTIMATEROGUEUI("probe")
    check(wow.auraReads == reads and (wow.tooltipReads or 0) == 0, "in combat: no aura read")
    check(probed("combat", "player debuffs"):find("^skipped") and probed("combat", "target debuff duration"):find("^skipped"),
        "aura checks say why they were skipped")
    check(probed("combat", "gate protected") == "false", "the gate's view is recorded")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.restrict("PvPMatch", true)
    reads = wow.auraReads
    SlashCmdList.ULTIMATEROGUEUI("probe")
    check(wow.auraReads == reads, "in a PvP match out of combat: no aura read either")
    check(probed("rest", "filter HARMFUL|PLAYER"):find("^skipped"), "filter checks skipped too")
    check(probed("rest", "restriction PvPMatch") == "2", "the restriction state is recorded")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    SlashCmdList.ULTIMATEROGUEUI("probe")
    check(wow.auraReads > reads and probed("rest", "player debuff Hamstring"), "auras readable: read")
    -- The probe arms itself for the next fight; that snapshot runs in combat and reads nothing.
    reads = wow.auraReads
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(2.1)
    check(wow.auraReads == reads and probed("combat", "player debuffs"):find("^skipped"), "the armed snapshot reads nothing")
    noErrors("probing")
end)

-- In a battleground the probe tells what the Sap feature can lean on: how it knows the target and the
-- focus, and whether the nameplates' combat flags read; in the chat too, as no /reload is wanted there.
scenario("probe_reports_what_sap_leans_on", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { sap = { enabled = false } } })
    SlashCmdList.ULTIMATEROGUEUI("probe")
    wow.restrict("PvPMatch", true)
    ns.platform.SetEnabled("sap", true)
    local enemy = { guid = wow.secret("guid"), name = "Враг", realm = "Forever", player = true }
    wow.units.target = enemy
    wow.units.focus = enemy
    wow.fire("PLAYER_TARGET_CHANGED")
    wow.fire("PLAYER_FOCUS_CHANGED")
    wow.units.nameplate1 = enemy
    wow.units.nameplate2 = { guid = "Player-1-00000002", name = "Другой", player = true }
    wow.units.nameplate3 = { guid = "Creature-0-1-1-1-1-1", name = "Страж" }
    wow.inCombat.nameplate1 = wow.secret("combat")
    wow.inCombat.nameplate2 = false
    wow.inCombat.nameplate3 = "throw"
    local printed = #wow.printed
    SlashCmdList.ULTIMATEROGUEUI("probe")
    check(probed("rest", "Sap knows target by") == "name" and probed("rest", "focus GUID") == "secret",
        "a player with a secret GUID: known by name")
    check(probed("rest", "nameplates UnitAffectingCombat")
        == "players 1 readable, 1 secret, 0 refused; others 0 readable, 0 secret, 1 refused",
        "the combat flags counted: " .. tostring(probed("rest", "nameplates UnitAffectingCombat")))
    check(probed("rest", "nameplates GUID") == "players 1 readable, 1 secret, 0 refused; others 1 readable, 0 secret, 0 refused",
        "the GUIDs counted: " .. tostring(probed("rest", "nameplates GUID")))
    local chat = table.concat(wow.printed, "\n", printed + 1)
    check(chat:find("nameplates UnitAffectingCombat: players 1 readable", 1, true), "in the chat as well")
    noErrors("probing Sap")
end)

-- The rows a section shows, top down. They stack from the top of its body with no gap and no overlap, and the body
-- ends under the last.
local function shownRows(section)
    local list = {}
    for _, row in ipairs(rowsOf(section)) do
        if row.shown then list[#list + 1] = row end
    end
    table.sort(list, function(a, b) return a._points[1][5] > b._points[1][5] end)
    local y = 0
    for i, row in ipairs(list) do
        local at = row._points
        check(#at == 1 and at[1][1] == "TOPLEFT" and at[1][4] == 0 and at[1][5] == y,
            ("row %d at %s, wanted %s"):format(i, tostring(at[1] and at[1][5]), y))
        y = y - row.height
    end
    check(section.body.height == -y, "the body ends under the rows shown: " .. section.body.height .. " for " .. -y)
    return list
end

-- A row shows only while its option does something in the current setup: a part's settings while the part shows, an
-- offset while its part stands on the target's nameplate. The rows under a hidden one move up with no gap, at once
-- after a pick on the page or a change from elsewhere, and the tab's reset brings the default rows back.
scenario("settings_rows_follow_their_conditions", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local section = page.sections[1]
    local function shows(label)
        local o = checkboxIn(section.body, label) or textIn(section.body, label)
        check(o, "a control for " .. label)
        return o:IsVisible()
    end
    local function energyOffset() return buttonIn(checkboxIn(page, "Energy cost marks").parent, "0"):IsVisible() end
    local function pick(label, choice) controlIn(rowIn(page, label), "DropdownButton"):Pick(choice) end
    for _, label in ipairs({ "Show health percent", "Pulse below this health % (0: never)", "Show energy value",
        "Energy cost marks", "Light the energy at the cost of", "Riposte cue after a parry",
        "Kick cue when the target casts", "Dim energy and combo points out of melee range",
        "Swing timer under the bars",
        "Glow at full combo points", "Combo animation" }) do
        check(shows(label), "defaults: " .. label)
    end
    check(not shows("Combo points offset") and not energyOffset(), "defaults: no offset on the screen")
    local full = #shownRows(section)
    check(full == 18, "eighteen rows by default: " .. full)
    pick("Health bar", "Hidden")
    check(not shows("Show health percent") and not shows("Pulse below this health % (0: never)")
        and #shownRows(section) == full - 2, "health hidden: its rows go")
    check(shows("Dim energy and combo points out of melee range"), "the energy on the screen: the range dims it")
    pick("Energy bar", "Below target nameplate")
    check(energyOffset() and not shows("Combo points offset") and #shownRows(section) == full - 3
        and not shows("Dim energy and combo points out of melee range"),
        "energy on the plate: its offset, which moves the points it holds too; nothing on the screen to dim")
    pick("Energy bar", "Hidden")
    check(not shows("Show energy value") and not shows("Energy cost marks") and not shows("Combo points offset")
        and not shows("Light the energy at the cost of") and not shows("Riposte cue after a parry")
        and not shows("Kick cue when the target casts"),
        "energy hidden: its rows, the offsets and the cue that stands beside a bar go")
    pick("Combo points on target nameplate", "Above")
    check(shows("Combo points offset") and shows("Glow at full combo points"), "points on the plate: their offset")
    pick("Combo points", "Hidden")
    check(shows("Combo points offset") and shows("Glow at full combo points"), "the plate's row alone keeps its rows")
    pick("Combo points on target nameplate", "None")
    check(not shows("Glow at full combo points") and not shows("Combo animation") and not shows("Combo points offset"),
        "points hidden: their rows go")
    check(#shownRows(section) == 5 and shows("Swing timer under the bars"), "all three hidden: the places and the swing")
    ns.platform.SetOption("resources", "comboPlate", "below")
    check(shows("Combo animation") and shows("Combo points offset") and #shownRows(section) == 10,
        "a change from elsewhere: the rows follow")
    section.reset:Click()
    check(#shownRows(section) == full and shows("Show health percent") and not shows("Combo points offset"),
        "reset: the default rows")
    -- A timer's color and sound show while it is on, Sap's options while Sap is on.
    page = choose("Timers")
    sectionTitled(page, "Timers")
    local rupture = checkboxIn(page, "Rupture")
    rupture:Click()
    check(not swatchIn(rupture.parent):IsVisible() and not controlIn(rupture.parent, "DropdownButton"):IsVisible()
        and rupture:IsVisible(), "Rupture off: its checkbox, no color, no sound")
    rupture:Click()
    check(swatchIn(rupture.parent):IsVisible() and controlIn(rupture.parent, "DropdownButton"):IsVisible(), "on: back")
    section = sectionTitled(page, "Sap")
    section.enable:Click()
    check(not swatchIn(section.line):IsVisible(), "Sap off: its options go")
    local list = ns.ui.TimerList("timers")
    check(UltimateRogueUIDB.features.sap.enabled == false and not list.byKey.sap1.enabled
        and UltimateRogueUIDB.features.trackers.enabled, "Sap off: its rows gone, the trackers on")
    section.enable:Click()
    check(swatchIn(section.line):IsVisible() and list.byKey.sap1.enabled, "Sap on: back")
    -- The warning sound shows with a warning, the deletion sound while boxes queue.
    page = choose("Bags & Weapons")
    section = page.sections[1]
    sliderIn(rowIn(page, "Warn before it ends (min, 0: never)")):SetValue(0)
    check(rowIn(page, "Warning sound"):IsVisible(), "a charges warning left: the warning sound stays")
    sliderIn(rowIn(page, "Warn at charges left (0: never)")):SetValue(0)
    check(not rowIn(page, "Warning sound"):IsVisible(), "no warning: no warning sound")
    shownRows(section)
    sectionTitled(page, "Lockpicking")
    -- The deletion sound stands in the queue's own row, so Pick Pocket's section fits on the page under Lockpicking.
    local queue = checkboxIn(page, "Queue new boxes for deletion")
    local deleteSound = controlIn(queue.parent, "DropdownButton")
    check(deleteSound and not deleteSound:IsVisible(), "no queue: no deletion sound")
    queue:Click()
    check(deleteSound:IsVisible(), "queueing: the deletion sound, in the queue's row")
    noErrors("rows following their conditions")
end)

-- An option's condition is a function of its feature's saved settings.
scenario("feature_option_conditions_declared", function()
    bootWith(function(ns)
        local n = 0
        local function try(option)
            n = n + 1
            return not throws(ns.platform.Feature, "t" .. n, { title = "T", icon = { spell = 1 },
                description = "Why.", defaults = { enabled = true, on = true, more = 1 }, options = {
                    { key = "on", kind = "toggle", label = "On" }, option } })
        end
        check(try({ key = "more", kind = "range", label = "More", min = 0, max = 2, step = 1,
            shown = function(db) return db.on end }), "a condition")
        check(not try({ key = "more", kind = "range", label = "More", min = 0, max = 2, step = 1, shown = true }),
            "a condition that is no function: refused")
    end)
end)

-- Lockpicking: while boxes queue, a row per box type in the section, a checkbox with the box's icon, name and the
-- Lockpicking skill it needs, saved under the key the grid had. The picture shows the chosen types in colour with a
-- check mark and the others grey, and takes no click.
scenario("settings_lockpick_box_rows", function()
    local ns = boot(nil)
    open()
    local page = choose("Bags & Weapons")
    local section = sectionTitled(page, "Lockpicking")
    local scene = sceneOf(page)
    local db = UltimateRogueUIDB.features.lockpick
    local feature
    for _, f in ipairs(ns.platform.Features()) do if f.id == "lockpick" then feature = f end end
    local types = {}
    for _, option in ipairs(feature.options) do
        if option.itemID then types[#types + 1] = option end
    end
    check(#types == 13, "thirteen box types")
    for _, option in ipairs(types) do
        local box = checkboxIn(section.body, option.label)
        check(box and not box:IsVisible(), option.label .. ": no row until queueing is on")
    end
    check(not scene.queue:IsVisible(), "no grid until queueing is on")
    checkboxIn(page, "Queue new boxes for deletion"):Click()
    check(scene.queue:IsVisible(), "queueing: the grid")
    for i, option in ipairs(types) do
        local box = checkboxIn(section.body, option.label)
        check(box:IsVisible() and not box:GetChecked(), option.label .. ": a row, unticked")
        -- Two to a row: the even ones beside the one before them.
        local l, b = wow.rect(box)
        if i % 2 == 0 then
            local pl, pb = wow.rect(checkboxIn(section.body, types[i - 1].label))
            check(math.abs(b - pb) < 1e-6 and l > pl + 150, option.label .. ": beside " .. types[i - 1].label)
        end
        local prefix = "|T" .. C_Item.GetItemIconByID(option.itemID) .. ":16:16|t "
        check(option.label:sub(1, #prefix) == prefix and option.label:find("[Bb]ox %(%d+%)$"),
            option.label .. ": its icon, name and skill")
        local cell = scene.boxes.cells[option.key]
        check(cell.icon.texture == C_Item.GetItemIconByID(option.itemID) and cell.objType == "Frame",
            option.label .. ": its icon on the picture, no control")
    end
    local function grey(cell) return lastCall(cell.icon, "SetDesaturated")[2] == true and not cell.check.shown end
    local battered = types[4]
    check(battered.label:find("Battered Junkbox (1)", 1, true), "Battered Junkbox fourth, needing skill 1")
    checkboxIn(section.body, battered.label):Click()
    check(db.delete16882 == true and not grey(scene.boxes.cells.delete16882), "a tick queues Battered Junkbox")
    check(db.delete16885 == false and grey(scene.boxes.cells.delete16885), "the others stay")
    checkboxIn(section.body, battered.label):Click()
    check(db.delete16882 == false and grey(scene.boxes.cells.delete16882), "a second click stops it")
    checkboxIn(section.body, battered.label):Click()
    section.reset:Click()
    check(not scene.queue:IsVisible() and not db.delete16882 and not db.autoDelete
        and not checkboxIn(section.body, battered.label):IsVisible(), "reset clears queueing and the types")
    noErrors("lockpick rows")
end)

-- Lockpicking names where to raise the skill at the top of its section, with a button that sets the game's waypoint
-- there. No line without Pick Lock, at the cap, or with the feature off.
scenario("settings_lockpick_next_spot", function()
    wow.known[1804] = true
    wow.skills[633], wow.level, wow.faction = { 120, 300 }, 60, "Horde"
    boot(nil)
    open()
    local page = choose("Bags & Weapons")
    local section = sectionTitled(page, "Lockpicking")
    local line = textIn(section.body, "Train at Durnholde Keep, Hillsbrad Foothills\nBattered Footlockers, skill 110-175")
    check(line and line:IsVisible(), "the spot for 120, in the section")
    local waypoint = buttonIn(section.body, "Waypoint")
    check(waypoint and waypoint:IsVisible(), "a Waypoint button beside it")
    waypoint.scripts.OnClick(waypoint)
    check(wow.waypoint and wow.waypoint.uiMapID == 1424 and wow.superTracked == true
        and wow.printed[#wow.printed] == "Ultimate Rogue UI: waypoint set at Durnholde Keep, Hillsbrad Foothills.",
        "the waypoint on Hillsbrad's map, tracked")
    checkboxIn(section.line, "Enabled"):Click()
    check(not line:IsVisible(), "lockpicking off: no line")
    checkboxIn(section.line, "Enabled"):Click()
    check(line:IsVisible(), "on again: the line")
    wow.skills[633] = { 300, 300 }
    choose("Resources")
    page = choose("Bags & Weapons")
    check(not line:IsVisible(), "at the cap: no line")
    noErrors("next spot")
end)

-- A section's head follows its conditions too: Sap's color and sound sit in its head, so turning Sap off from
-- elsewhere hides them at once.
scenario("settings_section_head_follows_conditions", function()
    local ns = boot(nil)
    open()
    local page = choose("Timers")
    local sap = sectionOf(page, "Sap")
    local swatch = swatchIn(sap.line)
    check(swatch:IsVisible(), "Sap on: its color in the head")
    ns.platform.SetEnabled("sap", false)
    check(not swatch:IsVisible(), "Sap off: its color goes")
    ns.platform.SetEnabled("sap", true)
    check(swatch:IsVisible(), "Sap on again: back")
    noErrors("a section's head")
end)

-- The CC icons stand over the 3D bodies, as a nameplate's icon stands over the world, and the caster's name under
-- each is as wide as its icon.
scenario("settings_cc_icons_over_the_bodies", function()
    boot(nil)
    open()
    local scene = sceneOf(choose("CC"))
    for _, pair in ipairs({ { scene.cc, scene.enemy }, { scene.beastCc, scene.beast } }) do
        local cc, body = pair[1], pair[2]
        check(cc:GetFrameLevel() > body:GetFrameLevel(), "the icon over its body")
        check(cc.caster.width == select(3, wow.rect(cc)), "the name as wide as the icon")
    end
    noErrors("the CC icons")
end)

-- The picture stacks Resources as the game does: health on top, then the points, then the energy.
-- The picture stacks the resources as the game does by default: the points on top, then health, then the energy,
-- health and energy the same size.
scenario("settings_resources_points_health_energy", function()
    boot(nil)
    open()
    local scene = sceneOf(choose("Resources"))
    local function bottom(f) return select(2, wow.rect(f)) end
    check(bottom(scene.pips) > bottom(scene.health) and bottom(scene.health) > bottom(scene.bar),
        "the points over health over the energy")
    check(scene.health.height == scene.bar.height and scene.health.width == scene.bar.width,
        "health and energy the same size")
    noErrors("the stack")
end)

-- "Light the energy at the cost of" lists every energy ability the player knows, each with its cost as the client
-- tells it when the menu opens; an ability with no energy cost, or not known, is not listed, but the saved choice is.
scenario("settings_ready_light_lists_known_abilities_with_costs", function()
    local ns = boot(nil)
    -- Sinister Strike rank 3, Eviscerate, Ambush, and Kick with no energy cost here.
    for id, cost in pairs({ [1758] = 40, [2098] = 35, [8676] = 60, [1766] = false }) do
        wow.known[id], wow.costs[id] = true, cost or nil
    end
    wow.fire("SPELLS_CHANGED")
    open()
    local resources
    for _, f in ipairs(ns.platform.Features()) do if f.id == "resources" then resources = f end end
    local _, section = chooseFeature(ns, resources)
    local menu = controlIn(rowIn(section.body, "Light the energy at the cost of"), "DropdownButton")
    local function choices() return table.concat(menu:Choices(), ", ") end
    check(choices() == "Nothing, Ambush (60), Eviscerate (35), Sinister Strike (40)", "known energy abilities: " .. choices())
    wow.costs[1758] = 30
    check(choices() == "Nothing, Ambush (60), Eviscerate (35), Sinister Strike (30)", "the cost now: " .. choices())
    menu:Pick("Sinister Strike (30)")
    check(UltimateRogueUIDB.features.resources.readyGlow == "sinisterStrike" and menu.text == "Sinister Strike (30)", "picked")
    wow.known[1758] = nil
    check(choices() == "Nothing, Ambush (60), Eviscerate (35), Sinister Strike", "unlearned: the choice stays listed")
    noErrors("the ready menu")
end)

-- /uri shots shows every tab in turn and takes one screenshot of each, the whole tab lit, after the stage has had
-- time to draw; the mouse resting over a section does not light that one alone. Closing the window ends the tour.
scenario("settings_shots_every_tab", function()
    boot(nil)
    local seen, lit = {}, nil
    EventRegistry:RegisterCallback("UltimateRogueUI.SettingsPreview", function(_, _, ids) lit = ids end)
    Screenshot = function()
        local page = shownPage()
        seen[#seen + 1] = page
        for _, section in ipairs(page.sections) do
            check(section.body:IsVisible(), "every section open on the shot")
        end
        -- The mouse resting where a section landed does not light that one alone on the shot.
        local first = page.sections[1]
        if first.feature then
            local l, b, w, hgt = wow.rect(first.head)
            wow.cursor = { l + w / 2, b + hgt / 2 }
            page.scripts.OnUpdate(page, 0)
        end
        local want = 0
        for _, section in ipairs(page.sections) do
            if section.feature then
                want = want + 1
                check(lit and lit[section.feature.id], "the whole tab lit: " .. section.feature.id)
            end
        end
        local got = 0
        for _ in pairs(lit or {}) do got = got + 1 end
        check(got == want, "only the tab's features lit")
        wow.cursor = { 1, 1 }
    end
    SlashCmdList.ULTIMATEROGUEUI("shots")
    local total = #tabButtons()
    wow.advance(1)
    check(total == 8 and #seen == 0, "the first shot waits for the stage to draw")
    for _ = 1, total * 4 do wow.advance(0.5) end
    check(#seen == total, ("a shot per tab: %d of %d"):format(#seen, total))
    local pages = {}
    for _, child in ipairs(UltimateRogueUISettingsFrame.Inset.children) do
        if child.sections then pages[child] = true end
    end
    for _, page in ipairs(seen) do
        check(pages[page], "a page of the window")
        pages[page] = nil
    end
    check(next(pages) == nil, "every tab once")
    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("shots")
    wow.advance(0.5)
    UltimateRogueUISettingsFrame:Hide()
    check(table.concat(wow.printed, "\n"):find("0 taken, the window closed", 1, true), "closed before a shot: none taken")
    SlashCmdList.ULTIMATEROGUEUI("")
    for _ = 1, 10 do wow.advance(0.5) end
    check(#seen == total, "closing the window ends the tour, reopening does not bring it back")
    noErrors("the tour")
end)

-- A feature's file can go: the settings open on every tab without it, and the stage draws the rest and misses nothing.
for raw in io.lines(h.repo .. "/UltimateRogueUI.toc") do
    local file = raw:gsub("\r", ""):gsub("\\", "/")
    local id = file:match("^features/([%w-]+)/")
    if id and id ~= "settings" then
        scenario("settings_open_without_" .. id:gsub("-", "_"), function()
            UltimateRogueUIDB = nil
            h.ns = wow.load(h.repo, function(name, text) return name == file and "" or text end)
            wow.fire("ADDON_LOADED", "UltimateRogueUI")
            wow.login()
            for _, f in ipairs(h.ns.platform.Features()) do check(f.id ~= id, "not there") end
            open()
            for _, tab in ipairs(tabButtons()) do
                tab.scripts.OnClick(tab, "LeftButton")
                local scene = sceneOf(shownPage())
                check(not scene or scene.missing.text == "", "the stage without " .. id .. ": "
                    .. tostring(scene and scene.missing.text))
            end
            noErrors("without " .. id)
        end)
    end
end

-- The button on the minimap's edge: a click opens the settings, a drag slides it and is saved, General hides it, and
-- the reset of everything puts it back. The old command still answers.
scenario("minimap_button", function()
    local ns = boot(nil)
    local function find()
        return findIn(Minimap, function(o) return o.objType == "Button" end)
    end
    local button = find()
    check(button and button.shown, "the button stands on the minimap")
    button:Click()
    check(UltimateRogueUISettingsFrame and UltimateRogueUISettingsFrame.shown, "a click opens the settings")
    local x, y = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    wow.cursor = { x * scale, (y + 200) * scale }
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button, 0.1)
    button.scripts.OnDragStop(button)
    check(math.abs(UltimateRogueUIDB.minimap.angle - 90) < 0.01 and not button.scripts.OnUpdate, "dragged to the top")
    local box = checkboxIn(choose("General"), "Minimap button")
    box:Click()
    check(not button.shown and UltimateRogueUIDB.minimap.shown == false, "General hides it")
    ns.ui.anchors.MinimapButton.Reset()
    check(button.shown and UltimateRogueUIDB.minimap.angle == 205, "a reset puts it back")
    check(SLASH_ULTIMATEROGUEUI1 == "/uri" and SLASH_ULTIMATEROGUEUI2 == "/rui", "both commands")
    noErrors("the minimap button")
end)
