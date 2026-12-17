-- Scenarios for features/settings: the window, its tabs and pictures, the resets, its entries and /rui.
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
local function open()
    SlashCmdList.ROGUEUI("")
    return RogueUISettingsFrame
end
-- The tab buttons, top down.
local function tabButtons()
    local list = {}
    for _, obj in ipairs(descendants(RogueUISettingsFrame)) do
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
    for _, child in ipairs(RogueUISettingsFrame.Inset.children) do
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
-- The row that holds a feature option's control: its own, captioned with its label, or the row of the toggle it stands
-- beside, the feature's enabled checkbox among them, captioned with its title on another feature's tab.
local function optionRow(page, f, option)
    assert(not option.onPicture, f.id .. "." .. option.key .. " has no row: the picture draws it")
    if not option.beside then return rowIn(page, option.label) end
    if option.beside == "enabled" then return checkboxIn(page, f.title).parent end
    for _, other in ipairs(f.options) do
        if other.key == option.beside then return checkboxIn(page, other.label).parent end
    end
end
-- The control the picture draws for an option on the picture.
local function pictureControl(page, option)
    return findIn(page.picture, function(o) return rawget(o, "option") == option end)
end
-- The title of the tab a feature stands on: its own, or that of the feature whose tab it names.
local function tabTitleOf(ns, f)
    for _, other in ipairs(ns.platform.Features()) do
        if other.id == f.tab then return other.title end
    end
