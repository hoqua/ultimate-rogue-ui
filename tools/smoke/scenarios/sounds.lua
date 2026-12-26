-- Scenarios for the sounds to pick: the presets in shared/data/Sounds.lua, and the sounds other addons share through
-- LibSharedMedia-3.0, which Ultimate Rogue UI reads only while another addon has loaded it.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local PLATER = "Interface\\Addons\\Plater\\sounds\\Plater Hit.ogg"
local DBM = "Interface\\AddOns\\DBM-Core\\sounds\\Blizzard\\Alarm.ogg"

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
-- The page of the tab titled title, chosen.
local function choose(title)
    local tab = findIn(UltimateRogueUISettingsFrame, function(o)
        return o.objType == "Button" and o.back and o.label and o.label.text == title
    end)
    tab.scripts.OnClick(tab, "LeftButton")
    for _, page in ipairs(UltimateRogueUISettingsFrame.Inset.children) do
        if page.shown then return page end
    end
end
-- The dropdown in the row captioned text on page.
local function menuIn(page, text)
    local label = findIn(page, function(o) return o.objType == "FontString" and o.text == text end)
    check(label, "caption " .. text)
    local row = label.parent.objType == "CheckButton" and label.parent.parent or label.parent
    return findIn(row, function(o) return o.objType == "DropdownButton" end)
end
local function open()
    SlashCmdList.ULTIMATEROGUEUI("")
    return UltimateRogueUISettingsFrame
