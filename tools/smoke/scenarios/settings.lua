-- Scenarios for features/settings: the window, its entries and /rui.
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
-- The checkbox labelled text, or the control in the row captioned text.
local function checkboxFor(text)
    return findIn(RogueUISettingsFrame, function(o) return o.objType == "CheckButton" and o.Text.text == text end)
end
local function rowFor(text)
    local label = findIn(RogueUISettingsFrame, function(o) return o.objType == "FontString" and o.text == text end)
    check(label, "caption " .. text)
    return label.parent
end
local function controlIn(row, kind)
    return findIn(row, function(o) return o.objType == kind end)
end
local function sliderIn(row)
    return findIn(row, function(o) return rawget(o, "Slider") ~= nil end)
end

local FAKE_OPTIONS = {
    { key = "glow", kind = "toggle", label = "Glow" },
    { key = "scale", kind = "range", label = "Scale", min = 0.5, max = 2, step = 0.1 },
    { key = "count", kind = "range", label = "Targets", min = 1, max = 5, step = 1 },
    { key = "side", kind = "select", label = "Side", values = { { value = "LEFT", label = "Left" }, { value = "RIGHT", label = "Right" } } },
    { key = "mode", kind = "select", label = "Mode", values = { "big", "small" } },
    { key = "alert", kind = "sound", label = "Sound when it fades" },
}
local function bootSettings()
    return bootWith(function(ns)
        return {
            fake = recorder(ns, "fake", { enabled = true, glow = false, scale = 1, count = 2, side = "LEFT", mode = "big", alert = "alarm3" }, FAKE_OPTIONS),
            later = recorder(ns, "later", { enabled = false }),
        }
    end)
end

