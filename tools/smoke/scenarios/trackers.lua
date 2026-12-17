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
local TRACKED = { 5171, 13750, 13877, 1943, 703, 8647, 1316709 }
local function trackerIcons()
    local list = {}
    for _, c in ipairs(containers()) do
        local ids = c.slots.RogueUI and c.slots.RogueUI.candidate.includeSpellIDs or {}
        for _, id in ipairs(TRACKED) do if ids[id] then list[#list + 1] = c; break end end
    end
    return list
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

-- Trackers ---------------------------------------------------------------------------------------------------
local ROW_ORDER = { 5171, 13750, 13877, 1943, 703, 8647 }

scenario("trackers_build", function()
    local ns = boot(nil)
    local d = ns.data
    check(#trackerIcons() == 7, "one AuraIcon per entry, got " .. #trackerIcons())
    local snd, rup, dm = iconFor(5171, "player"), iconFor(1943, "target"), iconFor(1316709, "target")
    check(snd and iconFor(13750, "player") and iconFor(13877, "player") and rup and iconFor(703, "target")
        and iconFor(8647, "target") and dm, "each entry on its unit")
    check(snd.container.slots.RogueUI.candidate.includeSpellIDs[6774], "every rank tracked")
    check(snd.container.slots.RogueUI.filter == "HELPFUL|PLAYER" and rup.container.slots.RogueUI.filter == "HARMFUL|PLAYER",
        "filters")
    check(dm.width == 56 and snd.width == 32, "Death Mark big, the rest normal")
    local row, top = snd.parent, dm.parent
    check(row ~= top, "Death Mark has its own frame")
    for i, id in ipairs(ROW_ORDER) do
        local icon = iconFor(id)
        local p = icon._points[1]
        check(icon.parent == row and p[1] == "TOPLEFT" and p[4] == (i - 1) * 36, "entry " .. i .. " in table order")
    end
    local holder, topHolder = row.parent, top.parent
    check(holder.parent == UIParent and holder._points[1][1] == "CENTER" and holder._points[1][5] == -120, "row on the screen")
    check(holder.width == 6 * 36 - 4 and holder.height == 32 and holder.shown, "holder sized for six icons")
    check(topHolder._points[1][1] == "TOP" and topHolder._points[1][3] == "TOP" and topHolder._points[1][4] == 0,
        "Death Mark at the top centre")
    local titles = {}
    for _, f in ipairs({ holder, topHolder }) do
        for _, child in ipairs(f.children) do if child.title then titles[#titles + 1] = child.title.text end end
    end
    check(titles[1] == "Таймеры" and titles[2] == "Death Mark", "unlock overlays titled")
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
    local row = iconFor(5171).parent
    local holder, top = row.parent, iconFor(1316709).parent
    p.SetOption("trackers", "rupture", false)
    check(not iconFor(1943).shown, "rupture hidden")
    check(iconFor(703)._points[1][4] == 3 * 36 and iconFor(8647)._points[1][4] == 4 * 36, "the rest close the gap")
    check(holder.width == 5 * 36 - 4, "row shrinks")
    p.SetOption("trackers", "sliceAndDice", false)
    check(#auraSounds("player") == 2, "SnD sound gone with its icon, got " .. #auraSounds("player"))
    p.SetOption("trackers", "sound", "bell")
    for _, s in ipairs(auraSounds("player")) do check(s.sound.soundFileID == 566558, "new preset") end
    check(#auraSounds("player") == 2, "sounds replaced, not added")
    p.SetOption("trackers", "sound", false)
    check(#auraSounds("player") == 0, "no sound")
    p.SetOption("trackers", "size", 48)
    check(lastCall(row, "SetScale")[2] == 1.5, "row content scaled to 48 px")
    check(holder.width == (4 * 36 - 4) * 1.5 and holder.height == 48, "holder covers the scaled row")
    check(holder._points[1][5] == -120, "scaling keeps the saved point")
    p.SetOption("trackers", "deathMarkSize", 84)
    check(lastCall(top, "SetScale")[2] == 1.5 and top.parent.width == 84, "Death Mark scaled")
    p.SetOption("trackers", "deathMark", false)
    check(not top.parent.shown, "Death Mark frame hidden with its only entry")
    p.SetOption("trackers", "rupture", true)
    check(iconFor(1943).shown and iconFor(1943)._points[1][4] == 36 * 2, "rupture back at its place")
    check(#trackerIcons() == 7, "no icon built twice")
    noErrors("changing settings")
end)

scenario("trackers_lifecycle_and_combat", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { rupture = false } } })
    local p = ns.platform
    check(#trackerIcons() == 6 and not iconFor(1943), "a hidden entry builds no icon")
    local holder = iconFor(5171).parent.parent
    p.SetEnabled("trackers", false)
    check(not holder.shown and #auraSounds() == 0, "disabled: hidden and silent")
    p.SetEnabled("trackers", false)
    p.SetEnabled("trackers", true)
    check(holder.shown and #auraSounds("player") == 4 and #trackerIcons() == 6, "re-enabled: same icons, sounds back")
    wow.combat = true
    p.SetOption("trackers", "rupture", true)
    p.SetOption("trackers", "size", 40)
    ns.ui.Theme.Set("minimal")
    check(#trackerIcons() == 6, "no AuraIcon built in combat")
    p.SetEnabled("trackers", false)
    check(holder.shown, "still shown in combat")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after combat")
    check(#trackerIcons() == 7 and iconFor(1943)._points[1][4] == 3 * 36, "rupture built after combat")
    check(not holder.shown and #auraSounds() == 0, "the last wish wins: disabled")
    p.SetEnabled("trackers", true)
    check(holder.shown and lastCall(iconFor(5171).parent, "SetScale")[2] == 40 / 32, "size set in combat applied")
end)

scenario("trackers_option_in_key", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { deathMark = false } } })
    check(not iconFor(1316709), "no Death Mark icon while off")
    wow.restrict("ChallengeMode", true)
    ns.platform.SetOption("trackers", "deathMark", true)
    noErrors("turning Death Mark on inside a key")
    local dm = iconFor(1316709)
    check(dm == nil, "its slot waits for the key to end")
    local waiting = 0
    for _, c in ipairs(containers()) do if #c.parent.buttons == 0 then waiting = waiting + 1; dm = c.parent end end
    check(waiting == 1 and dm.size == "big" and dm.shown, "the widget is placed and shown, without buttons")
    wow.restrict("ChallengeMode", false)
    wow.advance(0.05)
    noErrors("after the key")
    check(iconFor(1316709) == dm and #dm.buttons == 1, "key over: the slot is built")
    local crop = lastCall(dm.buttons[1].icon, "SetTexCoord")
    check(crop and crop[2] == 0.1, "in the tech look")
    check(#trackerIcons() == 7, "no icon built twice")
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
    p.SetOption("trackers", "size", 40)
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
    local holder = h.screenFrame("Таймеры")
    -- OnDisable fails after the sounds went: the registry retries it, and nothing rings meanwhile.
    holder.Hide = function() error("stub: hide refused") end
    p.SetEnabled("trackers", false)
    check(#wow.errors == 1 and #auraSounds() == 0, "OnDisable failed, the sounds are gone already")
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#auraSounds() == 0 and adds.target == 12, "the retried OnDisable registers nothing")
    holder.Hide = nil
    wow.fire("PLAYER_REGEN_ENABLED")
    -- OnEnable fails in layout, twice: no sound stays behind, and the start that succeeds registers each sound once.
    holder.SetSize = function() error("stub: size refused") end
    wow.errors = {}
    p.SetEnabled("trackers", true)
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#wow.errors == 2 and #auraSounds() == 0, "two failed starts leave no sound: " .. table.concat(wow.errors, "; "))
    holder.SetSize = nil
    wow.errors = {}
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after the retry")
    check(#auraSounds("player") == 4 and #auraSounds("target") == 12 and once(), "the start that worked: each sound once")
    check(adds.player == 8 and adds.target == 24, "registered once at login and once after the retries")
end)

-- Sap ----------------------------------------------------------------------------------------------------------
local function sapRows()
    local list = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "bar") and rawget(f, "label") then list[#list + 1] = f end
    end
    return list
end
local function textOf(row) return row.label.text.text end
local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end

scenario("sap_slots", function()
    boot(nil)
    local rows = sapRows()
    check(#rows == 2, "two rows, got " .. #rows)
    local root = rows[1].parent
    check(root.parent == UIParent and root._points[1][4] == -220 and root.shown, "root on the screen")
    check(not rows[1].shown and not rows[2].shown, "empty at start")
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [11297] = true, [2070] = true, [6770] = true } }
    cast(11297)
    check(rows[1].shown and textOf(rows[1]) == "Sap: Стражник 45 с", "slot 1: " .. tostring(textOf(rows[1])))
    local bar = rows[1].bar.status
    check(bar.min == 0 and bar.max == 45 and bar.value == 45 and rows[1].label.tone == "normal", "bar full, normal tone")
    wow.advance(10)
    check(textOf(rows[1]) == "Sap: Стражник 35 с" and math.abs(bar.value - 35) < 0.11, "counts down: " .. textOf(rows[1]))
    wow.units.target = { guid = "Creature-2", name = "Маг", auras = { [2070] = true, [6770] = true } }
    cast(2070)
    check(rows[2].shown and textOf(rows[2]) == "Sap: Маг 35 с", "slot 2 for a second GUID")
    wow.advance(5)
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [11297] = true } }
    cast(11297)
    check(textOf(rows[1]) == "Sap: Стражник 45 с" and textOf(rows[2]) == "Sap: Маг 30 с", "re-Sap refreshes its own slot")
    wow.units.target = { guid = "Creature-3", name = "Жрец", auras = { [6770] = true } }
    cast(6770)
    check(textOf(rows[1]) == "Sap: Стражник 45 с" and textOf(rows[2]) == "Sap: Жрец 25 с",
        "a third Sap takes the oldest slot: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    wow.advance(1)
    cast(6770)
    check(textOf(rows[1]) == "Sap: Стражник 44 с" and textOf(rows[2]) == "Sap: Жрец 25 с",
        "re-Sap on the newer slot refreshes it, not the oldest: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    cast(1752)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "target", "Cast-x", 11297)
    check(textOf(rows[2]) == "Sap: Жрец 25 с", "other spells and other units ignored")
    check(#wow.sounds == 0, "no sound for refresh or replace")
    noErrors("with two Saps")
end)

scenario("sap_expiry", function()
    boot(nil)
    local rows = sapRows()
    wow.units.target = { guid = "Creature-1", name = "Стражник", auras = { [6770] = true } }
    cast(6770)
    wow.advance(20.5)
    check(textOf(rows[1]) == "Sap: Стражник 5 с" and rows[1].label.tone == "warn", "under 5 s: warn, " .. textOf(rows[1]))
    check(#wow.sounds == 0, "silent while it lasts")
    wow.advance(5)
    check(not rows[1].shown, "slot gone at 25 s")
    check(#wow.sounds == 1 and wow.sounds[1].file == 567458, "expiry sound played once")
    check(wow.liveTimers("sap") == 0, "ticker stops with no slots")
    noErrors("on expiry")
end)

scenario("sap_breaks_early", function()
    boot(nil)
    local rows = sapRows()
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
    check(textOf(rows[1]) == "Sap: Маг 42 с", "the timer runs in combat: " .. textOf(rows[1]))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    wow.advance(0.1)
    check(not rows[1].shown and #wow.sounds == 2, "out of combat the missing aura drops it")

    wow.units.target = { guid = "Creature-4", name = "Жрец" }
    cast(6770)
    wow.units.target = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    wow.advance(10)
    check(rows[1].shown and textOf(rows[1]) == "Sap: Жрец 15 с", "out of sight: the timer decides")
    noErrors("checking auras")
end)

scenario("sap_secret", function()
    boot(nil)
    local rows = sapRows()
    wow.units.target = { guid = wow.secret("guid"), name = "Х" }
    cast(11297)
    check(not rows[1].shown, "secret GUID: no slot")
    check(wow.printed[#wow.printed]:find("Sap: клиент скрыл GUID цели", 1, true), "told why in chat")
    local printed = #wow.printed
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    check(#wow.printed == printed and not rows[1].shown, "secret spell ID: silent")
    wow.units.target = { guid = "Creature-1", name = wow.secret("name"), auras = { [11297] = true } }
    cast(11297)
    check(textOf(rows[1]) == "Sap: цель 45 с", "secret name: generic label")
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
    local rows = sapRows()
    local root = rows[1].parent
    local icon = iconFor(11297, "target")
    check(icon and icon.parent == root and icon.shown and icon.container.slots.RogueUI.filter == "HARMFUL|PLAYER",
        "native Sap icon on the target")
    check(icon.container.slots.RogueUI.candidate.includeSpellIDs[6770], "every Sap rank")
    local built = #containers()
    p.SetOption("sap", "targetIcon", false)
    check(not icon.shown, "icon hidden")
    p.SetOption("sap", "targetIcon", true)
    check(icon.shown and #containers() == built, "shown again, not rebuilt")
    p.SetOption("sap", "sound", "bell")
    wow.units.target = { guid = "Creature-1", name = "А", auras = { [6770] = true } }
    cast(6770)
    p.SetEnabled("sap", false)
    check(not root.shown and not rows[1].shown and wow.liveTimers("sap") == 0, "disabled: hidden, ticker stopped")
    cast(6770)
    check(not rows[1].shown and wow.liveTimers("sap") == 0, "no slot while disabled")
    p.SetEnabled("sap", true)
    check(root.shown and not rows[1].shown, "re-enabled: empty")
    cast(6770)
    wow.advance(26)
    check(wow.sounds[#wow.sounds].file == 566558, "the chosen sound on expiry")
    check(#sapRows() == 2, "rows built once")
    noErrors("in the lifecycle")
end)

scenario("sap_icon_in_combat", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { sap = { targetIcon = false } } })
    check(not iconFor(11297, "target"), "no icon while off")
    wow.combat = true
    ns.platform.SetOption("sap", "targetIcon", true)
    check(not iconFor(11297, "target"), "not built in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(iconFor(11297, "target") and iconFor(11297, "target").shown, "built after combat")
    noErrors("building the icon after combat")
end)

scenario("sap_enabled_in_pvp_match", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = true, features = { sap = { enabled = false } } })
    check(#sapRows() == 0 and not iconFor(11297, "target"), "nothing built while off")
    wow.restrict("PvPMatch", true)
    ns.platform.SetEnabled("sap", true)
    noErrors("enabling Sap in a PvP match")
    local rows = sapRows()
    check(#rows == 2 and rows[1].parent.shown, "rows built at once")
    wow.units.target = { guid = "Player-1-00000001", name = "Враг", player = true }
    cast(6770)
    check(rows[1].shown and textOf(rows[1]) == "Sap: Враг 25 с", "the timer runs in the match")
    local icon
    for _, c in ipairs(containers()) do if c.parent.unit == "target" and #c.parent.buttons == 0 then icon = c.parent end end
    check(icon and icon.shown, "the target icon waits for its slot")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    check(iconFor(11297, "target") == icon and #icon.buttons == 1, "match over: the target icon is built")
    local n = 0
    for _, c in ipairs(containers()) do if c.parent.spellIDs == ns.data.spells.sap then n = n + 1 end end
    check(n == 1, "one Sap container")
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
