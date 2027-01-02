-- Scenarios for features/dr: the DR of your own control on every enemy player, under their nameplates, under the
-- target's alone or for the target on the screen; levels, the seconds to the reset, IMMUNE answers, and players only,
-- wherever they are.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end
local function says(word) wow.fire("UNIT_COMBAT", "target", word, "", wow.secret("amount"), 1) end
local function retarget(unit)
    wow.units.target = unit
    wow.fire("PLAYER_TARGET_CHANGED")
end
local function enemy(n, name)
    return { guid = "Player-1-0000000" .. n, name = name or ("Враг" .. n), player = true }
end
local MOB = { guid = "Creature-0-1-2-3-4-5", name = "Волк" }

-- What a cell says: its level, the seconds to the reset, the tone of its edge and whether its icon is crossed out.
local function said(cell)
    if not cell.shown then return "hidden" end
    return ("%s %s %s%s"):format(cell.label.text.text, cell.time.text.text, cell.edge.tone,
        cell.icon.cross.shown and " crossed" or "")
end
-- The DR row shown under plate, or nil.
local function rowOn(plate)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "cells") and f.parent == plate and f.shown then return f end
    end
end
local function shownRows()
    local n = 0
    for _, f in ipairs(wow.all()) do
        if rawget(f, "cells") and f.shown then n = n + 1 end
    end
    return n
end
-- A plate for unit on token, as the client adds it.
local function plateFor(token, unit, make)
    wow.units[token] = unit
    wow.plates[token] = (make or wow.blizzardPlate)()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    return wow.plates[token]
end
-- Whether row stands left of plate's health bar, next to it, as tall as an icon so the icons sit level with the bar,
-- and Sap Helper's slot stands past it, so an empty slot leaves no gap (2026-12-21).
local function besideSap(row, plate)
    local point = row._points[1]
    if not (point and point[1] == "RIGHT" and point[3] == "LEFT" and point[2] ~= nil) then return false end
    if point[2].parent == plate or row.height ~= 22 then return false end
    for _, f in ipairs(wow.all()) do
        local p = f._points and f._points[1]
        if f.parent == plate and f ~= row and p and p[2] == row and p[1] == "RIGHT" then return true end
    end
    return false
end
-- Ultimate Rogue UI with the DR row of the target on the screen.
local function bootOnScreen()
    local ns = boot(nil)
    ns.platform.SetOption("dr", "anchor", "screen")
    return ns, h.screenFrame("Diminishing Returns")
end

scenario("dr_levels_and_reset_time", function()
    local _, row = bootOnScreen()
    local stun, kidney = row.cells.stun, row.cells.kidneyShot
    check(row.shown and row._points[1][1] == "TOPLEFT", "the target's row on the screen")
    check(not stun.shown and wow.liveTimers("dr") == 0, "nothing and no ticker before a cast")
    retarget(enemy(1))
    cast(1833)
    -- Cheap Shot lasts 4 s, and the window closes 18 s after it ends.
    check(said(stun) == "50% 22 normal" and stun.label.tone == "normal", "one Cheap Shot: 50%, 22 s: " .. said(stun))
    check(stun.icon.alphaFrom[1] == true and stun._points[1][4] == 0, "icon shown, first cell at the left")
    wow.advance(5)
    check(said(stun) == "50% 17 normal", "the seconds count down: " .. said(stun))
    cast(1833)
    check(said(stun) == "25% 20 warn" and stun.label.tone == "warn", "two: 25%, half of 4 s plus 18: " .. said(stun))
    wow.advance(5)
    cast(1833)
    check(said(stun) == "0% 19 bad crossed", "three: immune, crossed out: " .. said(stun))
    wow.advance(5)
    cast(1833)
    cast(8643)
    check(said(stun) == "0% 14 bad crossed", "a cast on an immune target changes nothing: " .. said(stun))
    check(said(kidney) == "50% 24 normal" and kidney._points[1][4] == 28,
        "Kidney Shot apart from Cheap Shot, one column on: " .. said(kidney))
    wow.advance(13.9)
    check(said(stun) == "0% 1 bad crossed", "the last tenth still counts a second: " .. said(stun))
    wow.advance(0.6)
    check(not stun.shown and kidney.shown and kidney._points[1][4] == 0, "stun reset; Kidney Shot moves left")
    wow.advance(9.6)
    check(not kidney.shown and wow.liveTimers("dr") == 0, "Kidney Shot reset 6 s + 18 s after its cast; ticker stops")
    noErrors("counting levels")
end)