end
-- The fall-off sounds the client holds now on unit.
local function auraSounds(unit)
    local list = {}
    for _, s in pairs(wow.auraSounds) do
        if s.sound.unitToken == unit then list[#list + 1] = s end
    end
    return list
end
local function lastSound() return wow.sounds[#wow.sounds] end

-- The presets keep their ids, so saved choices still name them, and each new one can be picked, plays its file and
-- rings when a timer falls off.
scenario("sounds_new_presets_selectable", function()
    local ns = boot(nil)
    local sounds = ns.data.sounds
    check(#sounds == 17, "seventeen presets: " .. #sounds)
    local old = { alarm3 = 567458, raidWarning = 567397, bell = 566558, flagTaken = 569200 }
    local ids = {}
    for i, preset in ipairs(sounds) do
        check(not ids[preset.id] and type(preset.file) == "number" and preset.label ~= "", preset.id .. ": once, a file, a label")
        ids[preset.id] = preset.file
        if i <= 4 then check(old[preset.id] == preset.file, preset.id .. ": an old preset first, as it was") end
    end
    check(ids.mapPing == 567416 and ids.workComplete == 558132 and ids.explosion == 566982, "the new ones by their files")
    open()
    local menu = menuIn(choose("Timers"), "Default sound")
    local choices = menu:Choices()
    check(#choices == #sounds + 1 and choices[1] == "No sound", "No sound and every preset: " .. table.concat(choices, ","))
    for i, preset in ipairs(sounds) do
        check(choices[i + 1] == preset.label, "in the presets' order: " .. tostring(choices[i + 1]))
    end
    menu:Pick("Map ping")
    check(UltimateRogueUIDB.listSounds.timers == "mapPing" and lastSound().file == 567416, "picked, saved and played")
    check(menu.text == "Map ping", "the dropdown shows it")
    for _, s in ipairs(auraSounds("player")) do
        check(s.sound.soundFileID == 567416 and s.sound.soundFileName == nil, "the timers ring it, by FileDataID")
    end
    check(#auraSounds("player") > 0, "the player's timers ring")
    noErrors("picking a new preset")
end)

-- With LibSharedMedia-3.0 loaded by another addon, its sounds follow the presets in the menu, in a submenu per addon
-- under a title, read when the menu opens, so one registered after Ultimate Rogue UI loaded shows up. The library's "None" is
-- left out. The menu and every submenu scroll past a height. A pick saves the shared sound and plays its file.
scenario("sounds_shared_media_listed", function()
    local ns = boot(nil)
    open()
    local menu = menuIn(choose("Timers"), "Default sound")
    check(#menu:Choices() == #ns.data.sounds + 1, "no library: the presets only")
    local lsm = wow.sharedMedia()
    lsm:Register("sound", "Plater Hit", PLATER)
    lsm:Register("sound", "DBM Alarm", DBM)
    lsm:Register("sound", "Gong", 566558)
    local choices = menu:Choices()
    local presets = #ns.data.sounds + 1
    check(#choices == presets + 3, "three shared sounds after the presets: " .. table.concat(choices, ","))
    check(choices[presets + 1] == "DBM-Core > DBM Alarm" and choices[presets + 2] == "Game > Gong"
        and choices[presets + 3] == "Plater > Plater Hit", "by addon, from the folder in the path: "
        .. table.concat(choices, ",", presets + 1))
    local root = menu.root
    local kinds = {}
    for _, e in ipairs(root.entries) do kinds[#kinds + 1] = e.kind end
    check(table.concat(kinds, ","):find("radio,divider,title,button,button,button$"), "the presets, a divider, a title"
        .. " and a submenu per addon: " .. table.concat(kinds, ","))
    local title = root.entries[presets + 2]
    check(title.text == "From other addons", "the title: " .. tostring(title.text))
    check(root.scrollExtent and root.scrollExtent <= 400 and root.entries[#root.entries].scrollExtent == root.scrollExtent,
        "the menu and the submenus scroll past " .. tostring(root.scrollExtent))
    local played = #wow.sounds
    menu:Pick("Plater > Plater Hit")
    check(UltimateRogueUIDB.listSounds.timers == "lsm:Plater Hit" and menu.text == "Plater Hit", "picked and saved by name")
    check(#wow.sounds == played + 1 and lastSound().file == PLATER and lastSound().channel == "Master", "played by path")
    check(ns.platform.Sound.Label("lsm:Plater Hit") == "Plater Hit", "named by its name")
    -- Sap's own sound: the same choices after "Default" and "No sound".
    local sap = menuIn(choose("Timers"), "Sap")
    local sapChoices = sap:Choices()
    check(sapChoices[1] == "Default" and sapChoices[2] == "No sound" and #sapChoices == presets + 4,
        "a timer's own sound lists them too")
    sap:Pick("Default")
    check(lastSound().file == PLATER, "Default plays the list's shared sound")
    noErrors("listing shared sounds")
end)

-- The client takes a FileDataID as soundFileID and a path as soundFileName: a shared sound by path registers by name,
-- one by FileDataID by ID, looked up when the sound registers.
scenario("sounds_shared_registered_by_file_name", function()
    local ns = boot(nil)
    local lsm = wow.sharedMedia()
    lsm:Register("sound", "Plater Hit", PLATER)
    lsm:Register("sound", "Gong", 566558)
    local list = ns.ui.TimerList("timers")
    list:SetSound("lsm:Plater Hit")
    local player = auraSounds("player")
    check(#player > 0, "the player's timers ring")
    for _, s in ipairs(player) do
        check(s.sound.soundFileName == PLATER and s.sound.soundFileID == nil, "registered by soundFileName")
    end
    ns.platform.SetOption("trackers", "ruptureSound", "lsm:Gong")
    local rupture = 0
    for _, s in ipairs(auraSounds("target")) do
        if s.sound.soundFileID == 566558 then rupture = rupture + 1 end
    end
    check(rupture == #ns.data.spells.rupture, "a shared FileDataID registers by soundFileID: " .. rupture)
    -- In combat the registration waits, and looks the sound up when it runs.
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    list:SetSound("lsm:Late")
    lsm:Register("sound", "Late", DBM)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    for _, s in ipairs(auraSounds("player")) do
        check(s.sound.soundFileName == DBM, "registered after combat with the sound shared meanwhile")
    end
    noErrors("registering shared sounds")
end)

-- A shared sound saved while its addon is gone plays nothing and registers nothing, as an unknown preset; so does a
-- name the library does not hold, though the library plays its own default for it.
scenario("sounds_shared_missing_plays_nothing", function()
    local ns = boot(nil)
    local Sound, list = ns.platform.Sound, ns.ui.TimerList("timers")
    list:SetSound("lsm:Plater Hit")
    check(#auraSounds("player") == 0, "no library: no timer registers a sound")
    local played = #wow.sounds
    Sound.Play("lsm:Plater Hit")
    check(#wow.sounds == played and Sound.Label("lsm:Plater Hit") == nil, "and nothing plays, with no name")
    open()
    local menu = menuIn(choose("Timers"), "Default sound")
    check(menu.text == "-", "the dropdown shows no choice")
    local lsm = wow.sharedMedia()
    Sound.Play("lsm:Plater Hit")
    check(#wow.sounds == played, "the library loaded, the sound still not shared: nothing")
    ns.platform.SetOption("trackers", "ruptureSound", "lsm:Plater Hit")
    for _, s in ipairs(auraSounds("target")) do
        check(s.sound.soundFileName == nil, "Rupture registers no sound the library does not hold")
    end
    lsm:Register("sound", "Plater Hit", PLATER)
    Sound.Play("lsm:Plater Hit")
    check(#wow.sounds == played + 1 and lastSound().file == PLATER, "shared now: it plays")
    noErrors("missing shared sounds")
end)
