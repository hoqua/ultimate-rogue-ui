-- Scenarios for the combat cues of features/resources: the sounds when the Riposte cue lights, when Kick is ready again
-- during a cast and when the combo points fill, the flash of a point a builder wasted, and the global cooldown on the
-- energy bar.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local RIPOSTE, KICK, SINISTER, EVISCERATE, GCD = 14251, 1766, 1752, 2098, 61304
local BELL = 566558

local function heard() return #wow.sounds end
local function setCombo(points)
    wow.combo = points
    wow.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end
-- The hidden Cooldown that runs Kick's own cooldown: the one Cooldown with an OnCooldownDone.
local function kickTracker()
    local found
    for _, f in ipairs(wow.all()) do
        if f.objType == "Cooldown" and f.scripts.OnCooldownDone then
            check(not found, "one Kick tracker")
            found = f
        end
    end
    return found
end
local function lastCall(obj, name)
    for i = #obj.calls, 1, -1 do
        if obj.calls[i][1] == name then return obj.calls[i] end
    end
end
-- The two pips rows: under the character, then on the target's plate.
local function pipsRows()
    local list = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "pips") and rawget(f, "spacing") then list[#list + 1] = f end
    end
    check(#list == 2, "two pips rows")
    return list
end
-- How often each row's waste flash played, summed over its pips.
local function flashes(row)
    local n = 0
    for _, pip in ipairs(row.pips) do
        local part = rawget(pip, "waste")
        if part then n = n + (part.play.plays or 0) end
    end
    return n
end
local function energyBar()
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") == "energy" and rawget(f, "status") then return f end
    end
end

-- The Riposte cue's sound rings once as the cue lights from a plain answer: not while it stays lit, not for a secret
-- answer the client weighs, not by default and not while the cue is off.
scenario("resources_riposte_sound", function()
    local ns = boot(nil)
    wow.known[RIPOSTE] = true
    wow.fire("SPELLS_CHANGED")
    local function usable(state)
        wow.usable[RIPOSTE] = state
        wow.fire("SPELL_UPDATE_USABLE")
    end
    usable(true)
    usable(nil)
    check(heard() == 0, "no sound by default")
    ns.platform.SetOption("resources", "riposteSound", "bell")
    wow.sounds = {}
    usable(true)
    check(heard() == 1 and wow.sounds[1].file == BELL and wow.sounds[1].channel == "Master", "the cue lights: the bell")
    usable("noPower")
    usable(true)
    check(heard() == 1, "still lit: no second ring")
    usable(nil)
    usable("noPower")
    check(heard() == 2, "lit again after it went out, short of energy too: rings again")
    usable(nil)
    usable("secret")
    check(heard() == 2, "a secret answer: the client lights it, Lua cannot tell, no ring")
    usable(nil)
    ns.platform.SetOption("resources", "riposte", false)
    usable(true)
    check(heard() == 2, "the cue off: silent")
    noErrors("Riposte sound")
end)

-- Kick ready: Kick's own cooldown runs on a hidden Cooldown; when it ends during an attackable target's cast that Kick can
-- stop, the sound rings once, whether the client's OnCooldownDone or the next cooldown update tells it first.
scenario("resources_kick_ready_sound", function()
    local ns = boot(nil)
    wow.known[KICK] = true
    wow.fire("SPELLS_CHANGED")
    local tracker = kickTracker()
    check(tracker and tracker.alpha == 0, "a hidden Kick tracker")
    wow.units.target = { guid = "Creature-1", name = "Defias Mystic" }
    wow.casts.target = {}
    wow.fire("UNIT_SPELLCAST_START", "target")
    local function kicked()
        wow.cooldowns[KICK] = { start = wow.now, duration = 10 }
        wow.fire("SPELL_UPDATE_COOLDOWN")
    end
    local function done() tracker.scripts.OnCooldownDone(tracker) end
    kicked()
    local call = lastCall(tracker, "SetCooldownFromDurationObject")
    check(call and call[2].spell == KICK and call[2].ignoreGCD == true, "Kick's own cooldown runs on the tracker")
    done()
    check(heard() == 0, "no sound by default")
    ns.platform.SetOption("resources", "kickSound", "bell")
    kicked()
    done()
    check(heard() == 1 and wow.sounds[1].file == BELL, "Kick back during a cast: the bell")
    done()
    wow.cooldowns[KICK] = nil
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(heard() == 1, "once per cooldown")
    kicked()
    wow.advance(11)
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(heard() == 2 and lastCall(tracker, "Clear"), "the update sees it end first: rings, the tracker cleared")
    done()
    check(heard() == 2, "and the late OnCooldownDone stays silent")
    wow.cooldowns[KICK] = { start = wow.now, duration = 1.5, gcd = true }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    wow.cooldowns[KICK] = nil
    wow.fire("SPELL_UPDATE_COOLDOWN")
    done()
    check(heard() == 2, "the global cooldown alone is no Kick cooldown")
    kicked()
    wow.casts.target = { locked = true }
    done()
    check(heard() == 2, "a cast Kick cannot stop: silent")
    kicked()
    wow.casts.target = { locked = "secret" }
    done()
    check(heard() == 3, "a secret notInterruptible: Lua cannot weigh it, rings")
    kicked()
    wow.casts.target = nil
    done()
    check(heard() == 3, "no cast: silent")
    kicked()
    wow.casts.target = {}
    wow.attackable.target = false
    done()
    check(heard() == 3, "a friendly caster: silent")
    wow.attackable.target = nil
    kicked()
    ns.platform.SetOption("resources", "kick", false)
    done()
    check(heard() == 3, "the cue off: silent")
    ns.platform.SetOption("resources", "kick", true)
    kicked()
    wow.combat = true
    done()
    check(heard() == 4, "in combat, with the cooldown secret: rings")
    noErrors("Kick ready sound")
end)

-- The full sound rings as a plain count reaches the last pip: not again while full, not when a new target brings full
-- points, not for a secret count, and not by default.
scenario("resources_full_combo_sound", function()
    local ns = boot(nil)
    setCombo(4)
    setCombo(5)
    check(heard() == 0, "no sound by default")
    setCombo(0)
    ns.platform.SetOption("resources", "comboFullSound", "bell")
    setCombo(4)
    check(heard() == 0, "four: silent")
    setCombo(5)
    check(heard() == 1 and wow.sounds[1].file == BELL, "five: the bell")
    setCombo(5)
    check(heard() == 1, "still five: silent")
    setCombo(0)
    wow.combo = 5
    wow.fire("PLAYER_TARGET_CHANGED")
    check(heard() == 1, "a new target with five: silent")
    setCombo(0)
    setCombo(4)
    setCombo(wow.secret("combo"))
    check(heard() == 1, "a secret count: silent")
    setCombo(5)
    check(heard() == 1, "full after a secret count: no last count to rise from, silent")
    noErrors("full combo sound")
end)

-- A builder that lands on a full row flashes both rows in the theme's bad tone; not the builder that filled it, not a
-- finisher, not where the count reads secret, and not while the player picked no combo animation.
scenario("resources_wasted_point_flashes", function()
    local ns = boot(nil)
    local rows = pipsRows()
    local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id) end
    setCombo(4)
    cast(SINISTER)
    setCombo(5)
    check(flashes(rows[1]) == 0, "the builder that filled the row: no flash")
    cast(SINISTER)
    check(flashes(rows[1]) == 0, "its cast heard after its point, within the grace: no flash")
    wow.advance(1)
    cast(SINISTER)
    check(flashes(rows[1]) == 5 and flashes(rows[2]) == 5, "a builder on five: every pip of both rows flashes")
    local paint = rows[1].pips[1].waste.paint
    check(paint.color[1] == 1 and paint.color[2] == 0.1 and paint.color[3] == 0.1, "in Blizzard's bad tone")
    ns.ui.Theme.Set("minimal")
    cast(SINISTER)
    check(flashes(rows[1]) == 10 and paint.color[1] == 0.95 and paint.color[2] == 0.35, "in Minimal's bad tone")
    cast(EVISCERATE)
    check(flashes(rows[1]) == 10, "a finisher: no flash")
    ns.platform.SetOption("resources", "comboEffect", "none")
    cast(SINISTER)
    check(flashes(rows[1]) == 10, "no combo animation: no flash")
    ns.platform.SetOption("resources", "comboEffect", "theme")
    setCombo(wow.secret("combo"))
    wow.advance(1)
    cast(SINISTER)
    check(flashes(rows[1]) == 10, "a secret count: no flash")
    noErrors("wasted point")
end)

-- The global cooldown drains along the bottom of the energy bar while it runs, with the option on: the client runs the
-- timer from the GCD spell's duration object. Off by default; off or idle, no line.
scenario("resources_gcd_on_the_energy_bar", function()
    local ns = boot(nil)
    local bar = energyBar()
    wow.cooldowns[GCD] = { start = wow.now, duration = 1.5, gcd = true }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(not rawget(bar, "sweep"), "off by default: no line")
    ns.platform.SetOption("resources", "gcd", true)
    local sweep = bar.sweep
    check(sweep and sweep.shown and sweep.timer.duration.spell == GCD
        and sweep.timer.direction == Enum.StatusBarTimerDirection.RemainingTime, "on: the GCD drains on the bar")
    check(sweep.height == 2 and sweep._points[1][1] == "BOTTOMLEFT" and sweep._points[2][1] == "BOTTOMRIGHT",
        "a thin line along the bottom")
    local c = lastCall(sweep, "SetStatusBarColor")
    check(c and c[2] == 1 and c[3] == 1 and c[4] == 1, "in the theme's normal tone")
    wow.advance(2)
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(not sweep.shown, "the GCD over: no line")
    wow.combat = true
    wow.cooldowns[GCD] = { start = wow.now, duration = 1, gcd = true }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(sweep.shown, "in combat, with the cooldown secret: the line runs")
    wow.combat = false
    ns.platform.SetOption("resources", "gcd", false)
    check(not sweep.shown, "off: no line")
    ns.platform.SetOption("resources", "gcd", true)
    ns.platform.SetEnabled("resources", false)
    check(not sweep.shown, "the feature off: no line")
    noErrors("GCD on the energy bar")
end)