-- By default every enemy player you controlled carries his DR left of his plate's health bar, past the Sap mark, where
-- the owner wanted it (2026-12-21), as wide as its cells, and
-- keeps it while you target another. Mobs never get a row; a plate that leaves takes its row along, and the enemy's
-- next plate shows his DR again.
scenario("dr_every_enemy_plate", function()
    local ns = boot(nil)
    check(UltimateRogueUIDB.features.dr.anchor == "plates", "under every enemy's plate by default")
    local first = plateFor("nameplate1", enemy(1), wow.platerPlate)
    local second = plateFor("nameplate2", enemy(2))
    local wolf = plateFor("nameplate3", MOB)
    check(shownRows() == 0, "no DR, no row")
    wow.target = "nameplate1"
    retarget(enemy(1))
    cast(1833)
    local a = rowOn(first)
    check(a and said(a.cells.stun) == "50% 22 normal", "a Cheap Shot shows under the first enemy's plate")
    check(besideSap(a, first) and a.width == 22, "left of the plate next to the bar, the Sap slot past it, one icon wide")
    check(not rowOn(second) and shownRows() == 1, "nothing under the other enemy, and no row on the screen")
    retarget(enemy(2))
    cast(2094)
    cast(1776)
    local b = rowOn(second)
    check(b and said(b.cells.disorient) == "50% 28 normal" and said(b.cells.incapacitate) == "50% 24 normal"
        and b.width == 50, "Blind and Gouge under the second enemy's plate, two cells wide")
    check(rowOn(first) == a and a.cells.stun.shown, "the first keeps his row while you target another")
    retarget(MOB)
    cast(1776)
    check(not rowOn(wolf), "mobs have no DR")
    wow.plates.nameplate1 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not a.shown and rowOn(second) == b, "the first enemy's plate left: his row went")
    local again = plateFor("nameplate5", enemy(1))
    check(rowOn(again) and said(rowOn(again).cells.stun) == "50% 22 normal", "his next plate shows his DR again")
    ns.platform.SetOption("dr", "anchor", "nameplate")
    check(not rowOn(again) and not rowOn(second), "under the target's plate only: the others go")
    ns.platform.SetOption("dr", "anchor", "plates")
    check(rowOn(again) and rowOn(second), "and come back")
    wow.advance(30)
    check(shownRows() == 0 and wow.liveTimers("dr") == 0, "every window closed: no row, no ticker")
    noErrors("on every enemy's plate")
end)

-- Under every enemy's plate, a target with no plate, as with enemy plates off or out of plate range, shows his row on
-- the screen at its saved place, in combat too, until his plate comes; then the row stands under the plate alone.
scenario("dr_target_without_a_plate_on_the_screen", function()
    boot(nil)
    local row = h.screenFrame("Diminishing Returns")
    check(row and row.parent == UIParent and row._points[1][1] == "TOPLEFT", "the target's row has its place on the screen")
    wow.combat = true
    retarget(enemy(1))
    cast(1833)
    check(row.shown and said(row.cells.stun) == "50% 22 normal", "no plate: the target's DR on the screen, in combat")
    check(row.width == 112, "four columns wide, as on the screen")
    wow.target = "nameplate1"
    local plate = plateFor("nameplate1", enemy(1))
    check(rowOn(plate) and not row.shown, "his plate came: the row under it, none on the screen")
    wow.target = nil
    wow.plates.nameplate1 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(row.shown and row.cells.stun.shown, "his plate went: on the screen again")
    retarget(nil)
    check(not row.cells.stun.shown, "no target: nothing on the screen")
    noErrors("with a target without a plate")
end)

-- Under every enemy's plate, a target whose plate refuses the row, as a forbidden one does, shows his DR on the screen.
scenario("dr_target_plate_refuses_the_row", function()
    boot(nil)
    local row = h.screenFrame("Diminishing Returns")
    wow.target = "nameplate1"
    plateFor("nameplate1", enemy(1), wow.forbiddenPlate)
    retarget(enemy(1))
    cast(1833)
    check(row.shown and said(row.cells.stun) == "50% 22 normal", "the plate took no row: the DR on the screen")
    check(shownRows() == 1, "one row only")
    noErrors("with a plate that refuses the row")
end)