end
-- The tabs after General, in list order: { title, host, features }, one per feature with a tab of its own, where the
-- first feature on it loads, with every feature on it in load order.
local function featureTabs(ns)
    local list, byTab = {}, {}
    for _, f in ipairs(ns.platform.Features()) do
        if not byTab[f.tab] then
            byTab[f.tab] = { features = {} }
            list[#list + 1] = byTab[f.tab]
        end
        local tab = byTab[f.tab]
        tab.features[#tab.features + 1] = f
        if f.id == f.tab then
            tab.host = f
            tab.title = f.title
        end
    end
    return list
end
-- A color option's swatch in row.
local function swatchIn(row)
    return findIn(row, function(o) return o.template == "ColorSwatchTemplate" end)
end
-- The picture on a page: the scene Preview.lua drew in the page's picture frame.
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
    check(w and w.shown and w.template == "ButtonFrameTemplate", "/rui opens a ButtonFrameTemplate window")
    check(w.TitleText.text == "RogueUI" and w.portrait, "titled, with a portrait")
    check(UISpecialFrames[1] == "RogueUISettingsFrame", "Escape closes it")
    noErrors("opening")

    -- General on top, then a tab per feature with a tab of its own, where the first feature on it loads.
    local buttons = tabButtons()
    local tabs = featureTabs(ns)
    check(#buttons == #tabs + 1 and buttons[1].label.text == "General", "General and a tab per feature with its own")
    for i, tab in ipairs(tabs) do
        check(buttons[i + 1].label.text == tab.title, "tab " .. i + 1 .. " is " .. tab.title .. ": " .. tostring(buttons[i + 1].label.text))
    end
    check(not tabFor("Sap") and tabFor("Timers"), "Sap has no tab: it stands on Timers")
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
    check(RogueUIDB.features.fake.glow == true and logs.fake[#logs.fake] == "settings", "toggle writes through SetOption")

    -- range: value text, rounding to step, no write when the value did not change
    local scale = sliderIn(rowIn(page, "Scale"))
    check(scale.Labels[MinimalSliderWithSteppersMixin.Label.Right].text == "1.0", "value text with step's decimals: " .. tostring(scale.Labels[2].text))
    check(scale.Slider.min == 0.5 and scale.Slider.max == 2 and math.abs(scale.Slider.step - 0.1) < 1e-9, "min, max, step")
    local writes = #logs.fake
    scale:SetValue(1.26)
    check(math.abs(RogueUIDB.features.fake.scale - 1.3) < 1e-9, "rounded to the step: " .. RogueUIDB.features.fake.scale)
    check(scale.Labels[2].text == "1.3", "value text follows")
    scale:SetValue(1.28)
    check(#logs.fake == writes + 1, "a drag inside one step writes once")
    local count = sliderIn(rowIn(page, "Targets"))
    check(count.Labels[2].text == "2", "integer step shows no decimals")
    count:SetValue(5)
    check(RogueUIDB.features.fake.count == 5, "range saved")

    -- select, keyed and bare values
    local side = controlIn(rowIn(page, "Side"), "DropdownButton")
    check(side.text == "Left", "keyed select shows the label of db's value")
    side:Pick("Right")
    check(RogueUIDB.features.fake.side == "RIGHT" and side.text == "Right", "keyed select saves value")
    local mode = controlIn(rowIn(page, "Mode"), "DropdownButton")
    check(mode.text == "big", "bare value is its own label")
    mode:Pick("small")
    check(RogueUIDB.features.fake.mode == "small", "bare select saved")

    -- sound: presets plus "No sound"
    local alert = controlIn(rowIn(page, "Sound when it fades"), "DropdownButton")
    local choices = alert:Choices()
    check(choices[1] == "No sound" and #choices == #ns.data.sounds + 1, "sound choices: " .. table.concat(choices, ","))
    check(alert.text == "Alarm clock", "sound shows the preset label")
    alert:Pick("Bell")
    check(RogueUIDB.features.fake.alert == "bell", "sound saved")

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
    check(RogueUIDB.features.fake.shift.x == 0 and RogueUIDB.features.fake.shift.y == -3 and shown.text == "0, -3",
        "offset: down three, saved and shown")
    wow.shift = true
    for _ = 1, 3 do arrows[2].scripts.OnClick(arrows[2], "LeftButton") end
    wow.shift = false
    check(RogueUIDB.features.fake.shift.x == 20 and shown.text == "20, -3", "offset: Shift right stops at max")
    zero.scripts.OnClick(zero, "LeftButton")
    check(RogueUIDB.features.fake.shift.x == 0 and RogueUIDB.features.fake.shift.y == 0 and shown.text == "0, 0",
        "offset: 0 puts it back")

    -- enable checkbox, and the tab greys while the feature is off
    local enabled = checkboxIn(page, "Enabled")
    check(enabled and enabled:GetChecked() == true, "Enabled shows db.enabled")
    enabled:Click()
    check(RogueUIDB.features.fake.enabled == false and logs.fake[#logs.fake] == "disable", "unchecking disables the feature")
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
    -- buttons so macros can /click them; those are theirs, not the window's.
    local added = {}
    for k in pairs(_G) do
        if not before[k] and k ~= "RogueUIDB" and k ~= "SLASH_ROGUEUI1" and not tostring(k):match("^RogueUISmoke")
            and not tostring(k):match("^RogueUIWeapons") and not tostring(k):match("^RogueUILockpick") then added[#added + 1] = tostring(k) end
    end
    table.sort(added)
    check(table.concat(added, ",") == "RogueUISettingsFrame",
        "only the window's name is new: " .. table.concat(added, ","))
end)

-- Every option of every feature has its control on the tab the feature stands on, once, and on no other tab. A
-- feature on another feature's tab has its enabled checkbox there as a row, captioned with its title.
scenario("settings_every_option_in_exactly_one_tab", function()
    local ns = boot(nil)
    local w = open()
    local tabs = featureTabs(ns)
    check(#tabButtons() == #tabs + 1, "a tab per feature with its own, and General")
    for _, f in ipairs(ns.platform.Features()) do
        check(type(f.description) == "string" and #f.description > 40, f.id .. " says why it exists")
    end
    for _, tab in ipairs(tabs) do
        local page = choose(tab.title)
        check(textIn(page, tab.title) and textIn(page, tab.host.description), tab.title .. ": title and description on its page")
        check(countIn(page, function(o) return o.objType == "CheckButton" and o.Text.text == "Enabled" end) == 1,
            tab.title .. ": one Enabled checkbox")
    end
    -- Every page is built now: each feature tab's page holds, for every feature on it in load order, the row of its
    -- enabled checkbox unless the tab is its own, then a row per option of its own, and no other row, but for the
    -- options beside a toggle, which stand in the toggle's row. General holds its six.
    local pages, rows = 0, 0
    for _, child in ipairs(w.Inset.children) do
        if child.rows then
            pages = pages + 1
            rows = rows + #child.rows.children
        end
    end
    check(pages == #tabs + 1, "a page per tab")
    local options = 6
    for _, tab in ipairs(tabs) do
        local page = choose(tab.title)
        local own = 0
        for _, f in ipairs(tab.features) do
            if f ~= tab.host then
                own = own + 1
                local box = checkboxIn(page.rows.children[own], f.title)
                check(box, f.id .. ": row " .. own .. " is its enabled checkbox, captioned " .. f.title)
                box.scripts.OnEnter(box)
                check(GameTooltip.shown and GameTooltip.text == f.title, f.id .. ": its checkbox's tooltip names it")
                box.scripts.OnLeave(box)
            end
            for _, option in ipairs(f.options) do
                if option.onPicture then
                    check(not textIn(page.rows, option.label) and pictureControl(page, option),
                        f.id .. "." .. option.key .. ": no row, its control on the picture")
                elseif option.beside then
                    check(not textIn(page, option.label) and optionRow(page, f, option),
                        f.id .. "." .. option.key .. ": in its toggle's row, without a caption")
                else
                    own = own + 1
                    local row = page.rows.children[own]
                    check(countIn(row, function(o) return o.objType == "FontString" and o.text == option.label end) == 1,
                        f.id .. "." .. option.key .. ": row " .. own .. " is its control")
                end
            end
        end
        check(#page.rows.children == own, tab.title .. ": a row per option and per other feature")
        options = options + own
    end
    check(rows == options, "no row on any page but these: " .. rows .. " rows for " .. options .. " options")
    noErrors("visiting every tab")
end)

-- Sap stands on the Timers tab as a timer of its own: its checkbox first, its bar color beside it, its sound on the same row,
-- then its exact timer toggle, before the trackers' timers. Its checkbox turns the Sap feature on and off; the tab
-- greys only once both are off, and the tab's reset brings both back.
scenario("settings_sap_on_the_timers_tab", function()
    local ns = boot(nil)
    open()
    local page = choose("Timers")
    local rows = page.rows.children
    local sap = checkboxIn(rows[1], "Sap")
    check(sap and sap:GetChecked() == true, "row 1: Sap's checkbox, on")
    check(#rows == 9 and page.rows.height <= page.rows.parent.height, "all nine rows fit without scrolling")
    for _, name in ipairs({ "Sap", "Slice and Dice", "Rupture", "Garrote", "Expose Armor", "Adrenaline Rush", "Blade Flurry" }) do
        local row = checkboxIn(page.rows, name).parent
        local swatch, menu = swatchIn(row), controlIn(row, "DropdownButton")
        check(swatch and menu and not buttonIn(row, "Theme"), name .. ": one row for toggle, color and sound")
        check(swatch._points[1][4] + 20 <= menu._points[1][4], name .. ": color clear of sound")
    end
    check(checkboxIn(rows[2], "Exact Sap timer on target and focus") and not controlIn(rows[2], "DropdownButton"),
        "row 2: only the exact timer option")
    check(checkboxIn(rows[3], "Slice and Dice"), "then the trackers' timers")
    local about
    for _, f in ipairs(ns.platform.Features()) do
        if f.id == "trackers" then about = textIn(page, f.description) end
    end
    check(about and about.text:find("Sap") and about.text:find("\n") and about.text:find("diminishing returns", 1, true),
        "the tab's description tells of Sap and its diminishing returns")
    local list = ns.ui.TimerList("timers")
    sap:Click()
    check(RogueUIDB.features.sap.enabled == false and not list.byKey.sap1.enabled, "unchecked: Sap off, its rows gone")
    check(RogueUIDB.features.trackers.enabled == true, "the trackers stay on")
    local tab = tabFor("Timers")
    check(tab.label.fontObject == "GameFontHighlight", "chosen and lit")
    choose("General")
    check(tab.label.fontObject == "GameFontNormal", "Timers not grey while the trackers are on")
    ns.platform.SetEnabled("trackers", false)
    check(tab.label.fontObject == "GameFontDisable", "both off: grey")
    page = choose("Timers")
    check(not checkboxIn(page, "Enabled"):GetChecked() and not sap:GetChecked(), "both checkboxes show it")
    check(sceneOf(page).off.shown, "the picture says none of it shows")
    sap:Click()
    check(RogueUIDB.features.sap.enabled == true and list.byKey.sap1.enabled, "checked: Sap on again")
    check(not sceneOf(page).off.shown and sceneOf(page).saps.first:IsShown()
        and not sceneOf(page).timers.sliceAndDice:IsShown(), "the picture shows Sap's rows alone")
    ns.platform.SetOption("sap", "exactTarget", false)
    controlIn(rows[1], "DropdownButton"):Pick("Bell")
    buttonIn(page, "Reset to defaults"):Click()
    local db = RogueUIDB.features.sap
    check(db.enabled and db.exactTarget == true and db.sound == nil and RogueUIDB.features.trackers.enabled,
        "the tab's reset: Sap and the trackers back to their defaults")
    check(controlIn(rows[1], "DropdownButton").text == "Same as all timers"
        and checkboxIn(rows[2], "Exact Sap timer on target and focus"):GetChecked(), "and the page shows it")
    noErrors("Sap on the Timers tab")
end)

scenario("settings_tab_switching", function()
    local ns = boot(nil)
    local w = open()
    local general = shownPage()
    local sapTab, generalTab = tabFor("Resources"), tabFor("General")
    check(generalTab.back.shown and generalTab.back.texture == "atlas:Options_List_Active", "General lit at first")
    local page = choose("Resources")
    check(page ~= general and not general.shown and page.shown, "one page at a time")
    check(sapTab.back.shown and sapTab.back.texture == "atlas:Options_List_Active", "the chosen tab is lit")
    check(not generalTab.back.shown and generalTab.label.fontObject == "GameFontNormal", "the other goes dark")
    check(sapTab.label.fontObject == "GameFontHighlight", "the chosen tab's text is white, as in the game's settings")
    local timers = tabFor("Timers")
    timers.scripts.OnEnter(timers)
    check(timers.back.shown and timers.back.texture == "atlas:Options_List_Hover", "a tab under the mouse lights up")
    timers.scripts.OnLeave(timers)
    check(not timers.back.shown, "and goes dark again")
    -- Tab icons: the feature's spell icon, file or atlas.
    for _, tab in ipairs(featureTabs(ns)) do
        local f = tab.host
        local icon = tabFor(f.title).icon
        local want = f.icon.atlas and "atlas:" .. f.icon.atlas or f.icon.file or C_Spell.GetSpellTexture(f.icon.spell)
        check(icon.texture == want, f.id .. " tab icon: " .. tostring(icon.texture))
    end
    -- Pages are built once.
    local n = #descendants(w)
    choose("General")
    choose("Resources")
    check(shownPage() == page and #descendants(w) == n, "switching back reuses the pages")
    -- Closing keeps the tab; a feature turned off elsewhere shows grey.
    w:Hide()
    open()
    check(shownPage() == page, "reopening shows the last tab")
    choose("General")
    ns.platform.SetEnabled("resources", false)
    check(sapTab.label.fontObject == "GameFontDisable", "Resources turned off elsewhere: its tab greys at once")
    noErrors("switching tabs")
end)

-- The window and every part of every page stay on a 1366x768 screen at the default UI scale.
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
    for _, tab in ipairs(featureTabs(ns)) do titles[#titles + 1] = tab.title end
    for _, title in ipairs(titles) do
        local page = choose(title)
        inside(page, title .. " page")
        local scroll = page.rows.parent
        local sl, sb, sw, sh = inside(scroll, title .. " options")
        local pl, pb = inside(page.picture, title .. " picture")
        check(sl + sw <= pl, title .. ": options left of the picture")
        check(page.rows.width <= sw, title .. ": the rows as wide as the column at most")
        check(page.rows.height <= sh, title .. ": every option shows without scrolling")
        local _, rb, _, rh = inside(page.reset, title .. " reset button")
        check(rb + rh <= math.min(sb, pb), title .. ": the reset button under the options and the picture")
    end
    noErrors("on a small screen")
end)

-- The picture follows every saved change: on the nameplate the parts stack under the cast bar in list order.
scenario("settings_preview_follows_options", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local scene = sceneOf(page)
    check(scene and scene.pips and scene.bar and scene.plate and scene.you, "the Resources page has its picture")
    local function top(obj) local _, b, _, height = wow.rect(obj); return b + height end
    local function bottom(obj) return select(2, wow.rect(obj)) end
    -- Directly under, or under your name when above is you.
    local function under(item, above, what)
        local gap = bottom(above) - top(item)
        check(gap >= 0 and gap < (above == scene.you and 16 or 5), what .. ": " .. gap)
    end
    check(#page.rows.children == 9 and textIn(page, "Height") and textIn(page, "Size"), "nine rows with labelled sliders")
    check(scene.you.objType == "PlayerModel" and scene.you.unit == "player", "your 3D model")
    check(not scene.plate.shown and not scene.enemy.shown, "no target clutter for screen resources")
    under(scene.health, scene.bar, "health closes the stack")
    under(scene.pips, scene.you, "by default the points under you")
    under(scene.bar, scene.pips, "and the energy under them")
    local combo = controlIn(rowIn(page, "Combo points"), "DropdownButton")
    local energy = controlIn(rowIn(page, "Energy bar"), "DropdownButton")
    combo:Pick("Below target nameplate")
    check(scene.plate.shown and scene.enemy.shown and lastCall(scene.enemy, "SetCreature")[2] == 639,
        "VanCleef and his plate appear together")
    under(scene.pips, scene.plate.cast, "combo below the plate: right under the cast bar")
    under(scene.bar, scene.you, "the energy stays under you")
    energy:Pick("Below target nameplate")
    under(scene.pips, scene.plate.cast, "both on the plate: the points under the cast bar")
    under(scene.bar, scene.pips, "the energy under the points")
    combo:Pick("Below the energy bar")
    under(scene.bar, scene.plate.cast, "points below the energy: the energy under the cast bar")
    under(scene.pips, scene.bar, "the points under the energy")
    combo:Pick("Above target nameplate")
    check(bottom(scene.pips) > top(scene.plate), "points above the plate")
    combo:Pick("Separate on screen")
    check(top(scene.pips) < bottom(scene.you), "separate: the points on the screen")
    sliderIn(rowIn(choose("General"), "Column width")):SetValue(300)
    choose("Resources")
    check(scene.bar.width == 300, "the bar takes the column's width")
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(24)
    check(scene.pips.pipSize == 24, "the points take their size")
    checkboxIn(page, "Show energy value"):Click()
    check(scene.bar.text.shown == false, "the value text goes")
    checkboxIn(page, "Energy cost marks"):Click()
    check(#scene.bar.marks == 4, "cost marks on the bar")
    check(scene.world.alpha == 1 and not scene.off.shown, "on: drawn in full")
    checkboxIn(page, "Enabled"):Click()
    check(scene.world.alpha < 0.5 and scene.off.shown, "off: faded, and it says so")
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
        local scale = scene.world:GetEffectiveScale()
        check(math.abs(now[1] - from[1] - dx * scale) < 1e-6 and math.abs(now[2] - from[2] - dy * scale) < 1e-6,
            ("%s: moved %g, %g, wanted %g, %g"):format(what, (now[1] - from[1]) / scale, (now[2] - from[2]) / scale, dx, dy))
    end
    local combo, energy = arrows("Combo points offset"), arrows("Energy bar offset")
    local LEFT, RIGHT, UP, DOWN = 1, 2, 3, 4
    check(not combo[1]:IsVisible() and not energy[1]:IsVisible(), "on the screen: no arrows")
    -- On the screen, the points over the energy: the energy moves both, the points' offset only the points.
    local pips, bar = at(scene.pips), at(scene.bar)
    ns.platform.SetOption("resources", "energyOffset", { x = 20, y = 0 })
    moved(scene.bar, bar, 20, 0, "energy right: the bar")
    moved(scene.pips, pips, 20, 0, "energy right: the points it holds")
    ns.platform.SetOption("resources", "comboOffset", { x = 0, y = 10 })
    moved(scene.bar, bar, 20, 0, "points up: the bar stays")
    moved(scene.pips, pips, 20, 10, "points up: the points")
    -- Both under the plate, the points first: the points' move down takes the energy along, sideways it does not.
    controlIn(rowIn(page, "Combo points"), "DropdownButton"):Pick("Below target nameplate")
    controlIn(rowIn(page, "Energy bar"), "DropdownButton"):Pick("Below target nameplate")
    check(combo[1]:IsVisible() and energy[1]:IsVisible(), "on the plate: both offsets' arrows")
    click(combo[DOWN], 1)
    click(energy[LEFT], 2)
    pips, bar = at(scene.pips), at(scene.bar)
    click(combo[DOWN], 1)
    click(combo[LEFT], 1)
    moved(scene.pips, pips, -10, -10, "on the plate: the points")
    moved(scene.bar, bar, 0, -10, "on the plate: the energy goes down with them, not sideways")
    noErrors("moving the offsets")
end)

-- The CC icon's offset arrows move the icon on the target's body a pixel a click, ten with Shift, and the picture with
-- it; "0" and the tab's reset put it back, and the reset turns the body back on.
scenario("settings_cc_offset_arrows_move_the_icon", function()
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    local icon
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "target" and f.slots.RogueUI
            and f.slots.RogueUI.filter == "HARMFUL|CROWD_CONTROL" and f.parent.parent == plate then icon = f.parent end
    end
    local function at() local p = icon._points[1]; return p[4], p[5] end
    check(icon and icon.shown and select(2, at()) == -100, "on the target's body")
    open()
    local page = choose("CC on Target")
    local scene = sceneOf(page)
    local row = rowIn(page, "Offset on the body")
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
    check(px == 9 and py == -81, "the picture follows: " .. px .. ", " .. py)
    check(textIn(row, "9, 19"), "the row shows the offset")
    buttonIn(row, "0"):Click()
    check(select(2, at()) == -100 and RogueUIDB.features["cc-portrait"].offset.y == 0, "0: back on the body")
    -- The tab's reset turns the body back on, with no offset.
    checkboxIn(page, "On the enemy's body"):Click()
    arrows[UP].scripts.OnClick(arrows[UP], "LeftButton")
    check(not icon.shown, "body off: hidden")
    buttonIn(page, "Reset to defaults"):Click()
    local db = RogueUIDB.features["cc-portrait"]
    check(db.body and db.offset.x == 0 and db.offset.y == 0, "reset: on the body, no offset")
    check(icon.parent == plate and select(2, at()) == -100 and icon.shown, "reset: the icon back on the body")
    noErrors("moving the CC icon")
end)

-- The CC picture: an enemy's model in the world with its nameplate over its head and the icon big on the middle of
-- its body, with its time. No target frame and no portrait: the icon shows only on bodies. The body turned off dims
-- its icon. Everything stays inside the picture, and the picture knows every combination.
scenario("settings_cc_picture", function()
    boot(nil)
    open()
    local page = choose("CC on Target")
    local scene = sceneOf(page)
    local body = checkboxIn(page, "On the enemy's body")
    check(not checkboxIn(page, "On the target's portrait"), "no portrait toggle")
    local function box(obj)
        local l, b, w, hgt = wow.rect(obj)
        return { left = l, bottom = b, right = l + w, top = b + hgt, x = l + w / 2, y = b + hgt / 2 }
    end
    local model, plate, cc = box(scene.model), box(scene.plate), box(scene.cc)
    check(scene.model.objType == "PlayerModel" and scene.model.unit == "player", "a character's 3D model")
    check(plate.bottom > model.top and math.abs(plate.x - model.x) < 0.01, "the nameplate over its head")
    check(math.abs(cc.x - model.x) < 0.01 and math.abs(cc.y - model.y) < 0.01, "the icon on the middle of the model")
    check(cc.right - cc.left == 56, "big, as in the game")
    local time = findIn(scene.cc, function(o) return o.objType == "FontString" and o.text == "3.2" end)
    check(time and time.shown, "with its time")
    for _, o in ipairs(descendants(page.picture)) do
        local art = type(o.texture) == "string" and o.texture or ""
        check(not art:find("portrait:", 1, true) and not art:find("TargetFrame", 1, true)
            and not art:find("CircleMask", 1, true), "no target frame, portrait or round icon: " .. art)
    end
    check(scene.otherModel.shown and scene.otherCc.shown and scene.otherCc.caster.text == "Vale", "a second enemy")
    local every = checkboxIn(page, "On every enemy nameplate")
    every:Click()
    check(not scene.otherCc.shown and not scene.otherModel.shown and not scene.otherPlate.shown, "only the target")
    every:Click()
    local caster = checkboxIn(page, "Show caster name")
    caster:Click()
    check(not scene.cc.caster.shown and not scene.otherCc.caster.shown, "no names")
    caster:Click()
    local size = sliderIn(rowIn(page, "Icon size"))
    size:SetValue(96)
    check(select(3, wow.rect(scene.cc)) == 96 and select(3, wow.rect(scene.otherCc)) == 96, "both body icons grow")
    size:SetValue(56)
    local frame = box(page.picture)
    for name, part in pairs({ model = scene.model, plate = scene.plate, cc = scene.cc }) do
        local p = box(part)
        check(p.left >= frame.left and p.right <= frame.right and p.bottom >= frame.bottom and p.top <= frame.top,
            name .. " inside the picture")
    end
    local function shows(bodyOn)
        local what = "body " .. tostring(bodyOn)
        check(scene.missing.text == "", what .. ": no missing-picture note: " .. tostring(scene.missing.text))
        check((scene.cc.alpha == 1) == bodyOn, what .. ": the body icon full or dimmed")
    end
    shows(true)
    body:Click()
    shows(false)
    body:Click()
    shows(true)
    noErrors("the CC picture")
end)

-- The pictures put the frames where they stand on the screen by default: the timer list centred under you, Death
-- Mark left of its top, and combo points on their own left of the energy.
scenario("settings_preview_shows_the_default_layout", function()
    boot(nil)
    open()
    local function box(obj)
        local l, b, w, hgt = wow.rect(obj)
        return { left = l, bottom = b, right = l + w, top = b + hgt, x = l + w / 2 }
    end
    local scene = sceneOf(choose("Timers"))
    local you, rows, mark = box(scene.you), box(scene.rows), box(scene.mark)
    check(math.abs(rows.x - you.x) < 0.01 and rows.top < you.bottom, "the timers centred under you")
    check(mark.right < rows.left and mark.top <= rows.top and mark.bottom > rows.bottom, "Death Mark left of their top")
    scene = sceneOf(choose("Stealth"))
    local fight, blocked, marked = table.unpack(scene.examples)
    check(box(fight).right < box(blocked).left and box(blocked).right < box(marked).left, "three Stealth examples")
    check(fight.combat.edge.tone == "bad" and fight.vanish.edge.tone == "good" and box(fight.combat).right
        < box(fight.vanish).left, "in combat: one combat mark, Vanish open beside it")
    check(blocked.fire.edge.tone == "bad" and blocked.bleed.edge.tone == "warn" and not blocked.vanish,
        "blocked: the block bad, the bleed warn, no Vanish")
    check(marked.mark.edge.tone == "bad" and box(marked.mark).right - box(marked.mark).left
        > box(blocked.fire).right - box(blocked.fire).left, "the mark loud: bad, and larger")
    local page = choose("Resources")
    scene = sceneOf(page)
    controlIn(rowIn(page, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local pips, bar = box(scene.pips), box(scene.bar)
    check(pips.right < bar.left and pips.bottom < bar.top and pips.top > bar.bottom, "combo points left of the energy")
    noErrors("the default layout in the pictures")
end)

-- A timer's bar color on the Timers tab: the swatch beside its checkbox shows the theme's color and opens the game's
-- color picker; each turn of the wheel saves and paints the row and the picture, Cancel brings back what was there,
-- and picking the color it opened with keeps what was there. The color stays through a theme switch. Right-click brings
-- the theme's back, and the tab's reset every timer's own color and sound.
scenario("settings_timer_color_and_sound", function()
    local ns = boot(nil)
    open()
    local page = choose("Timers")
    local swatch = swatchIn(checkboxIn(page, "Rupture").parent)
    local db = RogueUIDB.features.trackers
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
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("tech")
    check(wears(rupture.bar) == "0.2,0.6,1", "tech: the player's color stays")
    page = choose("Timers")
    check(shows(swatch.Color.vertex) == "0.2,0.6,1", "and the swatch shows it")
    swatch.scripts.OnClick(swatch, "RightButton")
    check(db.ruptureColor == nil and shows(swatch.Color.vertex) == themes() and wears(rupture.bar) == themes(),
        "right-click: tech's Rupture color")
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.colorOkay()
    check(db.ruptureColor == nil, "opened and closed: still the theme's")
    -- The tab's reset: every timer's own color and sound give way to the theme's and the list's.
    swatch.scripts.OnClick(swatch, "LeftButton")
    wow.pickColor(1, 0, 0)
    wow.colorOkay()
    local sound = controlIn(checkboxIn(page, "Rupture").parent, "DropdownButton")
    sound:Pick("Bell")
    check(db.ruptureSound == "bell" and shows(db.ruptureColor) == "1,0,0", "Rupture's own color and sound")
    buttonIn(page, "Reset to defaults"):Click()
    check(db.ruptureColor == nil and db.ruptureSound == nil and wears(rupture.bar) == themes(), "reset: both gone")
    check(shows(swatch.Color.vertex) == themes() and sound.text == "Same as all timers", "the page shows it")
    -- Sap on the same tab: its color beside its checkbox, and the tab's reset covers it.
    local sapSwatch = swatchIn(checkboxIn(page, "Sap").parent)
    sapSwatch.scripts.OnClick(sapSwatch, "LeftButton")
    wow.pickColor(0, 1, 0)
    wow.colorOkay()
    check(wears(list.byKey.sap1.bar) == "0,1,0" and wears(list.byKey.sapTarget.frame.bar) == "0,1,0", "Sap's rows wear it")
    check(wears(sceneOf(page).saps.first.bar) == "0,1,0", "and Sap's rows in the picture")
    buttonIn(page, "Reset to defaults"):Click()
    check(RogueUIDB.features.sap.color == nil and wears(list.byKey.sap1.bar) == shows(ns.ui.Theme.Color("sap")),
        "the tab's reset: Sap's color the theme's")
    noErrors("picking colors")
end)

-- Walks every value of every option of every feature, one change at a time from the defaults, on the tab the feature
-- stands on, and calls visit(scene, what) at the defaults, with each feature turned off, and after each change: each
-- choice of a select or a sound, a toggle flipped, a range at its most and its least, a color picked and given back.
local function walkEveryValue(ns, visit)
    for _, f in ipairs(ns.platform.Features()) do
        local page = choose(tabTitleOf(ns, f))
        local scene = sceneOf(page)
        check(scene and scene.missing, f.id .. " has a picture")
        local function seen(what) visit(scene, f.id .. " " .. what) end
        seen("defaults")
        local enabled = f.tab ~= f.id and checkboxIn(page, f.title) or checkboxIn(page, "Enabled")
        enabled:Click()
        seen("turned off")
        enabled:Click()
        for _, option in ipairs(f.options) do
            local row = not option.onPicture and optionRow(page, f, option)
            if option.onPicture then
                local control = pictureControl(page, option)
                control.scripts.OnClick(control, "LeftButton")
                seen(option.key .. " flipped on the picture")
                control.scripts.OnClick(control, "LeftButton")
            elseif option.kind == "select" or option.kind == "sound" or option.kind == "timerSound" then
                local menu = controlIn(row, "DropdownButton")
                local was = menu.text
                for _, choice in ipairs(menu:Choices()) do
                    menu:Pick(choice)
                    seen(option.key .. " = " .. choice)
                end
                menu:Pick(was)
            elseif option.kind == "toggle" then
                local box = checkboxIn(page, option.label)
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
    local page = choose("Diminishing Returns")
    local scene = sceneOf(page)
    check(#page.rows.children == 1 and rowIn(page, "Position"), "only the position setting remains")
    check(scene.cells.width == 3 * 40, "three used categories in 40px columns")
    local icons = 0
    for _, child in ipairs(scene.cells.children) do
        if child.icon then
            icons = icons + 1
            check(child._points[1][4] == (icons - 0.5) * 40, "each icon centred in its column")
        end
    end
    check(icons == 3, "no icon for unused Blind")
    -- The tones say what the next control does: 50% still holds, 25% is risky, immune fails.
    local tones = {}
    for _, child in ipairs(scene.cells.children) do
        if rawget(child, "tone") then tones[#tones + 1] = child.text.text .. "=" .. child.tone end
    end
    check(table.concat(tones, ",") == "50%=normal,25%=warn,immune=bad", "the theme's tones: " .. table.concat(tones, ","))
    controlIn(rowIn(page, "Position"), "DropdownButton"):Pick("On target nameplate")
    check(scene.cells._points[1][2] == scene.plate, "cells move to the plate")
    noErrors("DR preview")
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
        local x, y = a:GetCenter()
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

-- The parts of a picture: each frame, texture and text in its world, and each text and frame on the scene itself, such
-- as the captions. A part's name is the scene's field that holds it, or its text.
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
    for _, o in ipairs(scene.world.children) do add(o) end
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

-- The parts a picture puts over one another on purpose, by tab: the CC icon on the middle of the enemy's body.
local OVERLAPS = {
    ["cc-portrait"] = { ["cc+model"] = true, ["otherCc+otherModel"] = true },
}
-- Tabs whose picture still breaks these rules and is being redrawn. Whoever redraws a picture takes its tab out of
-- here; the list ends empty and then goes.
local PENDING = {}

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

-- Every picture stays inside its frame and keeps its parts apart, on every tab, at every value the walk above turns,
-- with the chosen animation played through. Resources goes further: every energy and combo placement, at the defaults
-- and with the bar and the points at their biggest, the glow and each animation on. General: each theme, animation
-- off, the highest timer rows.
scenario("settings_pictures_stay_inside_and_apart", function()
    local ns = boot(nil)
    open()
    local function fits(scene, what)
        if PENDING[scene.tab] then return end
        local played = playsIn(scene)
        playThrough(scene)
        laidOut(scene, what, OVERLAPS[scene.tab], played)
    end
    walkEveryValue(ns, fits)

    local helper = choose("Sap Helper")
    local side = controlIn(rowIn(helper, "Nameplate side"), "DropdownButton")
    sliderIn(rowIn(helper, "Icon size")):SetValue(40)
    for _, edge in ipairs(side:Choices()) do
        side:Pick(edge)
        fits(sceneOf(helper), "Sap Helper at 40, " .. edge)
    end

    -- Lockpicking's grid, every box queued, one by one.
    local lockpick = choose("Lockpicking")
    checkboxIn(lockpick, "Queue new boxes for deletion"):Click()
    for key, cell in pairs(sceneOf(lockpick).boxes.cells) do
        cell.scripts.OnClick(cell, "LeftButton")
        fits(sceneOf(lockpick), "lockpick, queued up to " .. key)
    end

    local page = choose("Resources")
    local scene = sceneOf(page)
    local energy = controlIn(rowIn(page, "Energy bar"), "DropdownButton")
    local combo = controlIn(rowIn(page, "Combo points"), "DropdownButton")
    local effect = controlIn(rowIn(page, "Combo animation"), "DropdownButton")
    local health = controlIn(rowIn(page, "Health bar"), "DropdownButton")
    local function everyPlace(how)
        for _, e in ipairs(energy:Choices()) do
            energy:Pick(e)
            for _, c in ipairs(combo:Choices()) do
                combo:Pick(c)
                for _, hp in ipairs(health:Choices()) do
                    health:Pick(hp)
                    fits(scene, ("resources %s, health %s, energy %s, combo %s"):format(how, hp, e, c))
                end
            end
        end
    end
    everyPlace("at the defaults")
    sliderIn(rowIn(choose("General"), "Column width")):SetValue(400)
    choose("Resources")
    sliderIn(checkboxIn(page, "Show energy value").parent):SetValue(40)
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(32)
    sliderIn(checkboxIn(page, "Show health value").parent):SetValue(40)
    check(scene.pips.fullGlow, "full glow enabled for the animation walk")
    for _, choice in ipairs(effect:Choices()) do
        effect:Pick(choice)
        everyPlace("at the biggest, " .. choice)
    end

    local general = choose("General")
    local overview = sceneOf(general)
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    for _, name in ipairs(theme:Choices()) do
        theme:Pick(name)
        fits(overview, "general, theme " .. name)
    end
    checkboxIn(general, "Animation"):Click()
    fits(overview, "general, animation off")
    local narrow, wide = ns.ui.anchors.Column.Widths()
    local small, big = ns.ui.anchors.Scales()
    for _, width in ipairs({ narrow, 120, wide }) do
        for _, scale in ipairs({ small, 1, big }) do
            sliderIn(rowIn(general, "Column width")):SetValue(width)
            sliderIn(rowIn(general, "Scale")):SetValue(scale)
            fits(overview, ("general, column %d wide, scale %g"):format(width, scale))
            fits(sceneOf(choose("Timers")), ("timers, column %d wide, scale %g"):format(width, scale))
            fits(sceneOf(choose("Resources")), ("resources, column %d wide, scale %g"):format(width, scale))
            choose("General")
        end
    end
    noErrors("laying out every picture")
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
    check(resources.pips.shape == "round", "on the Resources picture too")
    choose("General")
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("tech")
    check(overview.pips.shape == "square" and resources.pips.shape == "square", "square points in tech")
    check(ns.ui.Theme.Applied(resources.bar) == "tech", "the bar wears tech")
    check(overview.motion.text:find("^Animation on"), "animation on")
    checkboxIn(general, "Animation"):Click()
    check(overview.motion.text:find("^Animation off"), "the picture says the animation is off")
    sliderIn(rowIn(general, "Scale")):SetValue(1.5)
    check(overview.rows.scale == 1.5, "the sample rows take the scale")
    check(overview.lock.text == "Frames are locked.", "locked")
    checkboxIn(general, "Lock frames"):Click()
    check(overview.lock.text:find("unlocked"), "the picture says the frames are unlocked")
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
        local page = choose(tabTitleOf(ns, f))
        for _, option in ipairs(f.options) do
            if option.kind == "sound" or option.kind == "timerSound" then
                check(speakerOf(optionRow(page, f, option)), f.id .. "." .. option.key .. ": a speaker beside the dropdown")
                speakers = speakers + 1
            end
        end
    end
    check(speakers >= 10, "sound options found: " .. speakers)
    local page = choose("Timers")
    local speaker, menu = speakerOf(checkboxIn(page, "Sap").parent)
    check(lastCall(speaker, "SetNormalAtlas")[2] == "voicechat-icon-speaker", "the game's speaker icon")
    local played = #wow.sounds
    menu:Pick("Bell")
    check(#wow.sounds == played + 1 and wow.sounds[#wow.sounds].file == 566558 and wow.sounds[#wow.sounds].channel == "Master",
        "a pick plays the preset once")
    check(RogueUIDB.features.sap.sound == "bell", "and saves it")
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(#wow.sounds == played + 2 and wow.sounds[#wow.sounds].file == 566558, "the speaker plays it again")
    menu:Pick("No sound")
    check(RogueUIDB.features.sap.sound == false and #wow.sounds == played + 2, "No sound plays nothing")
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(#wow.sounds == played + 2, "nor does the speaker")
    -- A timer's own sound follows the timer list's until it gets one: the pick and the speaker play the list's.
    check(menu:Choices()[1] == "Same as all timers", "a timer's sound starts with the list's")
    menu:Pick("Same as all timers")
    check(RogueUIDB.features.sap.sound == nil and wow.sounds[#wow.sounds].file == 567458 and #wow.sounds == played + 3,
        "Same as all timers saves nil and plays the list's alarm3")
    local general = choose("General")
    local listSpeaker, listMenu = speakerOf(rowIn(general, "Timer sound"))
    check(listMenu.text == "Alarm clock" and listMenu:Choices()[1] == "No sound", "General: the timer list's sound")
    listMenu:Pick("Flag taken")
    check(RogueUIDB.listSounds.timers == "flagTaken" and wow.sounds[#wow.sounds].file == 569200, "picked and played")
    listSpeaker.scripts.OnClick(listSpeaker, "LeftButton")
    check(wow.sounds[#wow.sounds].file == 569200 and #wow.sounds == played + 5, "its speaker plays it again")
    page = choose("Timers")
    speaker = speakerOf(checkboxIn(page, "Sap").parent)
    speaker.scripts.OnClick(speaker, "LeftButton")
    check(wow.sounds[#wow.sounds].file == 569200, "Sap's speaker plays the list's new sound")
    speaker.scripts.OnEnter(speaker)
    check(GameTooltip.shown and GameTooltip.text == "Play the sound", "the speaker says what it does")
    speaker.scripts.OnLeave(speaker)
    noErrors("playing sounds")
end)

-- Reset to defaults on a feature's tab: its options, enabled and its places on the screen; the rest of its settings,
-- such as the chosen poisons, stay.
scenario("settings_reset_feature_to_defaults", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local db = RogueUIDB.features.resources
    -- Combo points on their own, and a drag saved another place for them; the next settings change puts them there.
    controlIn(rowIn(page, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local frame = h.screenFrame("Combo Points")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 96, 96 }
    sliderIn(checkboxIn(page, "Glow at full combo points").parent):SetValue(20)
    check(frame._points[1][4] == 96, "moved")
    checkboxIn(page, "Energy cost marks"):Click()
    checkboxIn(page, "Enabled"):Click()
    check(db.enabled == false, "off")
    buttonIn(page, "Reset to defaults"):Click()
    check(db.enabled == true and db.comboSize == 14 and db.costMarks == false and db.combo == "with-energy",
        "options back")
    check(db.comboLayout.point[4] == -168 and db.comboLayout.point[5] == -88, "the place back")
    check(h.overlayOf(frame).pinned == false and frame.parent ~= UIParent, "the points back with the energy")
    check(checkboxIn(page, "Enabled"):GetChecked() and not checkboxIn(page, "Energy cost marks"):GetChecked(),
        "the checkboxes show it")
    check(controlIn(rowIn(page, "Combo points"), "DropdownButton").text == "Above the energy bar", "the dropdown shows it")
    check(sliderIn(checkboxIn(page, "Glow at full combo points").parent).Labels[2].text == "14", "the slider shows it")
    check(sceneOf(page).bar.width == 120 and sceneOf(page).world.alpha == 1, "the picture shows it")
    check(tabFor("Resources").label.fontObject == "GameFontHighlight", "the tab is lit again")
    -- Weapons: the warning goes back, the poisons picked for each hand stay.
    local weapons = choose("Poisons & Buffs")
    local wdb = RogueUIDB.features.weapons
    wdb.choice[16] = 8928
    sliderIn(rowIn(weapons, "Warn minutes before it ends (0: never)")):SetValue(10)
    buttonIn(weapons, "Reset to defaults"):Click()
    check(wdb.warnMinutes == 3 and wdb.choice[16] == 8928, "the warning back, the chosen poison kept")
    -- Another feature's settings stay as they are.
    check(RogueUIDB.features.sap.exactTarget == true, "untouched")
    noErrors("resetting features")
end)

-- In combat a reset saves at once and the page shows it; the features and the frames take it after combat.
scenario("settings_reset_in_combat_applies_after", function()
    local ns, logs = bootSettings()
    open()
    local resources = choose("Resources")
    controlIn(rowIn(resources, "Combo points"), "DropdownButton"):Pick("Separate on screen")
    local frame = h.screenFrame("Combo Points")
    RogueUIDB.features.resources.comboLayout.point = { "CENTER", "UIParent", "CENTER", 96, 96 }
    sliderIn(checkboxIn(resources, "Glow at full combo points").parent):SetValue(20)
    local page = choose("Test fake")
    controlIn(rowIn(page, "Side"), "DropdownButton"):Pick("Right")
    checkboxIn(page, "Enabled"):Click()
    local heard = #logs.fake
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    buttonIn(page, "Reset to defaults"):Click()
    check(RogueUIDB.features.fake.side == "LEFT" and RogueUIDB.features.fake.enabled == true, "saved at once")
    check(checkboxIn(page, "Enabled"):GetChecked() and controlIn(rowIn(page, "Side"), "DropdownButton").text == "Left",
        "the page shows the defaults at once")
    check(#logs.fake == heard, "the feature hears nothing in combat")
    resources = choose("Resources")
    buttonIn(resources, "Reset to defaults"):Click()
    check(RogueUIDB.features.resources.comboLayout.point[4] == -168, "the place saved at once")
    check(frame._points[1][4] == 96, "the frame stays until combat ends")
    noErrors("resetting in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(logs.fake[#logs.fake] == "enable", "after combat the feature starts again: " .. table.concat(logs.fake, ","))
    check(not h.overlayOf(frame).pinned and RogueUIDB.features.resources.combo == "with-energy",
        "the points back with the energy")
    noErrors("after combat")
end)

-- General's own reset covers the theme, the animation, the lock, the scale, the column and the timer sound;
-- "Reset everything..." asks first
-- and then resets the features too.
scenario("settings_reset_everything_asks_first", function()
    local ns = boot(nil)
    open()
    local general = shownPage()
    local list = ns.ui.TimerList("timers")
    local function mess()
        controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("tech")
        checkboxIn(general, "Animation"):Click()
        checkboxIn(general, "Lock frames"):Click()
        sliderIn(rowIn(general, "Scale")):SetValue(1.3)
        sliderIn(rowIn(general, "Column width")):SetValue(250)
        controlIn(rowIn(general, "Timer sound"), "DropdownButton"):Pick("Bell")
        RogueUIDB.column.point = { "TOP", "UIParent", "CENTER", 40, 40 }
        ns.platform.SetOption("sap", "exactTarget", false)
        ns.platform.SetEnabled("dr", false)
    end
    local function generalIsDefault(when)
        check(RogueUIDB.theme == "blizzard" and ns.ui.Theme.Current() == "blizzard", when .. ": the default theme")
        check(next(RogueUIDB.animations) == nil and ns.ui.Theme.Animated(), when .. ": every theme animates")
        check(RogueUIDB.locked == true and ns.ui.anchors.IsLocked(), when .. ": locked")
        check(ns.ui.anchors.Scale() == 1 and RogueUIDB.scale == 1 and h.column().scale == 1, when .. ": scale 1")
        check(ns.ui.anchors.Column.Width() == 120 and RogueUIDB.columnWidth == 120 and list.root.width == 120,
            when .. ": the column 120 wide")
        check(list:Sound() == "alarm3" and RogueUIDB.listSounds.timers == nil, when .. ": the timers ring alarm3")
        local point = RogueUIDB.column.point
        check(point[1] == "TOP" and point[4] == 0 and point[5] == -56, when .. ": the column in its place")
        check(h.column()._points[1][1] == "TOP" and h.column()._points[1][4] == 0, when .. ": and on the screen there")
        check(controlIn(rowIn(general, "Theme"), "DropdownButton").text == "blizzard"
            and checkboxIn(general, "Lock frames"):GetChecked() and checkboxIn(general, "Animation"):GetChecked()
            and sliderIn(rowIn(general, "Scale")).Labels[2].text == "1.0"
            and sliderIn(rowIn(general, "Column width")).Labels[2].text == "120"
            and controlIn(rowIn(general, "Timer sound"), "DropdownButton").text == "Alarm clock", when .. ": the page shows it")
    end
    mess()
    buttonIn(general, "Reset to defaults"):Click()
    generalIsDefault("General's reset")
    check(RogueUIDB.features.sap.exactTarget == false and RogueUIDB.features.dr.enabled == false, "the features keep theirs")

    mess()
    buttonIn(general, "Reset everything..."):Click()
    local popup = wow.popups[#wow.popups]
    check(popup and popup.which == "ROGUEUI_RESET_ALL" and popup.shown, "it asks first")
    local dialog = StaticPopupDialogs.ROGUEUI_RESET_ALL
    check(dialog.button1 == "Reset everything" and dialog.button2 == "Cancel" and dialog.hideOnEscape, "yes or cancel")
    check(RogueUIDB.theme == "tech" and RogueUIDB.features.sap.exactTarget == false, "nothing reset before the answer")
    popup:Hide()
    check(RogueUIDB.theme == "tech", "cancelled: nothing reset")
    buttonIn(general, "Reset everything..."):Click()
    check(wow.acceptPopup("ROGUEUI_RESET_ALL"), "accepted")
    generalIsDefault("everything reset")
    check(RogueUIDB.features.sap.exactTarget == true and RogueUIDB.features.dr.enabled == true
        and RogueUIDB.features.resources.comboSize == 14, "every feature back to its defaults")
    check(tabFor("Diminishing Returns").label.fontObject == "GameFontNormal", "the tabs show it")
    noErrors("resetting everything")
end)

scenario("settings_theme_and_lock", function()
    local ns = bootSettings()
    SlashCmdList.ROGUEUI("config")
    local w = RogueUISettingsFrame
    local general = shownPage()
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    check(table.concat(theme:Choices(), ",") == "blizzard,minimal,tech", "themes from Theme.Names")
    check(theme.text == "blizzard", "current theme shown")
    theme:Pick("tech")
    check(ns.ui.Theme.Current() == "tech" and RogueUIDB.theme == "tech", "theme set")
    local lock = checkboxIn(general, "Lock frames")
    check(lock:GetChecked() == true, "locked by default")
    lock:Click()
    check(ns.ui.anchors.IsLocked() == false, "unchecking unlocks")
    local overlay = h.overlayOf(h.column())
    check(overlay.shown, "unlock shows the overlay")
    -- /rui lock elsewhere, then reopen: the checkbox follows.
    SlashCmdList.ROGUEUI("lock")
    SlashCmdList.ROGUEUI("theme minimal")
    w.CloseButton.scripts.OnClick(w.CloseButton)
    check(not w.shown, "close button hides")
    SlashCmdList.ROGUEUI("")
    check(lock:GetChecked() == true and theme.text == "minimal", "reopen rereads lock and theme")
    noErrors("theme and lock")
end)

-- The animation checkbox is the current theme's: off in one theme, on in the others, and a theme pick rereads it.
scenario("settings_animation_per_theme", function()
    local ns = bootSettings()
    SlashCmdList.ROGUEUI("config")
    local general = shownPage()
    local theme = controlIn(rowIn(general, "Theme"), "DropdownButton")
    local animate = checkboxIn(general, "Animation")
    check(animate and animate:GetChecked() == true and ns.ui.Theme.Animated(), "themes animate by default")
    animate:Click()
    check(not ns.ui.Theme.Animated() and RogueUIDB.animations.blizzard == false, "off for blizzard, saved")
    theme:Pick("tech")
    check(animate:GetChecked() == true and ns.ui.Theme.Animated(), "tech still animates")
    theme:Pick("blizzard")
    check(animate:GetChecked() == false, "back to blizzard: off")
    animate:Click()
    check(ns.ui.Theme.Animated() and RogueUIDB.animations.blizzard == nil, "on again")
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
    check(RogueUIDB.features.fake.enabled == false and RogueUIDB.features.fake.side == "RIGHT", "saved at once")
    check(#logs.fake == 1, "the feature hears nothing in combat")
    local general = choose("General")
    controlIn(rowIn(general, "Theme"), "DropdownButton"):Pick("tech")
    checkboxIn(general, "Lock frames"):Click()
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(footer.text == "", "footer cleared after combat")
    check(logs.fake[2] == "disable", "disable applied after combat: " .. table.concat(logs.fake, ","))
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
    -- A page's column is as tall as its rows shown.
    local total = 0
    for _, row in ipairs(page.rows.children) do
        if row.shown then total = total + row.height end
    end
    check(page.rows.height == total and total > 0, "the column as tall as its rows")
    noErrors("reopening")
end)

-- The scale and the column's width stand on General: each slider shows its range and value, sets it on the step,
-- and rereads it on reopening.
scenario("settings_scale_and_column_width", function()
    local ns = boot(nil)
    open()
    local general = shownPage()
    local anchors, Column = ns.ui.anchors, ns.ui.anchors.Column
    local scale, width = sliderIn(rowIn(general, "Scale")), sliderIn(rowIn(general, "Column width"))
    check(scale.Slider.min == 0.5 and scale.Slider.max == 1.5 and scale.Slider.step == 0.1 and scale.Labels[2].text == "1.0",
        "scale 0.5 to 1.5 by 0.1, at 1")
    check(width.Slider.min == 60 and width.Slider.max == 400 and width.Slider.step == 5 and width.Labels[2].text == "120",
        "width 60 to 400 by 5, at 120")
    scale:SetValue(1.24)
    check(anchors.Scale() == 1.2 and RogueUIDB.scale == 1.2 and h.column().scale == 1.2, "a move sets the scale on the step")
    width:SetValue(203)
    check(Column.Width() == 205 and RogueUIDB.columnWidth == 205 and h.column().width == 205,
        "a move sets the width on the step")
    check(ns.ui.TimerList("timers").root.width == 205, "the timer list takes it")
    anchors.SetScale(0.8)
    Column.SetWidth(150)
    RogueUISettingsFrame:Hide()
    open()
    check(sliderIn(rowIn(general, "Scale")).Labels[2].text == "0.8"
        and sliderIn(rowIn(general, "Column width")).Labels[2].text == "150", "reopening rereads both")
    noErrors("setting the scale and the width in the window")
end)

scenario("settings_entries_and_slash", function()
    local ns = boot(nil)
    local category = wow.addonCategories and wow.addonCategories[1]
    check(category and category.name == "RogueUI", "AddOns page registered")
    local button = findIn(category.frame, function(o) return o.objType == "Button" end)
    button:Click()
    check(RogueUISettingsFrame and RogueUISettingsFrame.shown, "the page's button opens the window")
    RogueUISettingsFrame:Hide()
    local entry = AddonCompartmentFrame.registeredAddons[1]
    check(entry and entry.text == "RogueUI", "compartment entry")
    entry.func({}, { buttonName = "LeftButton" }, {})
    check(RogueUISettingsFrame.shown, "compartment opens the window")
    wow.printed = {}
    SlashCmdList.ROGUEUI("help")
    local out = table.concat(wow.printed, "\n")
    check(out:find("/rui config", 1, true) and out:find("/rui probe", 1, true) and out:find("/rui help", 1, true), "help lists commands")
    wow.printed = {}
    SlashCmdList.ROGUEUI("nonsense")
    check(#wow.printed > 3, "unknown command prints help")
    SlashCmdList.ROGUEUI("theme tech")
    check(ns.ui.Theme.Current() == "tech", "theme command kept")
    SlashCmdList.ROGUEUI("unlock")
    check(ns.ui.anchors.IsLocked() == false, "unlock kept")
    -- Without the settings feature /rui falls back to help.
    EventRegistry.callbacks["RogueUI.OpenSettings"] = nil
    wow.printed = {}
    SlashCmdList.ROGUEUI("")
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
    local db = RogueUIDB.features.fake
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
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    local column = h.column()
    local mover = h.overlayOf(column)
    anchors.SetLocked(false)
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + 64, 384 + 64 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    anchors.SetLocked(true)
    check(column._points[1][4] == 64 and RogueUIDB.column.point[4] == 64, "the column moved")
    check(anchors.Reset(RogueUIDB.column) == true, "the column's layout resets")
    check(RogueUIDB.column.point[4] == 0 and column._points[1][4] == 0 and column._points[1][5] == -56,
        "to its default, frame and all")
    -- Combo points on their own, then back in the energy's frame: only the saved point changes.
    local db = RogueUIDB.features.resources
    ns.platform.SetOption("resources", "combo", "separate")
    local frame = h.screenFrame("Combo Points")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 64, 64 }
    ns.platform.SetOption("resources", "comboSize", 16)
    check(frame._points[1][4] == 64, "combo points moved")
    check(anchors.Reset(db.comboLayout) == true and frame._points[1][4] == -168, "combo points back at their default")
    ns.platform.SetOption("resources", "combo", "with-energy")
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 64, 64 }
    local before = frame._points[1]
    check(anchors.Reset(db.comboLayout) == true and db.comboLayout.point[4] == -168, "saved point reset")
    check(frame._points[1] == before, "the frame stays with the energy")
    -- A feature that never started: its layout resets all the same.
    local weapons = RogueUIDB.features.weapons
    check(anchors.Reset(weapons.choice) == false, "a table with no default point is no layout")
    -- The lock.
    anchors.SetLocked(false)
    anchors.ResetLock()
    check(anchors.IsLocked() and RogueUIDB.locked == true, "the lock back on")
    -- The theme.
    ns.ui.Theme.Set("tech")
    ns.ui.Theme.SetAnimated(false)
    ns.ui.Theme.Reset()
    check(ns.ui.Theme.Current() == "blizzard" and ns.ui.Theme.Animated() and next(RogueUIDB.animations) == nil, "the theme back")
    noErrors("resetting layouts")
end)

-- /rui probe --------------------------------------------------------------------------------------------------
local function probed(phase, name)
    for _, line in ipairs(RogueUIDB.probe[phase] or {}) do
        if line:find("^" .. name .. ": ") then return line:sub(#name + 3) end
    end
end

scenario("probe_reads_auras_only_when_readable", function()
    local ns = boot(nil)
    wow.addAura("player", { spellId = 9080, name = "Hamstring", icon = 1, duration = 10, expirationTime = wow.now + 10 })
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    local reads = wow.auraReads
    SlashCmdList.ROGUEUI("probe")
    check(wow.auraReads == reads and (wow.tooltipReads or 0) == 0, "in combat: no aura read")
    check(probed("combat", "player debuffs"):find("^skipped") and probed("combat", "target debuff duration"):find("^skipped"),
        "aura checks say why they were skipped")
    check(probed("combat", "gate protected") == "false", "the gate's view is recorded")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.restrict("PvPMatch", true)
    reads = wow.auraReads
    SlashCmdList.ROGUEUI("probe")
    check(wow.auraReads == reads, "in a PvP match out of combat: no aura read either")
    check(probed("rest", "filter HARMFUL|PLAYER"):find("^skipped"), "filter checks skipped too")
    check(probed("rest", "restriction PvPMatch") == "2", "the restriction state is recorded")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    SlashCmdList.ROGUEUI("probe")
    check(wow.auraReads > reads and probed("rest", "player debuff Hamstring"), "auras readable: read")
    -- The probe arms itself for the next fight; that snapshot runs in combat and reads nothing.
    reads = wow.auraReads
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(2.1)
    check(wow.auraReads == reads and probed("combat", "player debuffs"):find("^skipped"), "the armed snapshot reads nothing")
    noErrors("probing")
end)

-- In a battleground the probe tells what the Sap feature can lean on: its client rows, how it knows the target and the
-- focus, and whether the nameplates' combat flags read; in the chat too, as no /reload is wanted there.
scenario("probe_reports_what_sap_leans_on", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { sap = { enabled = false } } })
    SlashCmdList.ROGUEUI("probe")
    check(probed("rest", "Sap row on focus") == "none: Sap has not been on", "Sap off: no row")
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
    SlashCmdList.ROGUEUI("probe")
    local built = probed("rest", "Sap focus aura row could be built now")
    check(built == "false (gate auraFrames)", "the gate's answer: " .. tostring(built))
    check(probed("rest", "Sap row on focus") == "waiting: built once the gate allows auraFrames", "the focus's row waits: "
        .. tostring(probed("rest", "Sap row on focus")))
    check(probed("rest", "Sap knows target by") == "name" and probed("rest", "focus GUID") == "secret",
        "a player with a secret GUID: known by name")
    check(probed("rest", "nameplates UnitAffectingCombat")
        == "players 1 readable, 1 secret, 0 refused; others 0 readable, 0 secret, 1 refused",
        "the combat flags counted: " .. tostring(probed("rest", "nameplates UnitAffectingCombat")))
    check(probed("rest", "nameplates GUID") == "players 1 readable, 1 secret, 0 refused; others 1 readable, 0 secret, 0 refused",
        "the GUIDs counted: " .. tostring(probed("rest", "nameplates GUID")))
    local chat = table.concat(wow.printed, "\n", printed + 1)
    check(chat:find("nameplates UnitAffectingCombat: players 1 readable", 1, true)
        and chat:find("Sap row on target: waiting", 1, true), "in the chat as well")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    SlashCmdList.ROGUEUI("probe")
    check(probed("rest", "Sap row on target") == "live" and probed("rest", "Sap row on focus")
        == "suppressed: the focus is the target", "out of the match: the target's row live, the focus's suppressed: "
        .. tostring(probed("rest", "Sap row on focus")))
    ns.platform.SetOption("sap", "exactTarget", false)
    SlashCmdList.ROGUEUI("probe")
    check(probed("rest", "Sap row on target") == "off: Sap or its exact timer option is off", "the option off: said so")
    noErrors("probing Sap")
end)

-- The rows a page shows, top down. They stack from the top with no gap and no overlap, and the column is as tall as
-- they are.
local function shownRows(page)
    local list = {}
    for _, row in ipairs(page.rows.children) do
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
    check(page.rows.height == math.max(1, -y), "the column as tall as the rows shown")
    return list
end

-- A row shows only while its option does something in the current setup: a part's settings while the part shows, an
-- offset while its part stands on the target's nameplate. The rows under a hidden one move up with no gap, at once
-- after a pick on the page or a change from elsewhere, and the tab's reset brings the default rows back.
scenario("settings_rows_follow_their_conditions", function()
    local ns = boot(nil)
    open()
    local page = choose("Resources")
    local function shows(label)
        local o = checkboxIn(page.rows, label) or textIn(page.rows, label)
        check(o, "a control for " .. label)
        return o:IsVisible()
    end
    local function energyOffset() return buttonIn(checkboxIn(page, "Energy cost marks").parent, "0"):IsVisible() end
    local function pick(label, choice) controlIn(rowIn(page, label), "DropdownButton"):Pick(choice) end
    for _, label in ipairs({ "Show health value", "Show energy value", "Energy cost marks", "Glow at full combo points",
        "Combo animation" }) do
        check(shows(label), "defaults: " .. label)
    end
    check(not shows("Combo points offset") and not energyOffset(), "defaults: no offset on the screen")
    local full = #shownRows(page)
    check(full == 8, "eight rows by default: " .. full)
    pick("Health bar", "Hidden")
    check(not shows("Show health value") and #shownRows(page) == full - 1, "health hidden: its row goes")
    pick("Energy bar", "Below target nameplate")
    check(energyOffset() and shows("Combo points offset") and #shownRows(page) == full,
        "energy on the plate: its offset, and the offset of the points it holds")
    pick("Energy bar", "Hidden")
    check(not shows("Show energy value") and not shows("Energy cost marks") and not shows("Combo points offset"),
        "energy hidden: its rows and the offsets go")
    pick("Combo points", "Above target nameplate")
    check(shows("Combo points offset") and shows("Glow at full combo points"), "points on the plate: their offset")
    pick("Combo points", "Hidden")
    check(not shows("Glow at full combo points") and not shows("Combo animation") and not shows("Combo points offset"),
        "points hidden: their rows go")
    check(#shownRows(page) == 3, "all three hidden: the three places")
    ns.platform.SetOption("resources", "combo", "plate-bottom")
    check(shows("Combo animation") and shows("Combo points offset") and #shownRows(page) == 6,
        "a change from elsewhere: the rows follow")
    buttonIn(page, "Reset to defaults"):Click()
    check(#shownRows(page) == full and shows("Show health value") and not shows("Combo points offset"),
        "reset: the default rows")
    -- A timer's color and sound show while it is on, Sap's options while Sap is on.
    page = choose("Timers")
    local rupture = checkboxIn(page, "Rupture")
    rupture:Click()
    check(not swatchIn(rupture.parent):IsVisible() and not controlIn(rupture.parent, "DropdownButton"):IsVisible()
        and rupture:IsVisible(), "Rupture off: its checkbox, no color, no sound")
    rupture:Click()
    check(swatchIn(rupture.parent):IsVisible() and controlIn(rupture.parent, "DropdownButton"):IsVisible(), "on: back")
    local before = #shownRows(page)
    local sap = checkboxIn(page, "Sap")
    sap:Click()
    check(not checkboxIn(page, "Exact Sap timer on target and focus"):IsVisible() and #shownRows(page) == before - 1
        and not swatchIn(sap.parent):IsVisible(), "Sap off: its options go")
    sap:Click()
    check(#shownRows(page) == before, "Sap on: back")
    -- The warning sound shows with a warning, the deletion sound while boxes queue.
    page = choose("Poisons & Buffs")
    sliderIn(rowIn(page, "Warn minutes before it ends (0: never)")):SetValue(0)
    check(not rowIn(page, "Warning sound"):IsVisible(), "no warning: no warning sound")
    shownRows(page)
    page = choose("Lockpicking")
    check(not rowIn(page, "Sound after deletion"):IsVisible(), "no queue: no deletion sound")
    checkboxIn(page, "Queue new boxes for deletion"):Click()
    check(rowIn(page, "Sound after deletion"):IsVisible(), "queueing: the deletion sound")
    noErrors("rows following their conditions")
end)

-- An option's condition is a function of its feature's saved settings, and an option on the picture stands beside
-- nothing.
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
        check(try({ key = "more", kind = "range", label = "More", min = 0, max = 2, step = 1, onPicture = true }),
            "an option on the picture")
        check(not try({ key = "more", kind = "range", label = "More", min = 0, max = 2, step = 1, onPicture = true,
            beside = "on" }), "on the picture and beside a toggle: refused")
    end)
end)

-- Lockpicking: the box types are their items' icons on the picture, shown while boxes queue. A click queues a type or
-- stops it, through the saved key a checkbox had; a queued type shows in colour with a check mark, the others grey; the
-- tooltip names the box. A box dropped from the bags, or clicked in with it on the cursor, queues its type; anything
-- else stays on the cursor.
scenario("settings_lockpick_box_grid", function()
    local ns = boot(nil)
    open()
    local page = choose("Lockpicking")
    local scene = sceneOf(page)
    local db = RogueUIDB.features.lockpick
    local feature
    for _, f in ipairs(ns.platform.Features()) do if f.id == "lockpick" then feature = f end end
    check(not scene.queue:IsVisible(), "no grid until queueing is on")
    checkboxIn(page, "Queue new boxes for deletion"):Click()
    check(scene.queue:IsVisible(), "queueing: the grid")
    local cells, byID = {}, {}
    for _, option in ipairs(feature.options) do
        if option.itemID then
            local cell = pictureControl(page, option)
            check(cell and cell.icon.texture == C_Item.GetItemIconByID(option.itemID), option.label .. ": its item's icon")
            check(not checkboxIn(page, option.label), option.label .. ": no checkbox")
            cells[#cells + 1] = cell
            byID[option.itemID] = cell
        end
    end
    check(#cells == 13, "thirteen box types")
    local function grey(cell) return lastCall(cell.icon, "SetDesaturated")[2] == true and not cell.check.shown end
    for _, cell in ipairs(cells) do check(grey(cell), cell.option.label .. ": grey at first") end
    -- Two rows, seven and six, the second centred under the first, the cells apart.
    local tops = {}
    for _, cell in ipairs(cells) do
        local l, b, w, hgt = wow.rect(cell)
        tops[b + hgt] = (tops[b + hgt] or 0) + 1
        for _, other in ipairs(cells) do
            if other ~= cell then
                check(not meet(boxOf(l, b, w, hgt), boxOf(wow.rect(other))), cell.option.label .. " apart from " .. other.option.label)
            end
        end
    end
    local counts = {}
    for _, n in pairs(tops) do counts[#counts + 1] = n end
    table.sort(counts)
    check(#counts == 2 and counts[1] == 6 and counts[2] == 7, "rows of seven and six")
    local battered, heavy = byID[16882], byID[16885]
    check(wow.rect(cells[8]) - wow.rect(cells[1]) == 23, "the second row centred")
    battered.scripts.OnClick(battered, "LeftButton")
    check(db.delete16882 == true and not grey(battered) and battered.check.shown, "a click queues Battered Junkbox")
    check(grey(heavy) and db.delete16885 == false, "the others stay")
    battered.scripts.OnEnter(battered)
    check(GameTooltip.shown and GameTooltip.text == "Battered Junkbox", "the tooltip names it")
    battered.scripts.OnLeave(battered)
    battered.scripts.OnClick(battered, "LeftButton")
    check(db.delete16882 == false and grey(battered), "a second click stops it")
    local cursor = 2589
    GetCursorInfo = function() if cursor then return "item", cursor end end
    ClearCursor = function() cursor = nil end
    heavy.scripts.OnReceiveDrag(heavy)
    check(cursor == 2589 and not db.delete2589 and db.delete16885 == false, "an unlisted item stays on the cursor")
    heavy.scripts.OnClick(heavy, "LeftButton")
    check(cursor == 2589 and db.delete16885 == false, "and a click with it toggles nothing")
    cursor = 16883
    heavy.scripts.OnReceiveDrag(heavy)
    check(not cursor and db.delete16883 == true and db.delete16885 == false and not grey(byID[16883]),
        "a dropped box queues its own type and leaves the cursor")
    cursor = 16884
    battered.scripts.OnClick(battered, "LeftButton")
    check(not cursor and db.delete16884 == true and db.delete16882 == false, "a click with a box on the cursor drops it")
    page.reset:Click()
    check(not scene.queue:IsVisible() and not db.delete16883 and not db.delete16884 and not db.autoDelete,
        "reset clears queueing and the types")
    noErrors("lockpick grid")
end)

-- CC on Target: where its body icons sit and how big, only while they are on.
scenario("settings_rows_follow_body", function()
    boot(nil)
    open()
    local page = choose("CC on Target")
    local body = checkboxIn(page, "On the enemy's body")
    local rows = { checkboxIn(page, "On every enemy nameplate"), rowIn(page, "Icon size"), rowIn(page, "Offset on the body") }
    for _, row in ipairs(rows) do check(row:IsVisible(), "body on: shown") end
    body:Click()
    for _, row in ipairs(rows) do check(not row:IsVisible(), "body off: hidden") end
    shownRows(page)
    body:Click()
    noErrors("rows on the CC tab")
end)
