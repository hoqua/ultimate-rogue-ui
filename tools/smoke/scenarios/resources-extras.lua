-- Scenarios for what features/resources took from other rogue addons: real ability costs on the marks, the light at a
-- chosen ability's cost, health colored by its share with a percent and a pulse, the Riposte cue and the swing timer.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local RIPOSTE = 14251

-- The resources' frame at the top of the column and its bars, by kind.
local function widgets()
    local holder
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") == "health" and f.parent and f.parent.parent == h.column() then holder = f.parent end
    end
    local found = { holder = holder }
    for _, f in ipairs(wow.all()) do
        local kind = rawget(f, "kind")
        if kind and f.parent == holder then found[kind] = f end
    end
    return found
end
local function cue()
    for _, f in ipairs(wow.all()) do
        if rawget(f, "icon") and f.icon.texture == C_Spell.GetSpellTexture(RIPOSTE) then return f end
    end
end
local function marks(bar)
    local list = {}
    for i, mark in ipairs(bar.marks) do
        if mark.shown then list[#list + 1] = bar.tracks[i].value end
    end
    return table.concat(list, ",")
end
local function lastCall(obj, name)
    for i = #obj.calls, 1, -1 do
        if obj.calls[i][1] == name then return obj.calls[i] end
    end
end
local function learn(costs)
    for id, cost in pairs(costs) do wow.known[id], wow.costs[id] = cost ~= false or nil, cost or nil end
end

-- The marks stand at what the highest known rank of each ability costs, one per cost, read again when spells or
-- talents change; a cost the client hides keeps the last plain one, and an ability forgotten loses its mark.
scenario("resources_costs_follow_the_spellbook", function()
    local ns = boot(nil)
    local bar = widgets().energy
    learn({ [1752] = 45, [1758] = 45, [2098] = 35 })
    ns.platform.SetOption("resources", "costMarks", true)
    check(marks(bar) == "35,45", "Eviscerate and Sinister Strike's rank 3: " .. marks(bar))
    learn({ [53] = 60 })
    wow.fire("SPELLS_CHANGED")
    check(marks(bar) == "35,45,60", "Backstab learned: " .. marks(bar))
    wow.costs[1758] = 40
    wow.fire("CHARACTER_POINTS_CHANGED")
    check(marks(bar) == "35,40,60", "a talent cuts Sinister Strike's cost: " .. marks(bar))
    wow.combat = true
    wow.costs[1758] = "secret"
    wow.fire("SPELLS_CHANGED")
    check(marks(bar) == "35,40,60", "a hidden cost keeps the last plain one")
    wow.combat = false
    learn({ [5171] = 35 })
    wow.fire("SPELLS_CHANGED")
    check(marks(bar) == "35,40,60", "Slice and Dice at Eviscerate's cost: one mark")
    learn({ [53] = false })
    wow.fire("SPELLS_CHANGED")
    check(marks(bar) == "35,40", "Backstab forgotten: its mark goes")
    ns.platform.SetOption("resources", "costMarks", false)
    check(marks(bar) == "", "marks off")
    noErrors("costs")
end)

-- On Forever costs change with no SPELLS_CHANGED: Sinister Strike costs 30 out of combat and 40 in it (/rui probe).
scenario("resources_costs_follow_combat", function()
    local ns = boot(nil)
    local bar = widgets().energy
    learn({ [1752] = 30, [2098] = 25 })
    ns.platform.SetOption("resources", "costMarks", true)
    check(marks(bar) == "25,30", "out of combat: " .. marks(bar))
    wow.costs[1752], wow.costs[2098] = 40, 35
    wow.fire("SPELL_UPDATE_USABLE")
    check(marks(bar) == "35,40", "in combat: " .. marks(bar))
    noErrors("costs in combat")
end)

-- The light: a StatusBar over the fill with the range cost-1..cost takes the secret energy, clipped to the fill.
scenario("resources_ready_light", function()
    local energy = wow.secret("energy")
    UnitPower = function() return energy end
    local ns = boot(nil)
    local bar = widgets().energy
    learn({ [1752] = 40 })
    check(not bar.ready, "no light by default")
    ns.platform.SetOption("resources", "readyGlow", "sinisterStrike")
    local ready = bar.ready
    check(ready and ready.clip.shown and ready.meter.min == 39 and ready.meter.max == 40, "the light at Sinister Strike's 40")
    check(rawequal(ready.meter.value, energy), "the secret energy reaches the light")
    energy = wow.secret("more energy")
    wow.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    check(rawequal(ready.meter.value, energy), "and follows it")
    check(ready.clip._points[2][2] == bar.status:GetStatusBarTexture() and lastCall(ready.clip, "SetClipsChildren"),
        "clipped to the fill")
    for _, theme in ipairs({ "minimal", "tech", "blizzard" }) do
        ns.ui.Theme.Set(theme)
        local color = lastCall(ready.meter, "SetStatusBarColor")
        check(color[2] == bar.glint[1] and color[5] == 0.3 and ready.clip._points[2][2] == bar.status:GetStatusBarTexture(),
            theme .. ": in the glint's color, on the fill")
    end
    ns.platform.SetOption("resources", "readyGlow", "backstab")
    check(not ready.clip.shown, "Backstab unknown: no light")
    learn({ [53] = 60 })
    wow.fire("SPELLS_CHANGED")
    check(ready.clip.shown and ready.meter.max == 60, "Backstab learned: the light at 60")
    ns.platform.SetOption("resources", "readyGlow", "off")
    check(not ready.clip.shown, "off")
    noErrors("ready light")
end)

-- Health: colored by its share from the theme's tones, its percent as text, and a pulse under a share, all from the
-- client's curves, so secret health in combat works.
scenario("resources_health_share", function()
    local ns = boot(nil)
    local health = widgets().health
    local fill = health.status:GetStatusBarTexture()
    local p = ns.platform
    p.SetOption("resources", "healthText", true)
    local function at(share)
        wow.healthShare = share
        wow.fire("UNIT_HEALTH", "player")
        local c = lastCall(fill, "SetVertexColor")
        return c[2], c[3], c[4]
    end
    local r, g, b = at(0.2)
    check(r == 1 and g == 0.1 and b == 0.1 and health.text.text == "20%", "a fifth: the bad tone, 20%")
    r, g = at(0.5)
    check(r == 1 and g == 0.82, "a half: the warn tone")
    r, g, b = at(0.9)
    check(r == 0.12 and g == 0.85 and b == 0.24 and health.text.text == "90%", "most: the health color")
    ns.ui.Theme.Set("minimal")
    r, g, b = at(0.1)
    check(r == 0.95 and g == 0.35 and b == 0.3, "minimal's bad tone")
    check(not health.low or not health.low.shown, "no pulse by default")
    p.SetOption("resources", "lowHealth", 30)
    local low = health.low
    check(low and low.shown and low.alpha == 1 and low.loop.playing, "under 30%: the pulse")
    at(0.6)
    check(low.alpha == 0, "over it: none")
    wow.combat = true
    r = at(0.2)
    check(issecretvalue(r) and issecretvalue(low.alpha) and issecretvalue(health.text.text),
        "in combat: color, pulse and percent from secret values, untouched")
    wow.combat = false
    ns.ui.Theme.SetAnimated(false)
    check(not low.loop.playing, "animation off: a steady glow")
    p.SetOption("resources", "lowHealth", 0)
    check(not low.shown, "pulse off")
    noErrors("health share")
end)

-- The Riposte cue: shown while Riposte is usable, or would be but for energy, and not cooling down; hidden for a secret
-- answer, while not known and while off; left of the energy bar, or of health while the energy is hidden.
scenario("resources_riposte_cue", function()
    local ns = boot(nil)
    local w = widgets()
    local icon = cue()
    local function usable(state)
        wow.usable[RIPOSTE] = state
        wow.fire("SPELL_UPDATE_USABLE")
        return icon.shown
    end
    check(icon and not icon.shown, "the cue, hidden")
    check(not usable(true), "Riposte not known: nothing")
    wow.known[RIPOSTE] = true
    wow.fire("SPELLS_CHANGED")
    check(usable(true), "after a parry: shown")
    local pt = icon._points[1]
    check(icon.parent == w.energy and pt[1] == "RIGHT" and pt[2] == w.energy and pt[3] == "LEFT" and pt[4] == -4
        and icon.width == w.energy.height - 6, "left of the energy bar, its frame as tall as the bar")
    check(usable("noPower"), "short of energy: still shown")
    check(not usable(nil), "the window over: hidden")
    check(not usable("secret"), "a secret answer: hidden")
    wow.cooldowns[RIPOSTE] = { start = wow.now, duration = 6 }
    check(not usable(true), "cast and cooling: hidden")
    wow.cooldowns[RIPOSTE] = { start = wow.now, duration = 1.5, gcd = true }
    check(usable(true), "the global cooldown alone: shown")
    wow.cooldowns[RIPOSTE] = nil
    -- No event when the window shuts: the cue looks again at its end.
    wow.usable[RIPOSTE] = nil
    wow.advance(5.3)
    check(not icon.shown, "a look again at the end of the window")
    ns.platform.SetOption("resources", "energy", "hidden")
    check(usable(true) and icon.parent == w.health, "energy hidden: beside the health")
    ns.platform.SetOption("resources", "health", "hidden")
    check(not usable(true), "no bar: no cue")
    ns.platform.SetOption("resources", "health", "screen")
    ns.platform.SetOption("resources", "riposte", false)
    check(not usable(true), "off: no cue")
    ns.platform.SetOption("resources", "riposte", true)
    ns.platform.SetEnabled("resources", false)
    check(not icon.shown, "the feature off: hidden")
    noErrors("Riposte cue")
end)

-- The swing timer: off by default; on, a thin row under the bars that fills from each main-hand swing to the next and
-- is unseen between swings.
scenario("resources_swing_timer", function()
    local ns = boot(nil)
    local w = widgets()
    check(w.holder.height == 48 and not w.duration.shown, "off by default: no row")
    ns.platform.SetOption("resources", "swing", true)
    w = widgets()
    local swing = w.duration
    check(swing and w.holder.height == 48 + 2 + 8 and swing.shown and swing.alpha == 0, "on: a thin row, unseen")
    local _, bottom = wow.rect(w.holder)
    check(select(2, wow.rect(swing)) == bottom and swing.width == 120, "the last row, as wide as the column")
    wow.fire("PLAYER_SWING", 2.4, 0)
    check(swing.alpha == 1 and swing.status.max == 2.4 and swing.status.value == 0, "a swing: the bar starts")
    wow.advance(1.2)
    check(math.abs(swing.status.value - 1.2) < 0.06, "fills with time: " .. swing.status.value)
    wow.fire("PLAYER_SWING", 1.8, 1)
    check(swing.status.max == 2.4, "the off hand leaves it")
    wow.advance(1.3)
    check(swing.alpha == 0, "no next swing: unseen again")
    wow.fire("PLAYER_SWING", wow.secret("duration"), 0)
    check(swing.alpha == 1 and swing.status.max == 2, "a secret length: the weapon's speed")
    wow.advance(2.1)
    wow.attackSpeed = "secret"
    wow.fire("PLAYER_SWING", wow.secret("duration"), 0)
    check(swing.alpha == 0, "nothing plain: no swing shown")
    ns.platform.SetOption("resources", "swing", false)
    check(widgets().holder.height == 48 and not swing.shown, "off: the row goes")
    wow.attackSpeed = 2
    wow.fire("PLAYER_SWING", 2, 0)
    check(swing.alpha == 0, "off: swings unheard")
    noErrors("swing timer")
end)

-- A client without PLAYER_SWING: the option takes no row and shows nothing, with no error.
scenario("resources_swing_timer_without_the_event", function()
    wow.missingEvents.PLAYER_SWING = true
    local ns = boot(nil)
    ns.platform.SetOption("resources", "swing", true)
    local w = widgets()
    check(w.holder.height == 48 and not (w.duration and w.duration.shown), "no row, nothing shown")
    noErrors("swing timer without the event")
end)
