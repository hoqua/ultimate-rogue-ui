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
-- Whether a fall-off sound rings for spellID on any unit.
local function ringsFor(spellID)
    for _, s in pairs(wow.auraSounds) do if s.sound.spellID == spellID then return true end end
    return false
end
-- The shared timer list and its rows by key.
local function timers(ns) return ns.ui.TimerList("timers") end
local function rowOf(ns, key) return timers(ns).byKey[key] end
local function enabledRows(ns)
    local keys = {}
    for _, row in ipairs(timers(ns).rows) do if row.enabled then keys[#keys + 1] = row.key end end
    return table.concat(keys, ",")
end
local function enabledCount(ns)
    local n = 0
    for _, row in ipairs(timers(ns).rows) do if row.enabled then n = n + 1 end end
    return n
end
-- Trackers ---------------------------------------------------------------------------------------------------
local AURA_ROWS = "rupture,garrote,deathMark,sliceAndDice,exposeArmor,adrenalineRush,bladeFlurry,ghostlyStrike"
-- The rank each row must admit, among the others, on its unit and filter.
local ROWS = {
    sliceAndDice = { "player", "HELPFUL|PLAYER", 6774 },
    rupture = { "target", "HARMFUL|PLAYER", 11275 },
    garrote = { "target", "HARMFUL|PLAYER", 11290 },
    exposeArmor = { "target", "HARMFUL|PLAYER", 11198 },
    deathMark = { "target", "HARMFUL|PLAYER", 1316709 },
    adrenalineRush = { "player", "HELPFUL|PLAYER", 13750 },
    bladeFlurry = { "player", "HELPFUL|PLAYER", 13877 },
    ghostlyStrike = { "player", "HELPFUL|PLAYER", 1329326 },
}

scenario("trackers_build", function()
    local ns = boot(nil)
    local d = ns.data
    local list = timers(ns)
    local keys = {}
    for _, row in ipairs(list.rows) do keys[#keys + 1] = row.key end
    check(table.concat(keys, ",") == "sap1,sap2,sapTarget,sapFocus," .. AURA_ROWS,
        "Sap first, its Lua rows above every aura row, then the bleeds and Death Mark, Slice and Dice, Expose Armor, the cooldowns: "
        .. table.concat(keys, ","))
    for key, want in pairs(ROWS) do
        local row = list.byKey[key]
        local slot = row.container.slots[key]
        check(row.rowKind == "aura" and row.container.unit == want[1] and slot.filter == want[2], key .. " on its unit")
        check(slot.candidate.includeSpellIDs[want[3]] and row.kind == key, key .. ": every rank, its own color")
        check(row.enabled and slot.enabled and row.frame.parent == row.container, key .. " enabled, in its slot")
    end
    check(#list.containers.player.buttons == 4 and #list.containers.target.buttons == 5
        and #list.containers.focus.buttons == 1, "one container per unit, one button per row, Sap's on the target and focus")
    check(iconFor(1316709) == nil and ns.ui.anchors.Column.Parts().deathMark == nil,
        "Death Mark is a row of the list, no icon of its own")
    for _, s in pairs(wow.auraSounds) do check(s.sound.soundFileID == 567458, "every timer rings the list's alarm3") end
    check(#auraSounds("player") == #d.spells.sliceAndDice + #d.spells.adrenalineRush + #d.spells.bladeFlurry
        + #d.spells.ghostlyStrikePermit,
        "one sound per player buff rank, got " .. #auraSounds("player"))
    check(#auraSounds("target") == #d.spells.garrote + #d.spells.rupture + #d.spells.exposeArmor + #d.spells.deathMark
        and #auraSounds() == 5 + #auraSounds("target"),
        "one sound per Garrote, Rupture, Expose Armor and Death Mark rank on the target, and nowhere else, got "
        .. #auraSounds("target"))
    noErrors("building trackers")
end)

scenario("trackers_settings", function()
    local ns = boot(nil)
    local initialContainers = #containers()
    local p = ns.platform
    local list = timers(ns)
    local root = list.root
    check(enabledCount(ns) == 12 and root.shown, "twelve rows in the list")
    p.SetOption("trackers", "rupture", false)
    check(not rowOf(ns, "rupture").enabled and not list.containers.target.slots.rupture.enabled, "Rupture's slot off")
    check(enabledCount(ns) == 11, "one row less in the list")
    p.SetOption("trackers", "sliceAndDice", false)
    check(#auraSounds("player") == 3, "SnD sound gone with its row, got " .. #auraSounds("player"))
    list:SetSound("bell")
    for _, s in pairs(wow.auraSounds) do check(s.sound.soundFileID == 566558, "the list's new preset") end
    check(#auraSounds("player") == 3, "sounds replaced, not added")
    list:SetSound(false)
    check(#auraSounds() == 0, "the list rings nothing: no timer rings")
    list:SetSound("alarm3")
    p.SetOption("trackers", "deathMark", false)
    check(not rowOf(ns, "deathMark").enabled and not list.containers.target.slots.deathMark.enabled
        and enabledCount(ns) == 9, "Death Mark's row and slot off, like any timer")
    check(not ringsFor(1316709), "and its sound gone")
    p.SetOption("trackers", "deathMark", true)
    check(rowOf(ns, "deathMark").enabled and ringsFor(1316709), "back on: row and sound")
    p.SetOption("trackers", "rupture", true)
    p.SetOption("trackers", "sliceAndDice", true)
    check(enabledRows(ns) == "sap1,sap2,sapTarget,sapFocus," .. AURA_ROWS, "back in their places: " .. enabledRows(ns))
    check(#list.rows == 12 and #containers() == initialContainers, "nothing built twice")
    noErrors("changing settings")
end)

scenario("trackers_lifecycle_and_combat", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { rupture = false } } })
    local p = ns.platform
    local list = timers(ns)
    local missingRupture = "sap1,sap2,sapTarget,sapFocus,garrote,deathMark,sliceAndDice,exposeArmor,adrenalineRush,bladeFlurry,"
        .. "ghostlyStrike"
    check(enabledRows(ns) == missingRupture, "a hidden entry keeps its row out: " .. enabledRows(ns))
    check(not list.containers.target.slots.rupture.enabled, "its slot built disabled")
    p.SetEnabled("trackers", false)
    check(enabledRows(ns) == "sap1,sap2,sapTarget,sapFocus" and list.root.shown and #auraSounds() == 0,
        "disabled: rows out, silent; Sap keeps the list")
    p.SetEnabled("sap", false)
    check(not list.root.shown, "nothing left: the list hides")
    p.SetEnabled("sap", true)
    p.SetEnabled("trackers", false)
    p.SetEnabled("trackers", true)
    check(enabledRows(ns) == missingRupture and #auraSounds("player") == 5, "re-enabled: same rows, sounds back")
    wow.combat = true
    p.SetOption("trackers", "rupture", true)
    ns.ui.Theme.Set("minimal")
    p.SetEnabled("trackers", false)
    check(list.containers.target.slots.deathMark.enabled and list.containers.target.slots.garrote.enabled,
        "nothing changes in combat")
    noErrors("in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after combat")
    check(#auraSounds() == 0 and enabledRows(ns) == "sap1,sap2,sapTarget,sapFocus",
        "the last wish wins: disabled")
    for key in pairs(ROWS) do check(not list.containers[ROWS[key][1]].slots[key].enabled, key .. " slot off") end
    p.SetEnabled("trackers", true)
    check(enabledRows(ns) == "sap1,sap2,sapTarget,sapFocus," .. AURA_ROWS and list.containers.target.slots.rupture.enabled,
        "the rupture wished in combat is on")
    check(ns.ui.Theme.Applied(rowOf(ns, "rupture").frame) == "minimal", "rows in the theme set in combat")
end)

-- Enabled inside a key: the rows wait for the key to end to be built; Sap's rows, built at login, stay.
scenario("trackers_enabled_in_key", function()
    local ns = boot({ version = 1, theme = "tech", locked = true, features = { trackers = { enabled = false } } })
    local list = timers(ns)
    check(list.byKey.sap1 and not list.byKey.rupture and not iconFor(1316709), "trackers off: only Sap's rows")
    wow.restrict("ChallengeMode", true)
    ns.platform.SetEnabled("trackers", true)
    noErrors("enabling trackers inside a key")
    check(list.byKey.rupture and not list.containers.target.slots.rupture and next(list.containers.player.slots) == nil,
        "the rows are in the list, their slots wait")
    check(list.byKey.sap1.foot._points[1][2] == list.root and list.byKey.sap2.foot._points[1][2] == list.byKey.sap1
        and list.byKey.sapTarget.foot._points[1][2] == list.byKey.sap2, "Sap's rows still hang from the top of the list")
    check(list.byKey.deathMark and not list.containers.target.slots.deathMark, "Death Mark's slot waits like the others")
    wow.restrict("ChallengeMode", false)
    wow.advance(0.05)
    noErrors("after the key")
    check(#list.containers.target.buttons == 5 and #list.containers.player.buttons == 4, "key over: the slots are built")
    check(list.byKey.rupture.foot._points[1][2] == list.byKey.sapFocus.frame
        and list.byKey.sapFocus.foot._points[1][2] == list.byKey.sapTarget.frame
        and list.byKey.sapTarget.foot._points[1][2] == list.byKey.sap2, "the trackers hang below Sap's rows")
    check(list.containers.target.slots.deathMark, "and Death Mark's")
    local crop = lastCall(list.byKey.rupture.frame.icon, "SetTexCoord")
    check(crop and crop[2] == 0.1 and lastCall(list.byKey.deathMark.frame.icon, "SetTexCoord")[2] == 0.1, "in the tech look")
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
    local target, same = soundSpells("target", ALARM)
    check(exactly(target, d.spells.garrote, d.spells.rupture, d.spells.exposeArmor, d.spells.deathMark),
        "every Garrote, Rupture, Expose Armor and Death Mark rank rings on the target, nothing else")
    check(same, "by default each rings the timer list's sound, alarm3")
    for _, s in ipairs(auraSounds("target")) do
        check(s.trigger == 2 and s.sound.outputChannel == "Master", "Removed, on Master")
    end
    local player, buffSame = soundSpells("player", ALARM)
    check(exactly(player, d.spells.sliceAndDice, d.spells.adrenalineRush, d.spells.bladeFlurry, d.spells.ghostlyStrikePermit) and buffSame,
        "the buff sound is as before")
    check(once(), "one sound per unit and spell")
    local registered = ns.platform.Sound.Registered()
    local onTarget = 0
    for _, r in ipairs(registered) do
        if r.unit == "target" then
            onTarget = onTarget + 1
            check(r.preset == "alarm3" and wow.auraSounds[r.soundID], "Registered names the live client ID")
        end
    end
    check(#registered == #auraSounds() and onTarget == #auraSounds("target"), "Sound.Registered lists what the client holds")
    SlashCmdList.ROGUEUI("probe")
    local row
    for _, line in ipairs(RogueUIDB.probe.rest) do row = row or line:match("^aura sounds on target: (.*)$") end
    check(row and row:find("^21 taken, 0 refused: ") and row:find(" 703 ", 1, true), "/rui probe reports them: " .. tostring(row))
    local said = false
    for _, line in ipairs(wow.printed) do said = said or line:find("aura sounds on target: 21 taken", 1, true) ~= nil end
    check(said, "and says so in chat")
    noErrors("target sounds")
end)

-- The ranks of spells that ring preset file now, on unit: exactly those of the given lists.
local function ringing(unit, file, ...)
    local set = {}
    for _, s in ipairs(auraSounds(unit)) do
        if s.sound.soundFileID == file then set[s.sound.spellID] = true end
    end
    return exactly(set, ...)
end

-- Each timer rings the timer list's sound until it gets one of its own: that one is registered for its spells alone,
-- the others keep theirs, and the list's sound changes only the timers that follow it.
scenario("trackers_timer_sound_own", function()
    local adds = countAdds()
    local ns = boot(nil)
    local p, s = ns.platform, ns.data.spells
    local list = timers(ns)
    check(list:Sound() == "alarm3" and ringing("target", ALARM, s.garrote, s.rupture, s.exposeArmor, s.deathMark)
        and ringing("player", ALARM, s.sliceAndDice, s.adrenalineRush, s.bladeFlurry, s.ghostlyStrikePermit), "all ring the list's sound")
    local target, player = adds.target, adds.player
    p.SetOption("trackers", "ruptureSound", "bell")
    check(adds.target == target + #s.rupture and adds.player == player, "Rupture's own sound: its ranks registered, alone")
    check(ringing("target", BELL, s.rupture) and ringing("target", ALARM, s.garrote, s.exposeArmor, s.deathMark) and once(),
        "Rupture rings bell, Garrote, Expose Armor and Death Mark the list's")
    p.SetOption("trackers", "garroteSound", false)
    check(ringing("target", BELL, s.rupture) and ringing("target", ALARM, s.exposeArmor, s.deathMark)
        and #auraSounds("target") == #s.rupture + #s.exposeArmor + #s.deathMark, "Garrote silenced alone")
    target = adds.target
    list:SetSound("flagTaken")
    check(adds.target == target + #s.exposeArmor + #s.deathMark and adds.player == player + 5,
        "the list's new sound re-registers only the timers that follow it")
    check(ringing("target", FLAG, s.exposeArmor, s.deathMark) and ringing("target", BELL, s.rupture)
        and ringing("player", FLAG, s.sliceAndDice, s.adrenalineRush, s.bladeFlurry, s.ghostlyStrikePermit), "and they ring it")
    p.SetOption("trackers", "ruptureSound", nil)
    check(ringing("target", FLAG, s.rupture, s.exposeArmor, s.deathMark) and once(), "Rupture back to the list's sound")
    p.SetOption("trackers", "garroteSound", "raidWarning")
    check(ringing("target", RAID_WARNING, s.garrote), "Garrote rings its own")
    -- The tab's reset brings every timer back to the list's sound; the General reset brings the list back to alarm3.
    ns.platform.Reset("trackers")
    check(ringing("target", FLAG, s.garrote, s.rupture, s.exposeArmor, s.deathMark) and #auraSounds() == 5 + 21,
        "reset: the list's")
    list:Reset()
    check(list:Sound() == "alarm3" and ringing("target", ALARM, s.garrote, s.rupture, s.exposeArmor, s.deathMark) and once(),
        "the list's reset: alarm3 again")
    check(#ns.platform.Sound.Registered() == #auraSounds(), "Sound.Registered agrees with the client")
    noErrors("timer sounds")
end)

-- Settings saved with the two shared sounds: the buffs' becomes the timer list's, the bleeds' becomes Rupture's and
-- Garrote's own where it differed, Expose Armor keeps silent, and Sap follows the list where it rang the same.
scenario("trackers_migrate_the_shared_sounds", function()
    local ns = boot({ version = 3, theme = "blizzard", locked = true, features = {
        trackers = { sound = "bell", targetSound = "raidWarning", garroteSound = "flagTaken" }, sap = { sound = "bell" } } })
    local s = ns.data.spells
    local db, sap = RogueUIDB.features.trackers, RogueUIDB.features.sap
    check(RogueUIDB.version >= 4 and RogueUIDB.listSounds.timers == "bell", "the buffs' sound is the list's")
    check(db.sound == nil and db.targetSound == nil, "the old keys are gone")
    check(db.ruptureSound == "raidWarning" and db.garroteSound == "flagTaken" and db.exposeArmorSound == false
        and db.sliceAndDiceSound == nil, "Rupture keeps the bleeds' sound, a sound of its own stays, Expose Armor silent")
    check(sap.sound == nil, "Sap rang the same: it follows the list")
    check(ringing("player", BELL, s.sliceAndDice, s.adrenalineRush, s.bladeFlurry, s.ghostlyStrikePermit)
        and ringing("target", RAID_WARNING, s.rupture) and ringing("target", FLAG, s.garrote)
        and ringing("target", BELL, s.deathMark) and #auraSounds("target") == #s.rupture + #s.garrote + #s.deathMark,
        "and they ring so; Death Mark, new among the timers, follows the list")
    noErrors("migrating sounds")
end)

scenario("trackers_migrate_the_same_shared_sound", function()
    local ns = boot({ version = 3, theme = "blizzard", locked = true, features = {
        trackers = { sound = false, targetSound = false }, sap = { sound = "raidWarning" } } })
    local db = RogueUIDB.features.trackers
    check(RogueUIDB.listSounds.timers == false and db.ruptureSound == nil and db.garroteSound == nil,
        "no sound anywhere: the list rings none, the bleeds follow it")
    check(RogueUIDB.features.sap.sound == "raidWarning", "Sap rang its own: it keeps it")
    check(#auraSounds() == 0 and ns.ui.TimerList("timers"):SoundOf(RogueUIDB.features.sap.sound) == "raidWarning",
        "nothing rings but Sap")
    noErrors("migrating silence")
end)

scenario("trackers_sound_toggles_no_duplicates", function()
    local adds = countAdds()
    local ns = boot(nil)
    local p = ns.platform
    check(adds.player == 5 and adds.target == 21 and once(), "registered once at login")
    p.SetOption("trackers", "sliceAndDiceSound", "bell")
    check(adds.player == 7 and adds.target == 21, "Slice and Dice's sound re-registers its two ranks only")
    p.SetOption("trackers", "ruptureSound", "flagTaken")
    p.SetOption("trackers", "garroteSound", "flagTaken")
    check(adds.player == 7 and adds.target == 33, "the bleeds' sounds re-register the bleeds only")
    p.SetOption("trackers", "exposeArmor", false)
    p.SetOption("trackers", "ruptureColor", { 1, 0, 0 })
    check(adds.player == 7 and adds.target == 33, "other options register nothing")
    p.SetOption("trackers", "garrote", false)
    check(#auraSounds("target") == 10 and adds.target == 33, "Garrote hidden: its sounds go, Rupture's and Death Mark's stay")
    p.SetOption("trackers", "garrote", true)
    check(#auraSounds("target") == 16 and adds.target == 39 and once(), "Garrote back: registered once")
    p.SetOption("trackers", "exposeArmor", true)
    p.SetEnabled("trackers", false)
    p.SetEnabled("trackers", false)
    check(#auraSounds() == 0, "disabled: none")
    p.SetEnabled("trackers", true)
    p.SetEnabled("trackers", true)
    check(#auraSounds("player") == 5 and #auraSounds("target") == 21 and once(), "enabled twice: each sound once")
    -- Every toggle of a fight waits for its end, and the end brings the last wish, once.
    local s = ns.data.spells
    wow.combat = true
    for _ = 1, 3 do
        p.SetOption("trackers", "ruptureSound", "bell")
        p.SetOption("trackers", "ruptureSound", false)
        p.SetEnabled("trackers", false)
        p.SetEnabled("trackers", true)
        p.SetOption("trackers", "rupture", false)
        p.SetOption("trackers", "rupture", true)
        timers(ns):SetSound("bell")
    end
    p.SetOption("trackers", "ruptureSound", "alarm3")
    timers(ns):SetSound("raidWarning")
    check(ringing("target", FLAG, s.rupture, s.garrote) and #auraSounds("target") == 21, "nothing changes in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("toggling in combat")
    check(once(), "after combat: each sound once")
    check(#auraSounds("target") == 21 and ringing("target", ALARM, s.rupture) and ringing("target", FLAG, s.garrote)
        and ringing("target", RAID_WARNING, s.exposeArmor, s.deathMark), "each target timer rings the last wish")
    check(#auraSounds("player") == 5 and ringing("player", BELL, s.sliceAndDice)
        and ringing("player", RAID_WARNING, s.adrenalineRush, s.bladeFlurry, s.ghostlyStrikePermit), "the buffs ring theirs")
    check(#ns.platform.Sound.Registered() == #auraSounds(), "Sound.Registered agrees with the client")
end)

scenario("trackers_sound_retries", function()
    wow.echoErrors = false
    local adds = countAdds()
    local ns = boot(nil)
    local p = ns.platform
    local row = rowOf(ns, "rupture")
    local setEnabled, setColor = row.SetEnabled, row.SetColor
    -- OnDisable fails after the sounds went: the registry retries it, and nothing rings meanwhile.
    row.SetEnabled = function() error("stub: row refused") end
    p.SetEnabled("trackers", false)
    check(#wow.errors == 1 and #auraSounds() == 0, "OnDisable failed, the sounds are gone already")
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#auraSounds() == 0 and adds.target == 21, "the retried OnDisable registers nothing")
    row.SetEnabled = setEnabled
    wow.fire("PLAYER_REGEN_ENABLED")
    -- OnEnable fails in layout, twice: no sound stays behind, and the start that succeeds registers each sound once.
    row.SetColor = function() error("stub: color refused") end
    wow.errors = {}
    p.SetEnabled("trackers", true)
    wow.fire("PLAYER_REGEN_ENABLED")
    check(#wow.errors == 2 and #auraSounds() == 0, "two failed starts leave no sound: " .. table.concat(wow.errors, "; "))
    row.SetColor = setColor
    wow.errors = {}
    wow.fire("PLAYER_REGEN_ENABLED")
    noErrors("after the retry")
    check(#auraSounds("player") == 5 and #auraSounds("target") == 21 and once(), "the start that worked: each sound once")
    check(adds.player == 10 and adds.target == 42, "registered once at login and once after the retries")
end)

-- Sap ----------------------------------------------------------------------------------------------------------
-- Sap's two rows of the timer list.
local function sapRows(ns) return { rowOf(ns, "sap1"), rowOf(ns, "sap2") } end
local function textOf(row) return tostring(row.name.text) .. " " .. tostring(row.time.text) end
local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end
-- Without the client's row for the target, so every slot shows its own row, the target's too: these scenarios watch
-- the slots alone. The client's row has scenarios of its own below.
local function bootSlots()
    return boot({ version = 2, theme = "blizzard", locked = true, features = { sap = { exactTarget = false } } })
end
-- The Sap rows on the screen: the client's rows for the target and the focus, then the slots' rows.
local function sapShown(ns)
    local keys = {}
    for _, key in ipairs({ "sapTarget", "sapFocus", "sap1", "sap2" }) do
        local row = rowOf(ns, key)
        if row and row.frame and row.frame.shown then keys[#keys + 1] = key end
    end
    return table.concat(keys, ",")
end
-- A new target, with your Sap on it in the client's eyes or not, as the client shows it on the target's aura row.
-- As in the client, the change brings no UNIT_AURA: the containers on "target" show the new unit only after RogueUI
-- refreshes them on PLAYER_TARGET_CHANGED.
local function sapTarget(unit, sapped)
    wow.units.target = unit
    wow.changeUnit("target", sapped and { [11297] = "HARMFUL" } or {})
end
-- The same for a new focus.
local function sapFocus(unit, sapped)
    wow.units.focus = unit
    wow.changeUnit("focus", sapped and { [11297] = "HARMFUL" } or {})
end

scenario("sap_slots", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    check(rows[1] and rows[2] and rows[1].rowKind == "Lua" and rows[1].kind == "sap", "two Lua rows in the list")
    check(rows[1].order < rows[2].order and rows[1].icon.texture == 100000 + 6770, "the first slot first, Sap's icon")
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
    local ns = bootSlots()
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
    local ns = bootSlots()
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
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.units.target = { guid = wow.secret("guid"), name = "Х" }
    cast(11297)
    check(not rows[1].shown, "secret GUID: no slot")
    check(wow.printed[#wow.printed]:find("Sap: the client hides the target's GUID", 1, true), "told why in chat")
    local printed = #wow.printed
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    check(#wow.printed == printed and not rows[1].shown, "secret spell ID: silent")
    wow.units.target = { guid = "Creature-1", name = wow.secret("name"), auras = { [11297] = true } }
    cast(11297)
    check(textOf(rows[1]) == "Target 45", "secret name: generic name")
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
    local ns = bootSlots()
    local p = ns.platform
    local rows = sapRows(ns)
    p.SetOption("sap", "sound", "bell")
    wow.units.target = { guid = "Creature-1", name = "А", auras = { [6770] = true } }
    cast(6770)
    p.SetEnabled("sap", false)
    check(not rows[1].enabled and not rows[1].shown and wow.liveTimers("sap") == 0, "disabled: out of the list, ticker stopped")
    check(enabledCount(ns) == 8, "the list keeps the trackers' rows")
    cast(6770)
    check(not rows[1].shown and wow.liveTimers("sap") == 0, "no slot while disabled")
    p.SetEnabled("sap", true)
    check(rows[1].enabled and not rows[1].shown, "re-enabled: empty")
    cast(6770)
    check(rows[1].shown, "shown on the next cast")
    wow.advance(26)
    check(wow.sounds[#wow.sounds].file == 566558, "the chosen sound on expiry")
    check(rowOf(ns, "sap1") == rows[1] and #timers(ns).rows == 12, "rows built once")
    noErrors("in the lifecycle")
end)

-- Settings saved before the timer list: Sap's own frame and its target icon are gone; the client's row for the target
-- has an option of its own, which the old icon's does not set.
scenario("sap_old_settings_ignored", function()
    local ns = boot({ version = 1, theme = "blizzard", locked = false, features = { sap = {
        targetIcon = false, layout = { point = { "CENTER", "UIParent", "CENTER", -220, 40 } } } } })
    check(not iconFor(11297, "target") and not h.screenFrame("Sap"), "no target icon, no frame of its own")
    check(rowOf(ns, "sap1").enabled and ns.ui.anchors.Column.Parts().timers == timers(ns).root,
        "its rows in the timer list")
    for _, option in ipairs(ns.platform.Features()) do
        if option.id == "sap" then
            check(#option.options == 3 and option.options[1].key == "color" and option.options[2].key == "sound"
                and option.options[3].key == "exactTarget" and option.db.exactTarget == true,
                "the bar color, the sound and the exact target timer, on")
            check(option.options[3].label == "Exact Sap timer on target and focus",
                "one option for the target and the focus, under its old key")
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
    local rupture = rowOf(ns, "rupture")
    check(foot[2] == timers(ns).root and foot[3] == "TOPLEFT" and rows[2].foot._points[1][2] == rows[1]
        and rupture.foot._points[1][2] == rows[2], "at the top of the list at once, in the match too: the trackers below them")
    check(not rowOf(ns, "sapTarget"):Live(), "the client's row for the target waits for the match to end")
    wow.units.target = { guid = "Player-1-00000001", name = "Враг", player = true, auras = { [6770] = true } }
    cast(6770)
    check(rows[1].shown and textOf(rows[1]) == "Враг 25", "the timer runs in the match, on the slot's own row")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    local target = rowOf(ns, "sapTarget")
    check(target:Live() and not rows[1].shown, "match over: the client's row for the target, the slot's row hides at once")
    foot = target.foot._points[1]
    check(foot[2] == rows[2] and foot[3] == "BOTTOMLEFT" and rupture.foot._points[1][2] == rowOf(ns, "sapFocus").frame,
        "match over: the client's row under the slots, the trackers under it")
end)

-- A repeated Sap on one player within the DR window lasts a half, then a quarter, then the player is immune; the window
-- closes 18 s after the last Sap ends, and the next is full again. A Gouge counts too; mobs have no DR. In a PvP match,
-- where Lua reads no aura, the timer is all there is.
scenario("sap_dr_shortens_repeats", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    wow.units.target = { guid = "Player-1-00000001", name = "Враг", player = true }
    cast(11297)
    check(textOf(rows[1]) == "Враг 45" and rows[1].bar.max == 45, "first: full, 45 s: " .. textOf(rows[1]))
    wow.advance(10)
    cast(11297)
    check(textOf(rows[1]) == "Враг 22" and rows[1].bar.max == 22.5 and rows[1].bar.value == 22.5,
        "second: half, 22.5 s: " .. textOf(rows[1]))
    wow.advance(10)
    cast(11297)
    check(textOf(rows[1]) == "Враг 11" and rows[1].bar.max == 11.25, "third: a quarter, 11.25 s: " .. textOf(rows[1]))
    wow.advance(5)
    cast(11297)
    check(textOf(rows[1]) == "Враг 6" and rows[1].bar.max == 11.25 and not rows[2].shown,
        "fourth: immune, the third runs on: " .. textOf(rows[1]))
    wow.advance(6.3)
    check(not rows[1].shown and #wow.sounds == 1, "the third ended after 11.25 s")
    wow.advance(17.9)
    cast(11297)
    check(not rows[1].shown, "immune still, 17.9 s after the last Sap ended")
    wow.advance(0.1)
    cast(11297)
    check(textOf(rows[1]) == "Враг 45" and rows[1].bar.max == 45, "18 s after it: full again: " .. textOf(rows[1]))
    -- A Gouge is the same category, so the Sap after it gets half.
    wow.units.target = { guid = "Player-1-00000002", name = "Другой", player = true }
    cast(1776)
    cast(6770)
    check(textOf(rows[2]) == "Другой 12" and rows[2].bar.max == 12.5, "Sap after Gouge: half of 25 s: " .. textOf(rows[2]))
    -- Mobs have no DR: a repeated Sap on a mob is full every time.
    wow.units.target = { guid = "Creature-0-1-2-3-4-5", name = "Волк" }
    cast(6770)
    wow.advance(1)
    cast(6770)
    check(textOf(rows[1]) == "Волк 25" and rows[1].bar.max == 25, "a mob: full again: " .. textOf(rows[1]))
    check(wow.auraReads == reads, "no aura read in the match")
    noErrors("with DR")
end)

-- Out of combat in the open world the aura reads: the target, or a nameplate with the slot's GUID, gives the Sap's
-- real end and length, and the slot takes them; so does the DR window, which closes 18 s after that end, or 18 s
-- after a Sap that broke early. Another rogue's Sap tells nothing.
scenario("sap_exact_from_readable_aura", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.showAura("target", 1784, nil)
    local enemy = { guid = "Player-1-00000001", name = "Враг", player = true, auras = { [11297] = true } }
    wow.units.target = enemy
    cast(11297)
    local first = wow.now
    check(textOf(rows[1]) == "Враг 45", "the estimate first: " .. textOf(rows[1]))
    -- The aura ends sooner than the estimate: the server counts DR this client never saw.
    enemy.auras[11297] = { expirationTime = first + 30, duration = 30 }
    wow.advance(0.5)
    check(textOf(rows[1]) == "Враг 44", "a slot younger than a second is not checked yet: " .. textOf(rows[1]))
    wow.advance(0.6)
    check(textOf(rows[1]) == "Враг 28" and rows[1].bar.max == 30, "the aura's end and length: " .. textOf(rows[1]))
    -- A second Sap, then the target goes; its nameplate stays in sight.
    local other = { guid = "Player-1-00000002", name = "Другой", player = true, auras = { [2070] = true } }
    wow.units.target = other
    cast(2070)
    local second = wow.now
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    wow.units.nameplate4 = other
    wow.plates.nameplate4 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
    other.auras[2070] = { expirationTime = second + 17.5, duration = 17.5 }
    wow.advance(1.2)
    check(textOf(rows[2]) == "Другой 16" and rows[2].bar.max == 17.5, "a nameplate with the GUID tells it: " .. textOf(rows[2]))
    other.auras[2070] = { expirationTime = second + 40, duration = 35, mine = false }
    wow.advance(1)
    check(rows[2].shown and textOf(rows[2]) == "Другой 15" and rows[2].bar.max == 17.5,
        "another rogue's Sap: no end taken, no break: " .. textOf(rows[2]))
    check(textOf(rows[1]) == "Враг 26", "the first slot out of sight keeps its exact end: " .. textOf(rows[1]))
    -- The first Sap ended at 30 s by its aura, so its DR window closes at 48 s, not 45 + 18.
    wow.advance(first + 48.1 - wow.now)
    check(not rows[1].shown, "the first Sap is over")
    enemy.auras[11297] = true
    wow.units.target = enemy
    cast(11297)
    check(textOf(rows[1]) == "Враг 45", "18 s after the aura's end: full again: " .. textOf(rows[1]))
    -- A Sap that breaks early: the window closes 18 s after the break.
    local third = { guid = "Player-1-00000003", name = "Третий", player = true, auras = { [6770] = true } }
    wow.units.target = third
    cast(6770)
    wow.advance(2)
    third.auras = {}
    wow.advance(0.2)
    local broke = wow.now
    check(sapShown(ns) == "sap1", "the broken Sap's slot left: " .. sapShown(ns))
    wow.advance(broke + 18.1 - wow.now)
    third.auras = { [6770] = true }
    cast(6770)
    check(textOf(rows[2]) == "Третий 25", "18 s after the break: full again: " .. textOf(rows[2]))
    noErrors("with readable auras")
end)

-- While auras are secret, in a PvP match and in combat, Lua reads no aura; the client's row for the target shows your
-- Sap's exact time. The target's slot hides behind it and shows again when the target changes: at every moment one
-- row per sapped player.
scenario("sap_native_row_for_the_target", function()
    local ns = boot(nil)
    local rows, native = sapRows(ns), rowOf(ns, "sapTarget")
    local slot = native.container.slots.sapTarget
    check(native.rowKind == "aura" and native.container.unit == "target" and slot.filter == "HARMFUL|PLAYER"
        and native.kind == "sap" and native.order == 1, "an aura row on the target, the first of the aura rows")
    check(slot.candidate.includeSpellIDs[6770] and slot.candidate.includeSpellIDs[11297] and native:Live(),
        "every Sap rank, live")
    wow.showAura("target", 1784, nil)
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    local first = { guid = "Player-1-00000001", name = "Первый", player = true }
    local second = { guid = "Player-1-00000002", name = "Второй", player = true }
    sapTarget(first, false)
    cast(11297)
    check(sapShown(ns) == "", "the aura has not landed yet: no row twice, the slot's hides already")
    wow.showAura("target", 11297, "HARMFUL")
    check(sapShown(ns) == "sapTarget", "the target's Sap: the client's row alone: " .. sapShown(ns))
    wow.advance(5)
    check(sapShown(ns) == "sapTarget", "and so it stays while the slot counts: " .. sapShown(ns))
    sapTarget(second, false)
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Первый 40", "another target: the first Sap's own row: "
        .. sapShown(ns) .. " " .. textOf(rows[1]))
    cast(11297)
    wow.showAura("target", 11297, "HARMFUL")
    check(sapShown(ns) == "sapTarget,sap1", "two Saps: the client's row for the target, the other's slot: " .. sapShown(ns))
    sapTarget(first, true)
    check(sapShown(ns) == "sapTarget,sap2" and textOf(rows[2]) == "Второй 45",
        "back to the first: its slot hides, the second's shows: " .. sapShown(ns))
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    sapTarget(nil, false)
    check(sapShown(ns) == "sap1,sap2", "in combat, no target: both slots, and the client's row is gone: " .. sapShown(ns))
    sapTarget(second, true)
    check(sapShown(ns) == "sapTarget,sap1", "in combat, the second: " .. sapShown(ns))
    wow.advance(1)
    check(sapShown(ns) == "sapTarget,sap1", "the ticker keeps it so: " .. sapShown(ns))
    sapTarget({ guid = wow.secret("guid"), name = "Х", player = true }, false)
    check(sapShown(ns) == "sap1,sap2", "a target with a secret GUID hides no slot: " .. sapShown(ns))
    check(wow.auraReads == reads, "no aura read while auras are secret")
    noErrors("with the client's row")
end)

-- In the game a mob sapped and targeted showed two rows in combat, the client's "Sap 32" and the slot's "Ice Thistle
-- Matriarch 31": the slot's row hung below the client's row, so in combat it was forbidden to the addon and could not
-- hide (and kept a dead timer). Now the slot's row hides and shows in combat as the target changes, its timer runs, and
-- the client's row never shares the screen with it for the same Sap.
scenario("sap_target_shows_once_in_combat", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    wow.showAura("target", 1784, nil)
    local matriarch = { guid = "Creature-0-1-2-3-4-5", name = "Ice Thistle Matriarch" }
    local wolf = { guid = "Creature-0-1-2-3-4-6", name = "Wolf" }
    sapTarget(matriarch, true)
    cast(11297)
    check(sapShown(ns) == "sapTarget", "the sapped target: the client's row alone: " .. sapShown(ns))
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(13)
    check(sapShown(ns) == "sapTarget", "in combat, still one row: " .. sapShown(ns))
    sapTarget(wolf, false)
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Ice Thistle Matriarch 32",
        "another target in combat: the slot's row, its timer on time: " .. sapShown(ns) .. " " .. textOf(rows[1]))
    wow.advance(1)
    sapTarget(matriarch, true)
    check(sapShown(ns) == "sapTarget", "back on the sapped mob in combat: the slot's row hides: " .. sapShown(ns))
    ns.ui.Theme.Set("tech")
    sapTarget(wolf, false)
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Ice Thistle Matriarch 31", "a theme switch in combat changes none of it")
    noErrors("in combat")
end)

-- In the game two mobs sapped showed one row: the client's row for the sapped target stayed empty, and the slot's row
-- of that target hid behind it. Out of combat the client's button reads, so a slot hides only behind a row that shows.
scenario("sap_slot_stays_while_the_client_row_is_empty", function()
    local ns = boot(nil)
    wow.showAura("target", 1784, nil)
    local matriarch = { guid = "Creature-0-1-2-3-4-5", name = "Ice Thistle Matriarch" }
    local patriarch = { guid = "Creature-0-1-2-3-4-7", name = "Ice Thistle Patriarch" }
    sapTarget(matriarch, false)
    cast(11297)
    wow.showAura("target", 11297, "HARMFUL")
    wow.advance(0.2)
    check(sapShown(ns) == "sapTarget", "the first Sap: the client's row alone: " .. sapShown(ns))
    sapTarget(patriarch, false)
    cast(11297)
    wow.advance(0.2)
    check(sapShown(ns) == "sap1,sap2", "the client's row stays empty: both slots show: " .. sapShown(ns))
    wow.showAura("target", 11297, "HARMFUL")
    wow.advance(0.2)
    check(sapShown(ns) == "sapTarget,sap1", "it fills: the slot hides behind it: " .. sapShown(ns))
    noErrors("an empty client row")
end)

-- The focus gets a client's row of its own, like the target: the exact time where Lua reads no aura, and the slot's row
-- of the focus hides behind it. With the focus on the target the focus's row is suppressed and the target's stays:
-- one row per Sap at every moment out of combat, and the list keeps its size, so no row jumps.
scenario("sap_native_row_for_the_focus", function()
    local ns = boot(nil)
    local rows, focus = sapRows(ns), rowOf(ns, "sapFocus")
    local slot = focus.container.slots.sapFocus
    check(focus.rowKind == "aura" and focus.container.unit == "focus" and slot.filter == "HARMFUL|PLAYER"
        and focus.kind == "sap" and focus.order == 2 and slot.candidate.includeSpellIDs[6770]
        and slot.candidate.includeSpellIDs[11297] and focus:Live(), "an aura row on the focus, every Sap rank, live")
    wow.showAura("target", 1784, nil)
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    local first = { guid = "Player-1-00000001", name = "Первый", player = true }
    local second = { guid = "Player-1-00000002", name = "Второй", player = true }
    local enabled = enabledRows(ns)
    sapTarget(first, false)
    cast(11297)
    wow.showAura("target", 11297, "HARMFUL")
    check(sapShown(ns) == "sapTarget", "the target's Sap: the client's row: " .. sapShown(ns))
    sapFocus(first, true)
    check(sapShown(ns) == "sapTarget" and not focus:Live() and not slot.enabled and focus.enabled,
        "focus on the target: the target's row alone, the focus's suppressed in place: " .. sapShown(ns))
    check(enabledRows(ns) == enabled, "the list keeps its rows")
    sapTarget(second, false)
    check(sapShown(ns) == "sapFocus" and focus:Live(), "another target: the focus's row, no slot's row: " .. sapShown(ns))
    wow.advance(5)
    check(sapShown(ns) == "sapFocus", "and so it stays while the slot counts: " .. sapShown(ns))
    sapFocus(nil, false)
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Первый 40", "no focus: the slot's own row: " .. sapShown(ns))
    sapFocus(first, true)
    check(sapShown(ns) == "sapFocus", "focus again: the slot's row hides: " .. sapShown(ns))
    cast(11297)
    wow.showAura("target", 11297, "HARMFUL")
    check(sapShown(ns) == "sapTarget,sapFocus", "two Saps, one on the target, one on the focus: " .. sapShown(ns))
    sapFocus(second, true)
    check(sapShown(ns) == "sapTarget,sap1" and textOf(rows[1]) == "Первый 40",
        "focus moved to the target: the target's row, the first Sap's slot: " .. sapShown(ns) .. " " .. textOf(rows[1]))
    sapTarget(first, true)
    check(sapShown(ns) == "sapTarget,sapFocus", "target and focus swapped: " .. sapShown(ns))
    check(enabledRows(ns) == enabled and wow.auraReads == reads, "no row moved, no aura read")
    noErrors("with the focus's row")
end)

-- In combat the client's slot does not change, as for the option: the focus's row follows the target after combat.
scenario("sap_focus_suppressed_after_combat", function()
    local ns = boot(nil)
    local focus = rowOf(ns, "sapFocus")
    wow.showAura("target", 1784, nil)
    local enemy = { guid = "Player-1-00000001", name = "Враг", player = true }
    sapTarget(enemy, true)
    cast(11297)
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    sapFocus(enemy, true)
    check(focus:Live() and sapShown(ns) == "sapTarget,sapFocus", "in combat the focus's row waits: " .. sapShown(ns))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not focus:Live() and sapShown(ns) == "sapTarget", "combat over: suppressed: " .. sapShown(ns))
    noErrors("suppressing after combat")
end)

-- Where Lua reads no aura, damage that breaks a Sap puts its target in combat. While a nameplate of the slot's target
-- is in sight and its combat flag reads, the flag turning on after it read off ends the slot as a break: sound, and
-- the DR window closes 18 s after the break. A secret flag, or a refused one, tells nothing.
scenario("sap_combat_flag_ends_a_broken_sap", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    local enemy = { guid = "Player-1-00000001", name = "Враг", player = true }
    wow.units.target = enemy
    cast(11297)
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    wow.units.nameplate2 = enemy
    wow.plates.nameplate2 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.advance(3)
    check(rows[1].shown and #wow.sounds == 0, "out of combat on its plate: kept")
    wow.inCombat.nameplate2 = true
    wow.advance(0.1)
    local broke = wow.now
    check(not rows[1].shown and #wow.sounds == 1, "in combat on its plate: broken, sound played")
    check(wow.liveTimers("sap") == 0, "ticker stopped")
    -- The window closes 18 s after the break, not 18 s after the estimate's end.
    wow.inCombat.nameplate2 = false
    wow.units.target = enemy
    wow.advance(17.8)
    cast(11297)
    check(textOf(rows[1]) == "Враг 22" and rows[1].bar.max == 22.5, "within 18 s of the break: half: " .. textOf(rows[1]))
    wow.advance(23)
    wow.advance(18.1)
    cast(11297)
    check(textOf(rows[1]) == "Враг 45", "18 s after that one ended: full: " .. textOf(rows[1]))
    -- A secret flag, or one the client refuses, leaves the estimate.
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    wow.advance(1.5)
    wow.inCombat.nameplate2 = wow.secret("combat")
    wow.advance(4.5)
    check(rows[1].shown and textOf(rows[1]) == "Враг 39", "a secret flag: the estimate runs: " .. textOf(rows[1]))
    wow.inCombat.nameplate2 = "throw"
    wow.advance(1)
    check(rows[1].shown and #wow.sounds == 2, "a refused flag: the same")
    wow.inCombat.nameplate2 = true
    wow.advance(0.1)
    check(not rows[1].shown and #wow.sounds == 3, "a flag that reads again in combat: broken")
    check(wow.auraReads == reads, "no aura read in the match")
    noErrors("with combat flags")
end)

-- A Sap lands only on a target out of combat, so a flag must read off before a flag reading on counts: a target whose
-- flag reads in combat first, say for a pet still fighting, keeps the estimate; so does a mob that is never seen calm.
-- The reading that decides comes a second after the cast: a client that flags the sapped target in combat as the Sap
-- lands must not end every slot at once.
scenario("sap_combat_flag_needs_calm_first", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.restrict("PvPMatch", true)
    local first = { guid = "Player-1-00000001", name = "Первый", player = true }
    wow.inCombat.target = true
    wow.units.target = first
    cast(11297)
    wow.advance(5)
    check(rows[1].shown and #wow.sounds == 0, "in combat at the cast: never counts")
    wow.inCombat.target = false
    wow.advance(1)
    wow.inCombat.target = true
    wow.advance(1)
    check(rows[1].shown and #wow.sounds == 0, "nor after it reads calm later: the first reading decided")
    -- A secret flag at the cast: the first one that reads decides.
    local second = { guid = "Player-1-00000002", name = "Второй", player = true }
    wow.inCombat.target = wow.secret("combat")
    wow.units.target = second
    cast(2070)
    wow.units.target = nil
    wow.units.nameplate7 = second
    wow.plates.nameplate7 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
    wow.inCombat.nameplate7 = true
    wow.advance(1)
    check(rows[2].shown and #wow.sounds == 0, "first read in combat: never counts")
    local third = { guid = "Player-1-00000003", name = "Третий", player = true }
    wow.inCombat.target = wow.secret("combat")
    wow.units.target = third
    cast(6770)
    wow.inCombat.target = false
    wow.advance(1.5)
    check(textOf(rows[1]) == "Третий 23", "the third Sap took the oldest slot: " .. textOf(rows[1]))
    wow.inCombat.target = true
    wow.advance(0.1)
    check(not rows[2].shown and textOf(rows[1]) ~= "Третий 23" and #wow.sounds == 1,
        "first read calm, then in combat: broken, the second Sap left in the first row: " .. textOf(rows[1]))
    -- Calm at the cast, in combat as the Sap lands: the reading after a second decides, and it says combat.
    local fourth = { guid = "Player-1-00000004", name = "Четвёртый", player = true }
    wow.inCombat.target = false
    wow.units.target = fourth
    cast(11297)
    wow.advance(0.2)
    wow.inCombat.target = true
    wow.advance(5)
    check(rows[2].shown and textOf(rows[2]):find("^Четвёртый ") and #wow.sounds == 1,
        "flagged in combat as the Sap lands: kept: " .. textOf(rows[2]))
    noErrors("guarding the combat flag")
end)

-- In battlegrounds the client hides enemy players' GUIDs (UnitGUID takes a UnitTokenPvPRestrictedForAddOns) but not
-- their names, so a player is known by the full name there: the slot starts, the target's and the focus's rows hide it,
-- and its nameplate's combat flag ends it.
scenario("sap_player_known_by_name_where_the_guid_is_secret", function()
    local ns = boot(nil)
    local rows = sapRows(ns)
    wow.restrict("PvPMatch", true)
    wow.showAura("target", 1784, nil)
    local enemy = { guid = wow.secret("guid"), name = "Враг", realm = "Forever", player = true }
    sapTarget(enemy, false)
    local printed = #wow.printed
    cast(11297)
    wow.showAura("target", 11297, "HARMFUL")
    check(#wow.printed == printed and sapShown(ns) == "sapTarget", "a slot by name, behind the target's row: "
        .. sapShown(ns))
    sapTarget(nil, false)
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Враг 45", "no target: the slot's row: " .. sapShown(ns))
    wow.unitComparisonSecret = true
    sapFocus({ guid = wow.secret("guid 2"), name = "Враг", realm = "Forever", player = true }, true)
    check(sapShown(ns) == "sapFocus", "the focus, the same player by name: the slot's row hides: " .. sapShown(ns))
    sapFocus(nil, false)
    wow.units.nameplate3 = { guid = wow.secret("guid 3"), name = "Враг", realm = "Forever", player = true }
    wow.plates.nameplate3 = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    wow.advance(1.5)
    check(rows[1].shown, "calm on its plate: kept")
    wow.inCombat.nameplate3 = true
    wow.advance(0.1)
    check(not rows[1].shown and #wow.sounds == 1, "in combat on its plate, found by name: broken")
    noErrors("with a secret GUID")
end)

-- The option turns the client's row for the target off and on; the slot's own row takes over and steps back. A change
-- in combat waits for its end.
scenario("sap_exact_target_option", function()
    local ns = boot(nil)
    local p = ns.platform
    local rows, native = sapRows(ns), rowOf(ns, "sapTarget")
    wow.showAura("target", 1784, nil)
    sapTarget({ guid = "Player-1-00000001", name = "Враг", player = true, auras = { [11297] = true } }, true)
    cast(11297)
    check(sapShown(ns) == "sapTarget", "on by default: the client's row: " .. sapShown(ns))
    p.SetOption("sap", "exactTarget", false)
    local focus = rowOf(ns, "sapFocus")
    check(not native:Live() and not native.container.slots.sapTarget.enabled and not native.enabled,
        "off: the client's slot off")
    check(not focus:Live() and not focus.enabled, "the focus's too")
    check(sapShown(ns) == "sap1" and textOf(rows[1]) == "Враг 45", "the slot's own row instead: " .. sapShown(ns))
    check(enabledCount(ns) == 10, "and two rows less in the list: the target's and the focus's")
    p.SetOption("sap", "exactTarget", true)
    check(native:Live() and sapShown(ns) == "sapTarget", "on again: " .. sapShown(ns))
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    p.SetOption("sap", "exactTarget", false)
    check(native:Live() and sapShown(ns) == "sapTarget", "in combat nothing changes: " .. sapShown(ns))
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not native:Live() and sapShown(ns) == "sap1", "after combat: off: " .. sapShown(ns))
    noErrors("toggling the client's row")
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
-- DR shows only in a battleground: the scenarios below that count start in one.
local function bootInBattleground()
    wow.instanceType = "pvp"
    return boot(nil)
end

local PLAYER = { guid = "Player-1-00000001", name = "Враг", player = true }

scenario("dr_levels", function()
    bootInBattleground()
    local stun, kidney = cellFor(1833), cellFor(408)
    check(stun and kidney and cellFor(6770) and cellFor(2094), "a cell per category")
    local row = stun.parent
    check(row.parent == UIParent and row._points[1][1] == "TOPLEFT" and row.shown, "row on the screen near the target frame")
    check(not stun.shown and not kidney.shown and wow.liveTimers("dr") == 0, "nothing and no ticker before a cast")
    retarget({ guid = "Player-1-00000001", name = "Враг", player = true })
    cast(1833)
    local text, tone = said(stun)
    check(stun.shown and text == "50%" and tone == "normal", "one Cheap Shot: next is 50%, in the normal tone")
    check(stun.icon.alphaFrom[1] == true and stun._points[1][4] == 0, "icon shown, first cell at the left")
    wow.advance(5)
    cast(1833)
    text, tone = said(stun)
    check(text == "25%" and tone == "warn", "two: 25%")
    wow.advance(5)
    cast(1833)
    text, tone = said(stun)
    check(text == "immune" and tone == "bad", "three: immune")
    wow.advance(5)
    cast(1833)
    cast(8643)
    check(said(stun) == "immune", "a cast on an immune target changes nothing")
    check(kidney.shown and said(kidney) == "50%" and kidney._points[1][4] == 40, "Kidney Shot apart from Cheap Shot, packed one column on")
    -- The third Cheap Shot lasts a quarter of 4 s, so the window closes 1 s + 18 s after it.
    wow.advance(13.9)
    check(stun.shown, "the window holds until 1 s + 18 s after the third Cheap Shot")
    wow.advance(0.6)
    check(not stun.shown and kidney.shown and kidney._points[1][4] == 0, "stun reset; Kidney Shot moves left")
    wow.advance(9.6)
    check(not kidney.shown and wow.liveTimers("dr") == 0, "Kidney Shot reset 6 s + 18 s after its cast; ticker stops")
    noErrors("counting levels")
end)

scenario("dr_npcs_and_targets", function()
    bootInBattleground()
    local incap, blind = cellFor(6770), cellFor(2094)
    retarget({ guid = "Creature-0-1-2-3-4-5", name = "Волк" })
    cast(1776)
    check(not incap.shown and wow.liveTimers("dr") == 0, "mobs are never counted")
    retarget(PLAYER)
    cast(1776)
    check(incap.shown and said(incap) == "50%", "Gouge on the first player")
    retarget({ guid = "Player-1-00000002", name = "Другой", player = true })
    check(not incap.shown, "another target, its own state")
    cast(2094)
    check(blind.shown and said(blind) == "50%", "Blind on the player")
    retarget(PLAYER)
    check(incap.shown and not blind.shown, "back to the first player: its state")
    cast(6770)
    check(said(incap) == "25%", "Sap after Gouge: one category")
    retarget(nil)
    check(not blind.shown and not incap.shown, "no target, nothing shown")
    noErrors("switching targets")
end)

scenario("dr_secret", function()
    bootInBattleground()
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
    retarget({ guid = wow.secret("guid 5"), name = "Волк" })
    cast(1776)
    check(not cellFor(6770).shown, "a mob's name is not unique: never a key")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    noErrors("with secret values")
end)

scenario("dr_nameplate", function()
    local ns = bootInBattleground()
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
        "on the target's plate, right of its health bar, on its bottom edge")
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
    check(overlay and overlay.shown and overlay.title.text == "Diminishing Returns", "unlocked: titled overlay on the screen row")
    noErrors("moving between anchors")
end)

scenario("dr_lifecycle", function()
    local ns = bootInBattleground()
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

-- Mobs have no DR, so in the open world the row is clutter: it shows, counts and offers its mover only in a
-- battleground, and follows every zone change, a loading screen's PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA.
local function moverOf(row) return h.overlayOf(row) end

scenario("dr_battlegrounds_only", function()
    local ns = boot(nil)
    local stun = cellFor(1833)
    local row = stun.parent
    ns.ui.anchors.SetLocked(false)
    local mover = moverOf(row)
    check(mover and mover.title.text == "Diminishing Returns", "the row is on the screen anchor")
    check(not row.shown and not mover:IsVisible(), "open world: no row, and no mover while unlocked")
    retarget(PLAYER)
    cast(1833)
    check(not stun.shown and wow.liveTimers("dr") == 0, "open world: a cast on a player is not counted")
    -- Into a battleground: the loading screen ends with PLAYER_ENTERING_WORLD.
    wow.instanceType = "pvp"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    check(row.shown and mover:IsVisible(), "battleground: the row and its mover")
    cast(1833)
    check(stun.shown and said(stun) == "50%", "battleground: counted")
    ns.ui.anchors.SetLocked(true)
    check(row.shown and not mover:IsVisible(), "locked: the row without a mover")
    ns.ui.anchors.SetLocked(false)
    -- Out of it: a zone change hides the row and its mover, and nothing more is counted.
    wow.instanceType = "none"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    check(not row.shown and not mover:IsVisible(), "left the battleground: hidden with its mover")
    cast(408)
    check(not cellFor(408).shown, "left the battleground: a Kidney Shot is not counted")
    for _, kind in ipairs({ "party", "raid", "scenario" }) do
        wow.instanceType = kind
        wow.fire("ZONE_CHANGED_NEW_AREA")
        check(not row.shown and not mover:IsVisible(), kind .. ": hidden")
    end
    -- Back in a battleground the state the tracker kept shows again, in combat too.
    wow.combat = true
    wow.instanceType = "pvp"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    check(row.shown and stun.shown, "battleground again, in combat: shown with its state")
    noErrors("in and out of battlegrounds")
end)

scenario("dr_nameplate_battlegrounds_only", function()
    local ns = boot(nil)
    local p = ns.platform
    local row = cellFor(1833).parent
    p.SetOption("dr", "anchor", "nameplate")
    retarget(PLAYER)
    wow.plates.nameplate2 = wow.platerPlate()
    wow.target = "nameplate2"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not row.shown, "open world: not on the target's plate")
    wow.instanceType = "pvp"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    local bar = wow.plates.nameplate2.unitFrame.healthBar
    check(row.shown and row.parent == wow.plates.nameplate2 and row._points[1][2] == bar,
        "battleground: on the target's plate")
    wow.instanceType = "none"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    check(not row.shown, "left the battleground: off the plate")
    wow.plates.nameplate5 = wow.blizzardPlate()
    wow.target = "nameplate5"
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not row.shown, "open world: a new target's plate does not show it")
    noErrors("on a plate in and out of battlegrounds")
end)

scenario("dr_removes_saved_mob_setting", function()
    local ns = boot({ version = 5, features = { dr = { npcs = true, anchor = "nameplate" } } })
    local db = RogueUIDB.features.dr
    check(db.npcs == nil and db.anchor == "nameplate", "drop the old switch and keep the position")
    ns.platform.SetOption("dr", "anchor", "screen")
    retarget(PLAYER)
    cast(1833)
    check(not cellFor(1833).parent.shown and wow.liveTimers("dr") == 0, "old opt-in cannot show or count outside PvP")
    noErrors("migrating DR")
end)

-- The client refreshes the target's container on UNIT_AURA only: a new target, or none, shows only because RogueUI
-- calls UpdateAllAuras on PLAYER_TARGET_CHANGED.
scenario("trackers_target_rows_follow_target_changes", function()
    local ns = boot(nil)
    local list = timers(ns)
    local rupture = list.containers.target.slots.rupture
    local markSlot = list.containers.target.slots.deathMark
    wow.showAura("target", 11275, "HARMFUL")
    wow.showAura("target", 1316709, "HARMFUL")
    check(rupture.button.shown and markSlot.button.shown, "Rupture and Death Mark on the target")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.changeUnit("target", {})
    check(not rupture.button.shown and not markSlot.button.shown, "target cleared in combat: both gone")
    wow.changeUnit("target", { [11275] = "HARMFUL" })
    check(rupture.button.shown and not markSlot.button.shown, "a new target with Rupture alone")
    noErrors("following the target")
end)
