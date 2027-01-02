-- Scenarios for the target's UNIT_COMBAT words (shared/platform/Strikes.lua) in Sap and Diminishing Returns: a Sap,
-- Gouge or stun the target's word says missed takes no Sap slot and steps no DR, and WOUND on a sapped target ends
-- its slot at once as a break. A secret word changes nothing.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local AVOIDED = { "MISS", "DODGE", "PARRY", "IMMUNE", "EVADE", "DEFLECT", "RESIST" }

local function rowOf(ns, key) return ns.ui.TimerList("timers").byKey[key] end
local function sapRows(ns) return { rowOf(ns, "sap1"), rowOf(ns, "sap2") } end
local function textOf(row) return tostring(row.name.text) .. " " .. tostring(row.time.text) end
local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. tostring(id), id) end
local function says(word, unit) wow.fire("UNIT_COMBAT", unit or "target", word, "", wow.secret("amount"), 1) end
local function retarget(unit)
    wow.units.target = unit
    wow.fire("PLAYER_TARGET_CHANGED")
end
-- The slots' own rows, without the client's row for the target, in a match, where only DR and words tell anything.
local function bootSlots()
    local ns = boot({ version = 2, theme = "blizzard", locked = true, features = {} })
    wow.restrict("PvPMatch", true)
    return ns
end
local function enemy(n) return { guid = "Player-1-0000000" .. n, name = "Враг" .. n, player = true } end