-- An IMMUNE answer with two controls in the window: a control you never saw, a teammate's, made the enemy immune.
-- With one in the window it is a shield such as Divine Shield, and the cast counts nothing, as any miss.
scenario("dr_immune_answer", function()
    local _, row = bootOnScreen()
    local kidney, incap = row.cells.kidneyShot, row.cells.incapacitate
    retarget(enemy(1))
    cast(408)
    wow.advance(1)
    cast(408)
    wow.advance(1)
    cast(408)
    says("IMMUNE")
    check(said(kidney) == "0% 20 bad crossed", "two Kidney Shots, the third answered IMMUNE: immune: " .. said(kidney))
    wow.advance(1)
    cast(1776)
    says("IMMUNE")
    check(not incap.shown, "IMMUNE on a first Gouge: a shield, nothing counted")
    cast(1776)
    wow.advance(1)
    cast(1776)
    says("IMMUNE")
    check(said(incap) == "50% 23 normal", "IMMUNE with one Gouge in the window: a shield too: " .. said(incap))
    cast(1776)
    wow.advance(0.05)
    says("PARRY")
    check(said(incap) == "50% 23 normal", "a parried Gouge counts nothing either: " .. said(incap))
    noErrors("with IMMUNE answers")
end)

-- DR counts wherever an enemy player is: in the open world and in duels as in a battleground.
-- Without Quick Getaway a second Sap wakes the first enemy, so his window closes 18 seconds after it, on a mob too; a
-- Sap that missed wakes nobody.
scenario("dr_second_sap_wakes_the_first", function()
    wow.talents = { { 1310728, 0 } }
    local _, row = bootOnScreen()
    retarget(enemy(1))
    cast(11297)
    wow.advance(5)
    retarget(MOB)
    cast(11297)
    says("RESIST")
    retarget(enemy(1))
    local function seconds() return tonumber(row.cells.incapacitate.time.text.text) end
    local whole = seconds()
    check(whole and whole > 50, "missed: the first Sap runs on: " .. tostring(whole))
    retarget(MOB)
    cast(11297)
    retarget(enemy(1))
    check(seconds() == 18, "landed on a mob: the first woke now: " .. tostring(seconds()))
    wow.advance(19)
    check(not row.cells.incapacitate.shown, "his window closed")
    wow.talents = { { 1310728, 2 } }
    cast(11297)
    retarget(enemy(2))
    cast(11297)
    retarget(enemy(1))
    check(seconds() == 63, "with the talent both run: " .. tostring(seconds()))
    noErrors("one Sap at a time")
end)

scenario("dr_open_world_and_duels", function()
    local _, row = bootOnScreen()
    check(row.shown, "open world: the row on the screen")
    retarget(enemy(1))
    cast(1833)
    check(said(row.cells.stun) == "50% 22 normal", "open world: counted")
    wow.instanceType = "pvp"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    cast(2094)
    check(said(row.cells.disorient) == "50% 28 normal", "battleground: counted")
    noErrors("in the open world")
end)

scenario("dr_npcs_and_targets", function()
    local _, row = bootOnScreen()
    local incap, blind = row.cells.incapacitate, row.cells.disorient
    retarget(MOB)
    cast(1776)
    check(not incap.shown and wow.liveTimers("dr") == 0, "mobs are never counted")
    retarget(enemy(1))
    cast(1776)
    check(incap.shown and incap.label.text.text == "50%", "Gouge on the first player")
    retarget(enemy(2))
    check(not incap.shown, "another target, its own state")
    cast(2094)
    check(blind.shown, "Blind on the player")
    retarget(enemy(1))
    check(incap.shown and not blind.shown, "back to the first player: its state")
    cast(6770)
    check(incap.label.text.text == "25%", "Sap after Gouge: one category")
    retarget(nil)
    check(not blind.shown and not incap.shown, "no target, nothing shown")
    noErrors("switching targets")
end)

scenario("dr_secret", function()
    local _, row = bootOnScreen()
    local stun, kidney = row.cells.stun, row.cells.kidneyShot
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
    check(not row.cells.incapacitate.shown, "a mob's name is not unique: never a key")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s", wow.secret("spellID"))
    says(wow.secret("word"))
    noErrors("with secret values")
end)