scenario("settings_window_every_kind", function()
    local before = {}
    for k in pairs(_G) do before[k] = true end
    local ns, logs = bootSettings()
    SlashCmdList.ROGUEUI("")
    local w = RogueUISettingsFrame
    check(w and w.shown and w.template == "ButtonFrameTemplate", "/rui opens a ButtonFrameTemplate window")
    check(w.TitleText.text == "RogueUI" and w.portrait, "titled, with a portrait")
    check(UISpecialFrames[1] == "RogueUISettingsFrame", "Escape closes it")
    check(w.calls and #wow.errors == 0, "no errors opening: " .. table.concat(wow.errors, "; "))

    -- One section per feature, in Features() order, each led by its enable checkbox.
    local titles = {}
    for _, f in ipairs(ns.platform.Features()) do
        local box = checkboxFor(f.title)
        check(box, "section for " .. f.id)
        check(box:GetChecked() == f.db.enabled, f.id .. " checkbox shows db.enabled")
        titles[#titles + 1] = box.parent
    end
    for i = 2, #titles do
        check(titles[i]._points[1][4] == 0 and titles[i]._points[1][5] < titles[i - 1]._points[1][5], "sections stacked top down")
    end

    -- toggle
    local glow = checkboxFor("Glow")
    check(glow and glow:GetChecked() == false, "toggle reads db")
    glow:Click()
    check(RogueUIDB.features.fake.glow == true and logs.fake[#logs.fake] == "settings", "toggle writes through SetOption")

    -- range: value text, rounding to step, no write when the value did not change
    local scale = sliderIn(rowFor("Scale"))
    check(scale.Labels[MinimalSliderWithSteppersMixin.Label.Right].text == "1.0", "value text with step's decimals: " .. tostring(scale.Labels[2].text))
    check(scale.Slider.min == 0.5 and scale.Slider.max == 2 and math.abs(scale.Slider.step - 0.1) < 1e-9, "min, max, step")
    local writes = #logs.fake
    scale:SetValue(1.26)
    check(math.abs(RogueUIDB.features.fake.scale - 1.3) < 1e-9, "rounded to the step: " .. RogueUIDB.features.fake.scale)
    check(scale.Labels[2].text == "1.3", "value text follows")
    scale:SetValue(1.28)
    check(#logs.fake == writes + 1, "a drag inside one step writes once")
    local count = sliderIn(rowFor("Targets"))
    check(count.Labels[2].text == "2", "integer step shows no decimals")
    count:SetValue(5)
    check(RogueUIDB.features.fake.count == 5, "range saved")

    -- select, keyed and bare values
    local side = controlIn(rowFor("Side"), "DropdownButton")
    check(side.text == "Left", "keyed select shows the label of db's value")
    side:Pick("Right")
    check(RogueUIDB.features.fake.side == "RIGHT" and side.text == "Right", "keyed select saves value")
    local mode = controlIn(rowFor("Mode"), "DropdownButton")
    check(mode.text == "big", "bare value is its own label")
    mode:Pick("small")
    check(RogueUIDB.features.fake.mode == "small", "bare select saved")

    -- sound: presets plus "No sound", pick plays, the play button plays the current one
    local alertRow = rowFor("Sound when it fades")
    local alert = controlIn(alertRow, "DropdownButton")
    local choices = alert:Choices()
    check(choices[1] == "No sound" and #choices == #ns.data.sounds + 1, "sound choices: " .. table.concat(choices, ","))
    check(alert.text == "Alarm clock", "sound shows the preset label")
    alert:Pick("Bell")
    check(RogueUIDB.features.fake.alert == "bell" and wow.sounds[#wow.sounds].file == 566558, "pick saves and previews")
    local play = findIn(alertRow, function(o) return o.objType == "Button" and o.scripts.OnClick end)
    local played = #wow.sounds
    play.scripts.OnClick(play)
    check(#wow.sounds == played + 1 and wow.sounds[#wow.sounds].file == 566558, "▶ plays the saved preset")
    alert:Pick("No sound")
    check(RogueUIDB.features.fake.alert == false and alert.text == "No sound", "no sound is false")
    play.scripts.OnClick(play)
    check(#wow.sounds == played + 1, "▶ with no sound plays nothing")

    -- enable checkbox
    checkboxFor("Test fake"):Click()
    check(RogueUIDB.features.fake.enabled == false and logs.fake[#logs.fake] == "disable", "unchecking disables the feature")
    checkboxFor("Test later"):Click()
    check(logs.later[1] == "enable", "checking enables a stopped feature")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))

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

scenario("settings_theme_and_lock", function()
    local ns = bootSettings()
    SlashCmdList.ROGUEUI("config")
    local w = RogueUISettingsFrame
    local theme = findIn(w, function(o) return o.objType == "DropdownButton" and o.parent == w end)
    check(table.concat(theme:Choices(), ",") == "blizzard,minimal,tech", "themes from Theme.Names")
    check(theme.text == "blizzard", "current theme shown")
    theme:Pick("tech")
    check(ns.ui.Theme.Current() == "tech" and RogueUIDB.theme == "tech", "theme set")
    local lock = checkboxFor("Lock frames")
    check(lock:GetChecked() == true, "locked by default")
    lock:Click()
    check(ns.ui.anchors.IsLocked() == false, "unchecking unlocks")
    local overlay = h.overlayOf(h.screenFrame("Resources"))
    check(overlay.shown, "unlock shows the overlay")
    -- /rui lock elsewhere, then reopen: the checkbox follows.
    SlashCmdList.ROGUEUI("lock")
    SlashCmdList.ROGUEUI("theme minimal")
    w.CloseButton.scripts.OnClick(w.CloseButton)
    check(not w.shown, "close button hides")
    SlashCmdList.ROGUEUI("")
    check(lock:GetChecked() == true and theme.text == "minimal", "reopen rereads lock and theme")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

-- The animation checkbox is the current theme's: off in one theme, on in the others, and a theme pick rereads it.
scenario("settings_animation_per_theme", function()
    local ns = bootSettings()
    SlashCmdList.ROGUEUI("config")
    local w = RogueUISettingsFrame
    local theme = findIn(w, function(o) return o.objType == "DropdownButton" and o.parent == w end)
    local animate = checkboxFor("Animation")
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
    SlashCmdList.ROGUEUI("")
    local w = RogueUISettingsFrame
    local footer = findIn(w, function(o) return o.objType == "FontString" and o.text and o.text:find("^In combat") end)
    check(w.shown and footer, "opens in combat with the footer note")
    checkboxFor("Test fake"):Click()
    checkboxFor("Glow"):Click()
    controlIn(rowFor("Side"), "DropdownButton"):Pick("Right")
    check(RogueUIDB.features.fake.enabled == false and RogueUIDB.features.fake.side == "RIGHT", "saved at once")
    check(#logs.fake == 1, "the feature hears nothing in combat")
    findIn(w, function(o) return o.objType == "DropdownButton" and o.parent == w end):Pick("tech")
    checkboxFor("Lock frames"):Click()
    check(#wow.errors == 0, "nothing failed in combat: " .. table.concat(wow.errors, "; "))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(footer.text == "", "footer cleared after combat")
    check(logs.fake[2] == "disable", "disable applied after combat: " .. table.concat(logs.fake, ","))
    check(#wow.errors == 0, "nothing failed after combat: " .. table.concat(wow.errors, "; "))
end)

scenario("settings_reopen_no_duplicates", function()
    local ns = bootSettings()
    SlashCmdList.ROGUEUI("")
    local w = RogueUISettingsFrame
    local n = countIn(w, function(o) return o.objType == "CheckButton" end)
    ns.platform.SetEnabled("later", true)
    ns.platform.SetOption("fake", "count", 4)
    w:Hide()
    SlashCmdList.ROGUEUI("")
    check(countIn(w, function(o) return o.objType == "CheckButton" end) == n, "reopening reuses sections")
    check(checkboxFor("Test later"):GetChecked() == true, "a feature enabled elsewhere shows checked")
    check(sliderIn(rowFor("Targets")).Labels[2].text == "4", "slider rereads db")
    -- A section's height covers its rows, and the scroll child covers every section.
    local content = checkboxFor("Test fake").parent.parent
    local total = 0
    for _, s in ipairs(content.children) do total = total + s.height end
    check(content.height == total and content.height > 0, "scroll child as tall as its sections")
    check(#wow.errors == 0, "no errors: " .. table.concat(wow.errors, "; "))
end)

-- The timer list's row height is the list's own, above the features: the slider shows it, sets it, and rereads it.
scenario("settings_timer_list_row_height", function()
    local ns = boot(nil)
    SlashCmdList.ROGUEUI("")
    local w = RogueUISettingsFrame
    check(findIn(w, function(o) return o.objType == "FontString" and o.text == "Timer list" end), "a block for the list")
    local row = rowFor("Row height")
    local height = sliderIn(row)
    local list = ns.ui.TimerList("timers")
    check(height.Slider.min == 16 and height.Slider.max == 44 and height.Slider.step == 2 and height.Labels[2].text == "22",
        "16 to 44 by 2, at 22")
    local block = row.parent
    check(block._points[1][5] == 0 and checkboxFor("Resources").parent._points[1][5] == -block.height,
        "the block on top, the features below it")
    height:SetValue(29)
    check(list:RowHeight() == 30 and RogueUIDB.rowHeights.timers == 30, "a move sets the list's height on the step")
    height:SetValue(30)
    check(height.Labels[2].text == "30" and list:RowHeight() == 30, "the value text follows")
    check(math.abs(list.root.width - 210 * 30 / 22) < 1e-9, "the list takes it")
    list:SetRowHeight(24)
    w:Hide()
    SlashCmdList.ROGUEUI("")
    check(sliderIn(rowFor("Row height")).Labels[2].text == "24", "reopening rereads the list")
    local content = block.parent
    local total = 0
    for _, section in ipairs(content.children) do total = total + section.height end
    check(content.height == total, "the scroll child covers the block and the sections")
    noErrors("setting the row height in the window")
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