scenario("strikes_sap_that_missed_takes_no_slot", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    for i, word in ipairs(AVOIDED) do
        retarget(enemy(i))
        cast(11297)
        check(rows[1].shown, word .. ": the slot shows at the cast")
        wow.advance(0.1)
        says(word)
        check(not rows[1].shown and not rows[2].shown, word .. ": the Sap missed, no slot")
        -- Whole seconds from here, so the time left reads whole.
        wow.advance(0.9)
        cast(11297)
        check(textOf(rows[1]) == "Враг" .. i .. " 45", word .. ": no DR step, the next Sap is full: " .. textOf(rows[1]))
        wow.advance(1)
        cast(1776)
        says(word)
        wow.advance(1)
        cast(11297)
        check(textOf(rows[1]) == "Враг" .. i .. " 22", word .. ": a Gouge that missed steps no DR: " .. textOf(rows[1]))
        wow.advance(30)
    end
    check(#wow.sounds == 7, "only the Saps that landed rang when they ended: " .. #wow.sounds)

    -- The word may come first in the cast's own frame.
    retarget(enemy(8))
    says("IMMUNE")
    cast(11297)
    check(not rows[1].shown, "a word in the cast's frame before it: missed")
    cast(11297)
    check(rows[1].shown, "that word is spent: a second cast in the frame lands")
    -- Later than the window a word belongs to something else.
    wow.advance(1)
    cast(11297)
    wow.advance(0.2)
    says("DODGE")
    check(rows[1].shown and textOf(rows[1]) == "Враг8 22", "a word after the window: kept: " .. textOf(rows[1]))
    noErrors("with Saps that missed")
end)

-- A Sap that missed leaves what was there: the slot it refreshed, or the oldest slot it would have taken.
scenario("strikes_sap_that_missed_leaves_the_old_slots", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    retarget(enemy(1))
    cast(11297)
    wow.advance(5)
    cast(11297)
    says("PARRY")
    check(textOf(rows[1]) == "Враг1 40" and rows[1].bar.max == 45, "a missed re-Sap: the first Sap runs on: " .. textOf(rows[1]))
    wow.advance(1)
    cast(11297)
    check(textOf(rows[1]) == "Враг1 22", "and DR counts that first Sap alone: " .. textOf(rows[1]))
    retarget(enemy(2))
    cast(11297)
    retarget(enemy(3))
    wow.advance(1)
    cast(11297)
    check(textOf(rows[1]) == "Враг3 45", "a third target takes the oldest slot")
    says("RESIST")
    check(textOf(rows[1]) == "Враг1 21" and textOf(rows[2]) == "Враг2 44",
        "it missed: the oldest slot comes back: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    check(#wow.sounds == 0, "nothing rang")
    noErrors("restoring slots")
end)

-- On the owner's screen two Saps counted down without the talent that allows two (2027-01-02).
scenario("sap_one_row_without_quick_getaway", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    wow.talents = { { 14165, 3 }, { 1310728, 0 } }
    retarget(enemy(1))
    cast(11297)
    wow.advance(5)
    retarget(enemy(2))
    cast(11297)
    check(textOf(rows[1]) == "Враг2 45" and not rows[2].shown, "the second Sap wakes the first: " .. textOf(rows[1]))
    says("RESIST")
    check(textOf(rows[1]) == "Враг1 40" and not rows[2].shown, "it missed: the first runs on: " .. textOf(rows[1]))
    wow.advance(1)
    cast(11297)
    wow.advance(19)
    retarget(enemy(1))
    cast(11297)
    check(textOf(rows[1]) == "Враг1 45", "DR of the first counts from the Sap that woke him: " .. textOf(rows[1]))
    wow.talents = { { 1310728, 1 } }
    retarget(enemy(3))
    cast(11297)
    check(textOf(rows[1]) == "Враг1 45" and textOf(rows[2]) == "Враг3 45", "one point in the talent: two rows")
    check(#wow.sounds == 0, "nothing rang")
    noErrors("with the talent and without")
end)

-- Words that cannot be pinned on the cast change nothing: a secret word, a word of another unit, a word of the next
-- target, and words that are no miss.
scenario("strikes_words_that_say_nothing", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    retarget(enemy(1))
    cast(11297)
    says(wow.secret("word"))
    says("DODGE", "player")
    says("HEAL")
    says("BLOCK")
    check(rows[1].shown and textOf(rows[1]) == "Враг1 45", "a secret word, the player's dodge, a heal, a block: kept")
    cast(11297)
    retarget(enemy(2))
    says("DODGE")
    check(textOf(rows[1]) == "Враг1 22", "the next target's dodge: the Sap on the first stands: " .. textOf(rows[1]))
    noErrors("with words that say nothing")
end)

-- Damage on the sapped target breaks the Sap: WOUND ends its slot at once, and the DR window closes 18 s after it.
scenario("strikes_wound_breaks_the_sap", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    retarget(enemy(1))
    cast(11297)
    retarget(enemy(2))
    cast(6770)
    wow.advance(3)
    says("WOUND")
    check(rows[1].shown and not rows[2].shown and #wow.sounds == 1, "the target's slot ended, sound played")
    check(textOf(rows[1]) == "Враг1 42", "the other Sap runs on: " .. textOf(rows[1]))
    retarget(enemy(1))
    says(wow.secret("word"))
    check(rows[1].shown, "a secret word: kept")
    says("WOUND", "nameplate1")
    check(rows[1].shown, "a plate's word: the target only")
    says("WOUND")
    check(not rows[1].shown and #wow.sounds == 2, "a wound on the first: gone")
    wow.advance(17.9)
    cast(11297)
    check(textOf(rows[1]) == "Враг1 22", "within 18 s of the break: half: " .. textOf(rows[1]))
    wow.advance(5)
    says("WOUND")
    wow.advance(18.1)
    cast(11297)
    check(textOf(rows[1]) == "Враг1 45", "18 s after that break: full: " .. textOf(rows[1]))
    check(wow.liveTimers("sap") == 1, "one ticker")
    noErrors("with wounds")
end)

-- A wound that comes before a miss in the cast's window: the Sap never landed, so the wound breaks nothing of it, and
-- the slot it took comes back.
scenario("strikes_wound_then_miss_keeps_the_old_slots", function()
    local ns = bootSlots()
    local rows = sapRows(ns)
    retarget(enemy(1))
    cast(11297)
    retarget(enemy(2))
    wow.advance(1)
    cast(11297)
    retarget(enemy(3))
    wow.advance(1)
    cast(11297)
    check(textOf(rows[1]) == "Враг3 45", "a third target takes the oldest slot")
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.05)
    says("MISS")
    wow.advance(0.9)
    check(textOf(rows[1]) == "Враг1 42" and textOf(rows[2]) == "Враг2 43",
        "it missed: both old slots run on: " .. textOf(rows[1]) .. " / " .. textOf(rows[2]))
    check(#wow.sounds == 0, "nothing rang: " .. #wow.sounds)
    -- With no miss the wound breaks the new Sap, which took the oldest slot for good.
    cast(11297)
    check(textOf(rows[1]) == "Враг3 45", "no DR from the Sap that missed: " .. textOf(rows[1]))
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.95)
    check(textOf(rows[1]) == "Враг2 42" and not rows[2].shown and #wow.sounds == 1,
        "a wound with no miss: the new Sap broke and rang: " .. textOf(rows[1]) .. ", " .. #wow.sounds)
    cast(11297)
    check(textOf(rows[2]) == "Враг3 22", "the broken Sap counts for DR: " .. textOf(rows[2]))
    noErrors("with a wound before a miss")
end)

scenario("strikes_miss_at_window_end_restores_both_slots", function()
    local rows = sapRows(bootSlots())
    retarget(enemy(1))
    cast(11297)
    wow.advance(1)
    retarget(enemy(2))
    cast(11297)
    wow.advance(1)
    retarget(enemy(3))
    cast(11297)
    check(textOf(rows[1]) == "Враг3 45", "the third Sap took the oldest slot")
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.1)
    says("MISS")
    wow.advance(0.85)
    check(rows[1].shown and rows[2].shown and textOf(rows[1]) == "Враг1 42" and textOf(rows[2]) == "Враг2 43",
        "a miss at exactly 150 ms restores both old Saps")
    check(#wow.sounds == 0, "no break sound at the boundary")
    noErrors("with a miss at the window end")
end)

-- GetTime() is a float: a miss exactly at the deadline must count whatever the clock read when the cast came.
for _, start in ipairs({ 0.05, 0.1, 0.2, 0.3, 0.7 }) do
    scenario("strikes_miss_at_window_end_after_" .. start, function()
        local rows = sapRows(bootSlots())
        wow.advance(start)
        retarget(enemy(1))
        cast(11297)
        wow.advance(1)
        retarget(enemy(2))
        cast(11297)
        wow.advance(1)
        retarget(enemy(3))
        cast(11297)
        wow.advance(0.05)
        says("WOUND")
        wow.advance(0.1)
        says("MISS")
        wow.advance(0.85)
        check(rows[1].shown and rows[2].shown, "a miss at exactly 150 ms restores both old Saps")
        check(#wow.sounds == 0, "no break sound at the boundary")
        noErrors("with a miss at the window end")
    end)
end

scenario("strikes_wound_waits_for_the_newer_cast", function()
    local rows = sapRows(bootSlots())
    retarget(enemy(1))
    cast(1776)
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.05)
    cast(11297)
    wow.advance(0.1)
    check(rows[1].shown and #wow.sounds == 0, "Gouge settled but the Sap can still miss")
    says("MISS")
    wow.advance(1)
    check(not rows[1].shown and #wow.sounds == 0, "the newer Sap missed without a break")
    cast(11297)
    check(textOf(rows[1]) == "Враг1 22", "only Gouge counted for DR")
    noErrors("with overlapping cast windows")
end)

-- Diminishing Returns ----------------------------------------------------------------------------------------------
-- The cell of spellID's category in the target's row, which these scenarios keep on the screen.
local function cellFor(spellID)
    h.ns.platform.SetOption("dr", "anchor", "screen")
    for _, f in ipairs(wow.all()) do
        local icon = rawget(f, "icon")
        if type(icon) == "table" and rawget(f, "label") and rawget(icon, "alphaFrom") and icon.icon.texture == 100000 + spellID then
            return f
        end
    end
end
local function said(cell) return cell.shown and cell.label.text.text or "hidden" end

scenario("strikes_dr_counts_no_miss", function()
    wow.instanceType = "pvp"
    boot(nil)
    local stun, kidney, blind = cellFor(1833), cellFor(408), cellFor(2094)
    retarget(enemy(1))
    for _, word in ipairs(AVOIDED) do
        cast(1833)
        wow.advance(0.05)
        says(word)
        check(said(stun) == "hidden", word .. ": a Cheap Shot that missed counts nothing")
        wow.advance(1)
    end
    cast(408)
    wow.advance(1)
    cast(408)
    check(said(kidney) == "25%", "two Kidney Shots: 25%")
    wow.advance(0.1)
    says("DODGE")
    check(said(kidney) == "50%", "the second missed: back to one, 50%")
    wow.advance(0.1)
    says("DODGE")
    check(said(kidney) == "50%", "a later word undoes nothing more")
    wow.advance(1)
    cast(2094)
    says(wow.secret("word"))
    check(said(blind) == "50%", "a secret word: the Blind counts, as before")
    noErrors("with misses")
end)

-- A wound that breaks a Sap breaks it for DR as Sap sees it: the window closes 18 s after the wound, and a later Sap
-- gets the share both agree on. A wound before a miss counts nothing.
scenario("strikes_dr_sees_the_wound_sap_sees", function()
    wow.instanceType = "pvp"
    local ns = bootSlots()
    local rows = sapRows(ns)
    local incap = cellFor(6770)
    retarget(enemy(1))
    cast(11297)
    check(said(incap) == "50%", "a Sap: 50%")
    wow.advance(2)
    says("WOUND")
    check(not rows[1].shown, "the wound broke the Sap")
    wow.advance(17.5)
    check(said(incap) == "50%", "within 18 s of the break: 50%")
    wow.advance(1)
    check(said(incap) == "hidden", "18 s after the break: the window closed")
    cast(11297)
    check(textOf(rows[1]) == "Враг1 45" and said(incap) == "50%",
        "the next Sap: full, and DR agrees: " .. textOf(rows[1]) .. ", " .. said(incap))
    -- The wound does not shorten a Sap cast after it.
    wow.advance(3)
    says("WOUND")
    wow.advance(1)
    cast(11297)
    check(textOf(rows[1]) == "Враг1 22" and said(incap) == "25%", "a Sap after the wound: half, 25%")
    wow.advance(30)
    check(textOf(rows[1]) == "Враг1 0" or not rows[1].shown, "it ran out")
    check(said(incap) == "25%", "its window runs 18 s past its own end: " .. said(incap))

    retarget(enemy(2))
    cast(11297)
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.05)
    says("DODGE")
    wow.advance(1)
    check(said(incap) == "hidden" and not rows[1].shown, "a wound before a miss: nothing counted")
    noErrors("with wounds in DR")
end)

scenario("strikes_queued_wound_spares_a_later_sap", function()
    wow.instanceType = "pvp"
    local rows = sapRows(bootSlots())
    local incap = cellFor(6770)
    retarget(enemy(1))
    cast(1776)
    wow.advance(0.05)
    says("WOUND")
    wow.advance(0.05)
    cast(11297)
    wow.advance(19)
    check(rows[1].shown and #wow.sounds == 0, "damage before Sap cannot break its slot")
    check(said(incap) == "25%", "the later Sap keeps its own DR window: " .. said(incap))
    noErrors("with a wound queued before Sap")
end)
