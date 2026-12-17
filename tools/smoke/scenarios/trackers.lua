-- Scenarios for features/trackers, features/sap and features/dr.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot

-- Helpers ----------------------------------------------------------------------------------------------------
local function containers()
    local list = {}
    for _, f in ipairs(wow.all()) do if f.objType == "AuraContainer" then list[#list + 1] = f end end
    return list
end
-- The AuraIcon widget whose slot admits spellID, on unit if given.
local function iconFor(spellID, unit)
    for _, c in ipairs(containers()) do
        local slot = c.slots.RogueUI
        local ids = slot and slot.candidate and slot.candidate.includeSpellIDs
        if ids and ids[spellID] and (not unit or c.unit == unit) then return c.parent end
    end
end
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
-- The fall-off sounds the client holds now, on unit if given.
local function auraSounds(unit)
    local list = {}
    for _, s in pairs(wow.auraSounds) do
        if not unit or s.sound.unitToken == unit then list[#list + 1] = s end
    end
    return list
end
-- The shared timer list and its rows by key.
local function timers(ns) return ns.ui.TimerList("timers") end
local function rowOf(ns, key) return timers(ns).byKey[key] end
local function enabledRows(ns)
    local keys = {}
    for _, row in ipairs(timers(ns).rows) do if row.enabled then keys[#keys + 1] = row.key end end
    return table.concat(keys, ",")
end
-- Death Mark's frame on the screen, its AuraIcon and the icon's slot.
local function deathMark()
    local frame = h.screenFrame("Death Mark")
    local icon = iconFor(1316709, "target")
    return frame, icon
end

-- Trackers ---------------------------------------------------------------------------------------------------
local AURA_ROWS = "sliceAndDice,rupture,garrote,exposeArmor,adrenalineRush,bladeFlurry"
-- The rank each row must admit, among the others, on its unit and filter.
local ROWS = {
    sliceAndDice = { "player", "HELPFUL|PLAYER", 6774 },
    rupture = { "target", "HARMFUL|PLAYER", 11275 },
    garrote = { "target", "HARMFUL|PLAYER", 11290 },
    exposeArmor = { "target", "HARMFUL|PLAYER", 11198 },
    adrenalineRush = { "player", "HELPFUL|PLAYER", 13750 },
    bladeFlurry = { "player", "HELPFUL|PLAYER", 13877 },
}

scenario("trackers_build", function()
    local ns = boot(nil)
    local d = ns.data
    local list = timers(ns)
    local keys = {}
    for _, row in ipairs(list.rows) do keys[#keys + 1] = row.key end
    check(table.concat(keys, ",") == AURA_ROWS .. ",sap1,sap2", "Slice and Dice, the debuffs, the cooldowns, then Sap: "
        .. table.concat(keys, ","))
    for key, want in pairs(ROWS) do
        local row = list.byKey[key]
        local slot = row.container.slots[key]
        check(row.rowKind == "aura" and row.container.unit == want[1] and slot.filter == want[2], key .. " on its unit")
        check(slot.candidate.includeSpellIDs[want[3]] and row.kind == key, key .. ": every rank, its own color")
        check(row.enabled and slot.enabled and row.frame.parent == row.container, key .. " enabled, in its slot")
    end
    check(#list.containers.player.buttons == 3 and #list.containers.target.buttons == 3,
        "one container per unit, one button per row")
    local frame, icon = deathMark()
    check(frame and icon and icon.parent == frame.content and icon.size == "big", "Death Mark: one big icon in a frame of its own")
    check(icon.container.slots.RogueUI.filter == "HARMFUL|PLAYER" and not list.byKey.deathMark, "on the target, not in the list")
    for _, s in ipairs(auraSounds("player")) do check(s.sound.soundFileID == 567458, "buffs ring alarm3") end
    check(#auraSounds("player") == #d.spells.sliceAndDice + #d.spells.adrenalineRush + #d.spells.bladeFlurry,
        "one sound per player buff rank, got " .. #auraSounds("player"))
    check(#auraSounds("target") == #d.spells.garrote + #d.spells.rupture and #auraSounds() == 4 + #auraSounds("target"),
        "one sound per Garrote and Rupture rank on the target, and nowhere else, got " .. #auraSounds("target"))
    noErrors("building trackers")
end)

scenario("trackers_settings", function()
    local ns = boot(nil)
    local p = ns.platform
    local list = timers(ns)
    local root = list.root
    check(root.height == 8 * 24 and root.shown, "the list as tall as its eight rows")
    p.SetOption("trackers", "rupture", false)
    check(not rowOf(ns, "rupture").enabled and not list.containers.target.slots.rupture.enabled, "Rupture's slot off")
    check(root.height == 7 * 24, "the list one row shorter")
    p.SetOption("trackers", "sliceAndDice", false)
    check(#auraSounds("player") == 2, "SnD sound gone with its row, got " .. #auraSounds("player"))
    p.SetOption("trackers", "sound", "bell")
    for _, s in ipairs(auraSounds("player")) do check(s.sound.soundFileID == 566558, "new preset") end
    check(#auraSounds("player") == 2, "sounds replaced, not added")
    p.SetOption("trackers", "sound", false)
    check(#auraSounds("player") == 0, "no sound")
    local frame = deathMark()
    p.SetOption("trackers", "deathMarkSize", 84)
    check(lastCall(frame.content, "SetScale")[2] == 1.5 and frame.width == 84 and frame.height == 84, "Death Mark scaled")
    check(frame._points[1][5] == -70, "scaling keeps the saved point")
    p.SetOption("trackers", "deathMark", false)
    check(not frame.shown and root.height == 6 * 24, "Death Mark hidden, the list untouched")
    p.SetOption("trackers", "rupture", true)
    p.SetOption("trackers", "sliceAndDice", true)
    check(enabledRows(ns) == AURA_ROWS .. ",sap1,sap2", "back in their places: " .. enabledRows(ns))
    check(#list.rows == 8 and #containers() == 7, "nothing built twice")
    noErrors("changing settings")
end)

scenario("trackers_lifecycle_and_combat", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { rupture = false } } })
    local p = ns.platform
    local list = timers(ns)
    check(enabledRows(ns) == "sliceAndDice,garrote,exposeArmor,adrenalineRush,bladeFlurry,sap1,sap2",
        "a hidden entry keeps its row out: " .. enabledRows(ns))
    check(not list.containers.target.slots.rupture.enabled, "its slot built disabled")
    local frame = deathMark()
    p.SetEnabled("trackers", false)
    check(enabledRows(ns) == "sap1,sap2" and list.root.shown and not frame.shown and #auraSounds() == 0,
        "disabled: rows out, Death Mark hidden, silent; Sap keeps the list")
    p.SetEnabled("sap", false)
    check(not list.root.shown, "nothing left: the list hides")
    p.SetEnabled("sap", true)
    p.SetEnabled("trackers", false)
    p.SetEnabled("trackers", true)
    check(enabledRows(ns) == "sliceAndDice,garrote,exposeArmor,adrenalineRush,bladeFlurry,sap1,sap2" and frame.shown
        and #auraSounds("player") == 4, "re-enabled: same rows, sounds back")
    wow.combat = true
    p.SetOption("trackers", "rupture", true)
    p.SetOption("trackers", "deathMarkSize", 40)
    ns.ui.Theme.Set("minimal")
    p.SetEnabled("trackers", false)
    check(frame.shown and list.containers.target.slots.garrote.enabled, "nothing changes in combat")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after combat")
    check(not frame.shown and #auraSounds() == 0 and enabledRows(ns) == "sap1,sap2", "the last wish wins: disabled")
    for key in pairs(ROWS) do check(not list.containers[ROWS[key][1]].slots[key].enabled, key .. " slot off") end
    p.SetEnabled("trackers", true)
    check(enabledRows(ns) == AURA_ROWS .. ",sap1,sap2" and list.containers.target.slots.rupture.enabled,
        "the rupture wished in combat is on")
    check(lastCall(frame.content, "SetScale")[2] == 40 / 56, "size set in combat applied")
    check(ns.ui.Theme.Applied(rowOf(ns, "rupture").frame) == "minimal", "rows in the theme set in combat")
end)

-- Enabled inside a key: the rows wait for the key to end to be built, Death Mark too; Sap's rows show at once.
scenario("trackers_enabled_in_key", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { enabled = false } } })
    local list = timers(ns)
    check(list.byKey.sap1 and not list.byKey.rupture and not iconFor(1316709), "trackers off: only Sap's rows")
    wow.restrict("ChallengeMode", true)
    ns.platform.SetEnabled("trackers", true)
    noErrors("enabling trackers inside a key")
    check(list.byKey.rupture and next(list.containers.target.slots) == nil and next(list.containers.player.slots) == nil,
        "the rows are in the list, their slots wait")
    check(list.byKey.sap1.foot._points[1][2] == list.root, "Sap's rows still hang from the top of the list")
    local _, icon = deathMark()
    check(icon == nil, "Death Mark's slot waits")
    wow.restrict("ChallengeMode", false)
    wow.advance(0.05)
    noErrors("after the key")
    check(#list.containers.target.buttons == 3 and #list.containers.player.buttons == 3, "key over: the slots are built")
    check(list.byKey.sap1.foot._points[1][2] == list.byKey.bladeFlurry.frame, "Sap hangs below Blade Flurry now")
    _, icon = deathMark()
    check(icon and #icon.buttons == 1, "and Death Mark's")
    local crop = lastCall(list.byKey.rupture.frame.icon, "SetTexCoord")
    check(crop and crop[2] == 0.1 and lastCall(icon.buttons[1].icon, "SetTexCoord")[2] == 0.1, "in the tech look")
end)

-- Fall-off sounds on the target ----------------------------------------------------------------------------------
local ALARM, RAID_WARNING, BELL, FLAG = 567458, 567397, 566558, 569200
-- Whether every (unit, spell) holds at most one sound; the first one held twice otherwise.
local function once()
    local seen = {}
    for _, s in pairs(wow.auraSounds) do
        local key = s.sound.unitToken .. ":" .. s.sound.spellID
        if seen[key] then return false, key end
        seen[key] = true
    end
    return true
end
-- The spell IDs with a sound on unit, as a set, and whether they all ring file.
local function soundSpells(unit, file)
    local set, same = {}, true
    for _, s in ipairs(auraSounds(unit)) do
        set[s.sound.spellID] = true
        same = same and s.sound.soundFileID == file
    end
    return set, same
end
local function exactly(set, ...)
    local want = {}
    for i = 1, select("#", ...) do for _, id in ipairs((select(i, ...))) do want[id] = true end end
    for id in pairs(want) do if not set[id] then return false end end
    for id in pairs(set) do if not want[id] then return false end end
    return true
end
-- Counts AddAuraSound calls by unit, so a scenario sees a sound registered again, not only how many are held.
local function countAdds()
    local adds, add = { player = 0, target = 0 }, C_UnitAuras.AddAuraSound
    C_UnitAuras.AddAuraSound = function(trigger, sound)
        adds[sound.unitToken] = (adds[sound.unitToken] or 0) + 1
        return add(trigger, sound)
    end
    return adds
end

scenario("trackers_target_sounds", function()
    local ns = boot(nil)
    local d = ns.data
    local target, same = soundSpells("target", RAID_WARNING)
    check(exactly(target, d.spells.garrote, d.spells.rupture), "every Garrote and Rupture rank rings on the target, nothing else")
    check(same, "the target sound rings its own preset, raidWarning by default")
    for _, s in ipairs(auraSounds("target")) do
        check(s.trigger == 2 and s.sound.outputChannel == "Master", "Removed, on Master")
    end
    local player, buffSame = soundSpells("player", ALARM)
    check(exactly(player, d.spells.sliceAndDice, d.spells.adrenalineRush, d.spells.bladeFlurry) and buffSame,
        "the buff sound is as before")
    check(once(), "one sound per unit and spell")
    local registered = ns.platform.Sound.Registered()
    local onTarget = 0
    for _, r in ipairs(registered) do
        if r.unit == "target" then
            onTarget = onTarget + 1
            check(r.preset == "raidWarning" and wow.auraSounds[r.soundID], "Registered names the live client ID")
        end
    end
    check(#registered == #auraSounds() and onTarget == #auraSounds("target"), "Sound.Registered lists what the client holds")
    SlashCmdList.ROGUEUI("probe")
    local row
    for _, line in ipairs(RogueUIDB.probe.rest) do row = row or line:match("^aura sounds on target: (.*)$") end
    check(row and row:find("^12 taken, 0 refused: ") and row:find(" 703 ", 1, true), "/rui probe reports them: " .. tostring(row))
    local said = false
    for _, line in ipairs(wow.printed) do said = said or line:find("aura sounds on target: 12 taken", 1, true) ~= nil end
    check(said, "and says so in chat")
    noErrors("target sounds")
end)

scenario("trackers_target_sound_none", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { trackers = { targetSound = false } } })
    local p, d = ns.platform, ns.data
    check(#auraSounds("target") == 0 and #auraSounds("player") == 4, "none on the target from the start, buffs ring")
    p.SetOption("trackers", "targetSound", "bell")
    local target, same = soundSpells("target", BELL)
    check(exactly(target, d.spells.garrote, d.spells.rupture) and same, "chosen later: the target rings bell")
    p.SetOption("trackers", "targetSound", false)
    check(#auraSounds("target") == 0, "none again: every target sound removed")
    check(#auraSounds("player") == 4 and select(2, soundSpells("player", ALARM)), "the buff sound stays")
    p.SetOption("trackers", "sound", false)
    p.SetOption("trackers", "targetSound", "flagTaken")
    check(#auraSounds("player") == 0 and #auraSounds("target") == 12, "the two options are independent")
    noErrors("target sound off")
end)

scenario("trackers_sound_toggles_no_duplicates", function()
    local adds = countAdds()
    local ns = boot(nil)
    local p = ns.platform
    check(adds.player == 4 and adds.target == 12 and once(), "registered once at login")
    p.SetOption("trackers", "sound", "bell")
    check(adds.player == 8 and adds.target == 12, "the buff preset re-registers the buffs only")
    p.SetOption("trackers", "targetSound", "flagTaken")
    check(adds.player == 8 and adds.target == 24, "the target preset re-registers the bleeds only")
    p.SetOption("trackers", "deathMarkSize", 40)
    p.SetOption("trackers", "exposeArmor", false)
    check(adds.player == 8 and adds.target == 24, "other options register nothing")
    p.SetOption("trackers", "garrote", false)
    check(#auraSounds("target") == 6 and adds.target == 24, "Garrote hidden: its sounds go, Rupture's stay")
    p.SetOption("trackers", "garrote", true)
    check(#auraSounds("target") == 12 and adds.target == 30 and once(), "Garrote back: registered once")
    p.SetEnabled("trackers", false)
    p.SetEnabled("trackers", false)
    check(#auraSounds() == 0, "disabled: none")
    p.SetEnabled("trackers", true)
    p.SetEnabled("trackers", true)
    check(#auraSounds("player") == 4 and #auraSounds("target") == 12 and once(), "enabled twice: each sound once")
    -- Every toggle of a fight waits for its end, and the end brings the last wish, once.
    wow.combat = true
    for _ = 1, 3 do
        p.SetOption("trackers", "targetSound", "bell")
        p.SetOption("trackers", "targetSound", false)
        p.SetEnabled("trackers", false)
        p.SetEnabled("trackers", true)
        p.SetOption("trackers", "rupture", false)
        p.SetOption("trackers", "rupture", true)
    end
    p.SetOption("trackers", "targetSound", "alarm3")
    p.SetOption("trackers", "sound", "raidWarning")
    check(select(2, soundSpells("target", FLAG)) and #auraSounds("target") == 12, "nothing changes in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("toggling in combat")
    check(once(), "after combat: each sound once")
    check(#auraSounds("target") == 12 and select(2, soundSpells("target", ALARM)), "the target rings the last preset")
    check(#auraSounds("player") == 4 and select(2, soundSpells("player", RAID_WARNING)), "the buffs ring theirs")
    check(#ns.platform.Sound.Registered() == #auraSounds(), "Sound.Registered agrees with the client")
end)

scenario("trackers_sound_retries", function()
    wow.echoErrors = false
    local adds = countAdds()
    local ns = boot(nil)
    local p = ns.platform
    local mark = h.screenFrame("Death Mark")
    -- OnDisable fails after the sounds went: the registry retries it, and nothing rings meanwhile.
    mark.Hide = function() error("stub: hide refused") end
    p.SetEnabled("trackers", false)
    check(#wow.errors == 1 and #auraSounds() == 0, "OnDisable failed, the sounds are gone already")
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#auraSounds() == 0 and adds.target == 12, "the retried OnDisable registers nothing")
    mark.Hide = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    -- OnEnable fails in layout, twice: no sound stays behind, and the start that succeeds registers each sound once.
    mark.SetSize = function() error("stub: size refused") end
    wow.errors = {}
    p.SetEnabled("trackers", true)
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#wow.errors == 2 and #auraSounds() == 0, "two failed starts leave no sound: " .. table.concat(wow.errors, "; "))
    mark.SetSize = nil
    wow.errors = {}
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after the retry")
    check(#auraSounds("player") == 4 and #auraSounds("target") == 12 and once(), "the start that worked: each sound once")
    check(adds.player == 8 and adds.target == 24, "registered once at login and once after the retries")
end)

-- Sap ----------------------------------------------------------------------------------------------------------
-- Sap's two rows of the timer list.
local function sapRows(ns) return { rowOf(ns, "sap1"), rowOf(ns, "sap2") } end
local function textOf(row) return tostring(row.name.text) .. " " .. tostring(row.time.text) end
local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end

scenario("sap_slots", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    check(rows[1] and rows[2] and rows[1].rowKind == "Lua" and rows[1].kind == "sap", "two Lua rows in the list")
    check(rows[1].order == 41 and rows[2].order == 42 and rows[1].icon.texture == 100000 + 6770, "after the trackers, Sap's icon")
    check(not rows[1].shown and not rows[2].shown, "empty at start")
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [11297] = true, [2070] = true, [6770] = true } }
    cast(11297)
    check(rows[1].shown and textOf(rows[1]) == "Стражник 45", "slot 1: " .. textOf(rows[1]))
    local bar = rows[1].bar
    check(bar.min == 0 and bar.max == 45 and bar.value == 45, "bar full")
    wow.advance(10)
    check(textOf(rows[1]) == "Стражник 35" and math.abs(bar.value - 35) < 0.06, "counts down: " .. textOf(rows[1]))
    wow.units.target = { guid = "Creature-2", name = "Маг", auras = { [2070] = true, [6770] = true } }
    cast(2070)
    check(rows[2].shown and textOf(rows[2]) == "Маг 35", "slot 2 for a second GUID")
    wow.advance(5)
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [11297] = true } }
    cast(11297)
    check(textOf(rows[1]) == "Стражник 45" and textOf(rows[2]) == "Маг 30", "re-Sap refreshes its own slot")
    wow.units.target = { guid = "Creature-3", name = "Жрец", auras = { [6770] = true } }
    cast(6770)
    check(textOf(rows[1]) == "Стражник 45" and textOf(rows[2]) == "Жрец 25",
        "a third Sap takes the oldest slot: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    wow.advance(1)
    cast(6770)
    check(textOf(rows[1]) == "Стражник 44" and textOf(rows[2]) == "Жрец 25",
        "re-Sap on the newer slot refreshes it, not the oldest: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    cast(1752)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "target", "Cast-x", 11297)
    check(textOf(rows[2]) == "Жрец 25", "other spells and other units ignored")
    check(#wow.sounds == 0, "no sound for refresh or replace")
    noErrors("with two Saps")
end)

scenario("sap_expiry", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [6770] = true } }
    cast(6770)
    wow.advance(20.5)
    check(textOf(rows[1]) == "Стражник 4.5", "tenths under 5 s: " .. textOf(rows[1]))
    check(#wow.sounds == 0, "silent while it lasts")
    wow.advance(5)
    check(not rows[1].shown, "slot gone at 25 s")
    check(#wow.sounds == 1 and wow.sounds[1].file == 567458, "expiry sound played once")
    check(wow.liveTimers("sap") == 0, "ticker stops with no slots")
    noErrors("on expiry")
end)

scenario("sap_breaks_early", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    wow.units.target = { guid = "Creature-1", name = "Стражник" }
    cast(11297)
    wow.advance(0.5)
    check(rows[1].shown, "a fresh slot waits for the aura to land")
    wow.units.target.auras = { [11297] = true }
    wow.advance(2)
    check(rows[1].shown and #wow.sounds == 0, "Sap on the target: kept")
    wow.units.nameplate3 = wow.units.target
    wow.plates.nameplate3 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    wow.units.target = { guid = "Creature-9", name = "Другой" }
    wow.advance(1)
    check(rows[1].shown, "kept while its nameplate shows the aura")
    wow.units.nameplate3.auras = {}
    wow.advance(0.2)
    check(not rows[1].shown and #wow.sounds == 1, "broke early: slot gone, sound played")
    check(wow.liveTimers("sap") == 0, "ticker stopped")

    wow.units.target = { guid = "Creature-2", name = "Маг" }
    wow.combat = true
    local reads = wow.auraReads
    cast(11297)
    wow.advance(3)
    check(rows[1].shown and wow.auraReads == reads, "in combat: no aura read, slot kept")
    check(textOf(rows[1]) == "Маг 42", "the timer runs in combat: " .. textOf(rows[1]))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.advance(0.1)
    check(not rows[1].shown and #wow.sounds == 2, "out of combat the missing aura drops it")

    wow.units.target = { guid = "Creature-4", name = "Жрец" }
    cast(6770)
    wow.units.target = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    wow.advance(10)
    check(rows[1].shown and textOf(rows[1]) == "Жрец 15", "out of sight: the timer decides")
    noErrors("checking auras")
end)

scenario("sap_secret", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    wow.units.target = { guid = wow.secret("guid"), name = "Х" }
    cast(11297)
    check(not rows[1].shown, "secret GUID: no slot")
    check(wow.printed[#wow.printed]:find("Sap: клиент скрыл GUID цели", 1, true), "told why in chat")
    local printed = #wow.printed
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    check(#wow.printed == printed and not rows[1].shown, "secret spell ID: silent")
    wow.units.target = { guid = "Creature-1", name = wow.secret("name"), auras = { [11297] = true } }
    cast(11297)
    check(textOf(rows[1]) == "цель 45", "secret name: generic name")
    wow.units.nameplate1 = { guid = wow.secret("plate guid") }
    wow.plates.nameplate1 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.advance(2)
    check(rows[1].shown, "a plate with a secret GUID is skipped")
    wow.units.target = nil
    cast(11297)
    check(not rows[2].shown, "no target: no slot")
    noErrors("with secret values")
end)

scenario("sap_settings_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    local rows = sapRows(ns)
    p.SetOption("sap", "sound", "bell")
    wow.units.target = { guid = "Creature-1", name = "А", auras = { [6770] = true } }
    cast(6770)
    p.SetEnabled("sap", false)
    check(not rows[1].enabled and not rows[1].shown and wow.liveTimers("sap") == 0, "disabled: out of the list, ticker stopped")
    check(timers(ns).root.height == 6 * 24, "the list keeps the trackers' rows")
    cast(6770)
    check(not rows[1].shown and wow.liveTimers("sap") == 0, "no slot while disabled")
    p.SetEnabled("sap", true)
    check(rows[1].enabled and not rows[1].shown, "re-enabled: empty")
    cast(6770)
    check(rows[1].shown, "shown on the next cast")
    wow.advance(26)
    check(wow.sounds[#wow.sounds].file == 566558, "the chosen sound on expiry")
    check(rowOf(ns, "sap1") == rows[1] and #timers(ns).rows == 8, "rows built once")
    noErrors("in the lifecycle")
end)

-- Settings saved before the timer list: Sap's own frame and its target icon are gone.
scenario("sap_old_settings_ignored", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = false, features = { sap = {
        targetIcon = true, layout = { point = { "CENTER", "UIParent", "CENTER", -220, 40 } } } } })
    check(not iconFor(11297, "target") and not h.screenFrame("Sap"), "no target icon, no frame of its own")
    check(rowOf(ns, "sap1").enabled and h.screenFrame("Таймеры") == timers(ns).root, "its rows in the timer list")
    for _, option in ipairs(ns.platform.Features()) do
        if option.id == "sap" then
            check(#option.options == 1 and option.options[1].key == "sound", "one option left: the sound")
        end
    end
    noErrors("with old settings")
end)

scenario("sap_enabled_in_pvp_match", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { sap = { enabled = false } } })
    check(not rowOf(ns, "sap1"), "nothing built while off")
    wow.restrict("PvPMatch", true)
    ns.platform.SetEnabled("sap", true)
    noErrors("enabling Sap in a PvP match")
    local rows = sapRows(ns)
    check(rows[1] and rows[2] and rows[1].enabled, "rows built at once")
    local foot = rows[1].foot._points[1]
    check(foot[2] == timers(ns).root and foot[3] == "BOTTOMLEFT", "Blade Flurry's button is locked: below the list for now")
    wow.units.target = { guid = "Player-1-00000001", name = "Враг", player = true }
    cast(6770)
    check(rows[1].shown and textOf(rows[1]) == "Враг 25", "the timer runs in the match")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    foot = rows[1].foot._points[1]
    check(foot[2] == rowOf(ns, "bladeFlurry").frame and foot[3] == "BOTTOMLEFT", "match over: under Blade Flurry")
    check(rows[2].foot._points[1][2] == rows[1], "the second row under the first")
end)

-- DR -----------------------------------------------------------------------------------------------------------
-- The DR cell whose category icon is spellID's; C_Spell.GetSpellTexture in the stub returns 100000 + id.
local function cellFor(spellID)
    for _, f in ipairs(wow.all()) do
        local icon = rawget(f, "icon")
        if type(icon) == "table" and rawget(f, "label") and rawget(icon, "alphaFrom") and icon.icon.texture == 100000 + spellID then
            return f
        end
    end
end
local function said(cell) return cell.label.text.text, cell.label.tone end
local function retarget(unit)
    wow.units.target = unit
    wow.fire("PLAYER_TARGET_CHANGED")
end

scenario("dr_levels", function()
    boot(nil)
    local stun, kidney = cellFor(1833), cellFor(408)
    check(stun and kidney and cellFor(6770) and cellFor(2094), "a cell per category")
    local row = stun.parent
    check(row.parent == UIParent and row._points[1][1] == "TOPLEFT" and row.shown, "row on the screen near the target frame")
    check(not stun.shown and not kidney.shown and wow.liveTimers("dr") == 0, "nothing and no ticker before a cast")
    retarget({ guid = "Player-1-00000001", name = "Враг", player = true })
    cast(1833)
    local text, tone = said(stun)
    check(stun.shown and text == "50%" and tone == "good", "one Cheap Shot: next is 50%")
    check(stun.icon.alphaFrom[1] == true and stun._points[1][4] == 0, "icon shown, first cell at the left")
    wow.advance(5)
    cast(1833)
    text, tone = said(stun)
    check(text == "25%" and tone == "warn", "two: 25%")
    wow.advance(5)
    cast(1833)
    text, tone = said(stun)
    check(text == "иммун" and tone == "bad", "three: immune")
    wow.advance(5)
    cast(1833)
    cast(8643)
    check(said(stun) == "иммун", "a cast on an immune target changes nothing")
    check(kidney.shown and said(kidney) == "50%" and kidney._points[1][4] == 26, "Kidney Shot apart from Cheap Shot, packed")
    wow.advance(16.9)
    check(stun.shown, "the window holds until 4 s + 18 s after the third Cheap Shot")
    wow.advance(0.6)
    check(not stun.shown and kidney.shown and kidney._points[1][4] == 0, "stun reset; Kidney Shot moves left")
    wow.advance(7)
    check(not kidney.shown and wow.liveTimers("dr") == 0, "Kidney Shot reset 6 s + 18 s after its cast; ticker stops")
    noErrors("counting levels")
end)

scenario("dr_npcs_and_targets", function()
    local ns = boot(nil)
    local incap, blind = cellFor(6770), cellFor(2094)
    retarget({ guid = "Creature-0-1-2-3-4-5", name = "Волк" })
    cast(1776)
    check(not incap.shown and wow.liveTimers("dr") == 0, "mobs are not counted by default")
    ns.platform.SetOption("dr", "npcs", true)
    cast(1776)
    check(incap.shown and said(incap) == "50%", "counted on mobs when asked")
    retarget({ guid = "Player-1-00000002", name = "Другой", player = true })
    check(not incap.shown, "another target, its own state")
    cast(2094)
    check(blind.shown and said(blind) == "50%", "Blind on the player")
    retarget({ guid = "Creature-0-1-2-3-4-5", name = "Волк" })
    check(incap.shown and not blind.shown, "back to the mob: its state")
    cast(6770)
    check(said(incap) == "25%", "Sap after Gouge: one category")
    ns.platform.SetOption("dr", "npcs", false)
    check(not incap.shown, "mobs hidden again")
    retarget(nil)
    check(not blind.shown and not incap.shown, "no target, nothing shown")
    noErrors("switching targets")
end)

scenario("dr_secret", function()
    local ns = boot(nil)
    local stun, kidney = cellFor(1833), cellFor(408)
    retarget({ guid = wow.secret("guid"), name = "Враг", realm = "Forever", player = true })
    cast(1833)
    check(stun.shown, "a player with a secret GUID is keyed by name")
    retarget({ guid = wow.secret("guid 2"), name = "Другой", player = true })
    check(not stun.shown, "another name, another state")
    retarget({ guid = wow.secret("guid 3"), name = "Враг", realm = "Forever", player = true })
    check(stun.shown, "the same name finds its state")
    retarget({ guid = wow.secret("guid 4"), name = wow.secret("name"), player = true })
    cast(408)
    check(not kidney.shown, "nothing readable: not counted")
    retarget({ guid = "Player-1-00000003", player = wow.secret("isPlayer") })
    cast(408)
    check(not kidney.shown, "a secret player flag: not counted")
    ns.platform.SetOption("dr", "npcs", true)
    retarget({ guid = wow.secret("guid 5"), name = "Волк" })
    cast(1776)
    check(not cellFor(6770).shown, "a mob's name is not unique: never a key")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    noErrors("with secret values")
end)

scenario("dr_nameplate", function()
    local ns = boot(nil)
    local p = ns.platform
    local stun = cellFor(1833)
    local row = stun.parent
    retarget({ guid = "Player-1-00000001", name = "Враг", player = true })
    cast(1833)
    p.SetOption("dr", "anchor", "nameplate")
    check(not row.shown, "target without a plate: hidden")
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.target = "nameplate2"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    local bar = wow.plates.nameplate2.UnitFrame.healthBar
    check(row.shown and row.parent == wow.plates.nameplate2 and row._points[1][1] == "LEFT" and row._points[1][2] == bar,
        "on the target's plate, right of its health bar")
    check(stun.shown, "with the target's state")
    wow.combat = true
    wow.target = nil
    retarget({ guid = "Player-1-00000002", name = "Другой", player = true })
    check(not row.shown, "a new target without a plate: hidden, in combat too")
    wow.plates.nameplate5 = wow.blizzardPlate()
    wow.target = "nameplate5"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
    check(row.shown and row.parent == wow.plates.nameplate5 and not stun.shown, "follows the new plate, no state there")
    cast(1833)
    check(stun.shown and said(stun) == "50%", "counts in combat")
    noErrors("on a plate in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    p.SetOption("dr", "anchor", "screen")
    check(row.parent == UIParent and row.shown and row._points[1][1] == "TOPLEFT", "back on the screen")
    ns.ui.anchors.SetLocked(false)
    local overlay
    for _, child in ipairs(row.children) do if child.title then overlay = child end end
    check(overlay and overlay.shown and overlay.title.text == "Диминишинг", "unlocked: titled overlay on the screen row")
    noErrors("moving between anchors")
end)

scenario("dr_lifecycle", function()
    local ns = boot(nil)
    local p = ns.platform
    local stun = cellFor(1833)
    local row = stun.parent
    retarget({ guid = "Player-1-00000001", name = "Враг", player = true })
    cast(1833)
    p.SetEnabled("dr", false)
    check(not row.shown and wow.liveTimers("dr") == 0, "disabled: hidden, ticker stopped")
    cast(1833)
    p.SetEnabled("dr", true)
    check(row.shown and not stun.shown, "re-enabled with a clean slate")
    cast(1833)
    check(stun.shown and said(stun) == "50%", "counts again")
    wow.combat = true
    p.SetEnabled("dr", false)
    check(row.shown, "disabling waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not row.shown and wow.liveTimers("dr") == 0, "disabled after combat")
    local indicators = 0
    for _, f in ipairs(wow.all()) do if rawget(f, "alphaFrom") then indicators = indicators + 1 end end
    check(indicators == 4, "cells built once, got " .. indicators)
    noErrors("in the lifecycle")
end)