-- Under the target's plate only: the row follows the target from plate to plate, in combat too.
scenario("dr_target_nameplate", function()
    local ns = boot(nil)
    local p = ns.platform
    p.SetOption("dr", "anchor", "screen")
    local row = h.screenFrame("Diminishing Returns")
    retarget(enemy(1))
    cast(1833)
    p.SetOption("dr", "anchor", "nameplate")
    check(not row.shown, "target without a plate: hidden")
    wow.target = "nameplate2"
    local plate = plateFor("nameplate2", enemy(1))
    check(row.shown and row.parent == plate and besideSap(row, plate) and row.width == 22,
        "on the target's plate, next to the bar, the Sap slot past it")
    check(row.cells.stun.shown and shownRows() == 1, "with the target's state, and no other row")
    wow.combat = true
    wow.target = nil
    retarget(enemy(2))
    check(not row.shown, "a new target without a plate: hidden, in combat too")
    wow.target = "nameplate5"
    local next = plateFor("nameplate5", enemy(2))
    check(row.shown and row.parent == next and not row.cells.stun.shown, "follows the new plate, no state there")
    cast(1833)
    check(row.cells.stun.shown, "counts in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    p.SetOption("dr", "anchor", "screen")
    check(row.parent == UIParent and row.shown and row._points[1][1] == "TOPLEFT" and row.width == 112,
        "back on the screen, four columns wide")
    ns.ui.anchors.SetLocked(false)
    local overlay = h.overlayOf(row)
    check(overlay and overlay.shown and overlay.title.text == "Diminishing Returns", "unlocked: titled overlay on the screen row")
    p.SetOption("dr", "anchor", "plates")
    check(not row.shown and not overlay:IsVisible(), "under every plate: the screen row and its mover go")
    noErrors("moving between anchors")
end)

scenario("dr_lifecycle", function()
    local ns, row = bootOnScreen()
    local p = ns.platform
    local stun = row.cells.stun
    retarget(enemy(1))
    cast(1833)
    p.SetEnabled("dr", false)
    check(not row.shown and wow.liveTimers("dr") == 0, "disabled: hidden, ticker stopped")
    cast(1833)
    p.SetEnabled("dr", true)
    check(row.shown and not stun.shown, "re-enabled with a clean slate")
    cast(1833)
    check(stun.shown and stun.label.text.text == "50%", "counts again")
    wow.combat = true
    p.SetEnabled("dr", false)
    check(not row.shown and wow.liveTimers("dr") == 0, "disabled in combat at once")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(not row.shown and wow.liveTimers("dr") == 0, "still off after combat")
    local rows = 0
    for _, f in ipairs(wow.all()) do if rawget(f, "cells") then rows = rows + 1 end end
    check(rows == 1, "the target's row built once, got " .. rows)
    noErrors("in the lifecycle")
end)

-- Version 18 moves the old default, the target's row on the screen, under every enemy's plate; a row kept under the
-- target's plate stays. Version 6 still drops the old mob switch.
scenario("dr_migrations", function()
    boot({ version = 17, features = { dr = { anchor = "screen" } } })
    check(UltimateRogueUIDB.features.dr.anchor == "plates", "the old default screen row: under every plate")
    boot({ version = 17, features = { dr = { anchor = "nameplate" } } })
    check(UltimateRogueUIDB.features.dr.anchor == "nameplate", "under the target's plate: kept")
    boot({ version = 5, features = { dr = { npcs = true, anchor = "nameplate" } } })
    local db = UltimateRogueUIDB.features.dr
    check(db.npcs == nil and db.anchor == "nameplate", "the old mob switch dropped, the position kept")
    noErrors("migrating DR")
end)

-- /uri probe reports what DR leans on: how player plates are keyed, and whether a teammate's control could ever reach
-- Lua, by the client's DR event or a party or raid member's cast, each shape once.
scenario("dr_probe_lines", function()
    boot(nil)
    plateFor("nameplate1", enemy(1))
    plateFor("nameplate2", { guid = wow.secret("guid"), name = "Другой", player = true })
    plateFor("nameplate3", MOB)
    SlashCmdList.ULTIMATEROGUEUI("probe")
    local found
    for _, line in ipairs(UltimateRogueUIDB.probe.rest) do
        if line:find("^DR knows player plates by") then found = line end
    end
    check(found == "DR knows player plates by: GUID 1, name 1, none 0", "plates by key: " .. tostring(found))
    wow.fire("UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED", "nameplate1", wow.secret("info"))
    wow.fire("UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED", "nameplate4", wow.secret("info"))
    wow.fire("UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED", "target",
        { category = 2, startTime = 10, duration = 18, showCountdown = true, isImmune = wow.secret("immune") })
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "party2", "Cast-1", wow.secret("spellID"))
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "raid7", "Cast-2", 118)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate1", "Cast-3", 118)
    local lines = table.concat(UltimateRogueUIDB.probe.events, " | ")
    check(lines == "UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED(nameplate, info secret) | "
        .. "UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED(target, n, n, n, true, secret) | "
        .. "group cast party spellID secret | group cast raid spellID readable", "the shapes once each: " .. lines)
    noErrors("probing DR")
end)
