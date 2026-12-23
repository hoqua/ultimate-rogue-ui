-- Scenarios for what features/resources took from other rogue addons: real ability costs on the marks, the light at a
-- chosen ability's cost, health colored by its share with a percent and a pulse, the Riposte cue and the swing timer.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local RIPOSTE, KICK = 14251, 1766
-- The default stack under the character: the points, health and energy at their default sizes, two pixels apart.
local function defaultStack()
    return h.defaults.comboSize + 2 + h.defaults.healthHeight + 2
        + h.defaults.height
end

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
    check(low.loop.parent == low.glow, "the pulse breathes the glow, so the gate's alpha stays the client's")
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

-- The Riposte cue: shown while Riposte is usable, or would be but for energy, and not cooling down; for a secret answer
-- shown with the client deciding its alpha; hidden while not known and while off; left of the energy bar, or of health
-- while the energy is hidden.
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
        and pt[5] == 12 and icon.width == 40, "left of the bars, 40 pixels, centred on health and energy")
    check(usable("noPower"), "short of energy: still shown")
    check(not usable(nil), "the window over: hidden")
    check(usable("secret") and issecretvalue(icon.alphaFrom[1]) and icon.alphaFrom[2] == 1 and icon.alphaFrom[3] == 0,
        "a secret answer: shown, the client lights it from isUsable")
    icon.alpha = 0.5
    check(usable(true) and icon.alpha == 1, "a plain answer again: fully seen")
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

-- The Kick cue: left of the Riposte cue's place while an attackable target casts or channels and Kick is known. The client
-- applies notInterruptible to its alpha, secret or plain, and draws Kick's cooldown on it; a stop event hides it.
scenario("resources_kick_cue", function()
    local ns = boot(nil)
    local w = widgets()
    local kick
    for _, f in ipairs(wow.all()) do
        if rawget(f, "icon") and f.icon.texture == C_Spell.GetSpellTexture(KICK) then kick = f end
    end
    local swipe = kick.children[#kick.children]
    local function cast(event, state)
        wow.casts.target = state
        wow.fire(event, "target")
        return kick.shown
    end
    wow.units.target = { guid = "Creature-1", name = "Defias Mystic" }
    check(kick and not kick.shown, "the cue, hidden")
    check(not cast("UNIT_SPELLCAST_START", {}), "Kick not known: nothing")
    wow.known[KICK] = true
    wow.fire("SPELLS_CHANGED")
    check(kick.shown and kick.alpha == 1, "a cast already under way when Kick is learned: shown")
    check(not cast("UNIT_SPELLCAST_STOP", nil), "the cast over: hidden")
    check(cast("UNIT_SPELLCAST_START", {}), "a cast: shown")
    local pt = kick._points[1]
    check(kick.parent == w.energy and pt[1] == "RIGHT" and pt[2] == w.energy and pt[3] == "LEFT"
        and pt[4] == -4 - 40 - 8 and pt[5] == 12 and kick.width == 40, "left of the Riposte cue's place, as big")
    local call = swipe.calls[#swipe.calls]
    check(swipe.objType == "Cooldown" and call[1] == "SetCooldownFromDurationObject" and call[2].spell == KICK
        and call[2].ignoreGCD == true, "Kick's own cooldown on it, as the client's swipe")
    check(cast("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", { locked = "secret" }) and issecretvalue(kick.alphaFrom[1])
        and kick.alphaFrom[2] == 0 and kick.alphaFrom[3] == 1, "a secret notInterruptible reaches the client untouched")
    check(cast("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", { locked = true }) and kick.alpha == 0, "a plain lock: unseen")
    check(cast("UNIT_SPELLCAST_INTERRUPTIBLE", { locked = false }) and kick.alpha == 1, "interruptible again: seen")
    check(not cast("UNIT_SPELLCAST_INTERRUPTED", {}), "kicked: hidden, though the client still reports the cast")
    -- The end of another cast, told by its castBarID (CastingBarFrame.lua), leaves the cue.
    cast("UNIT_SPELLCAST_START", { id = 7 })
    wow.fire("UNIT_SPELLCAST_FAILED", "target", "Cast-0", 686, 6)
    check(kick.shown, "another cast failed: still shown")
    wow.fire("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-0", 686, "Player-1", 6)
    check(kick.shown, "another cast interrupted: still shown")
    wow.fire("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 686, "Player-1", 7)
    check(not kick.shown, "this cast interrupted: hidden")
    check(cast("UNIT_SPELLCAST_CHANNEL_START", { channel = true }), "a channel: shown")
    check(not cast("UNIT_SPELLCAST_CHANNEL_STOP", nil), "the channel over: hidden")
    wow.casts.player = {}
    wow.fire("UNIT_SPELLCAST_START", "player")
    check(not kick.shown, "the player's own cast: nothing")
    wow.units.target = { guid = "Creature-2", name = "Defias Pillager" }
    wow.casts.target = { locked = "secret" }
    wow.combat = true
    wow.fire("PLAYER_TARGET_CHANGED")
    check(kick.shown and issecretvalue(kick.alphaFrom[1]), "a new target already casting, in combat: shown")
    wow.combat = false
    wow.attackable.target = false
    check(not cast("UNIT_SPELLCAST_START", {}), "a friendly caster: nothing")
    wow.attackable.target = nil
    wow.units.target.dead = true
    check(not cast("UNIT_SPELLCAST_START", {}), "a dead target: nothing")
    wow.units.target.dead = nil
    wow.usable[RIPOSTE], wow.known[RIPOSTE] = true, true
    wow.fire("SPELLS_CHANGED")
    local riposte = cue()
    local rl = wow.rect(riposte)
    local kl, _, kw = wow.rect(kick)
    check(riposte.shown and kick.shown and kl + kw + 8 == rl, "the Kick cue left of the Riposte cue, 8 pixels apart")
    ns.platform.SetOption("resources", "riposte", false)
    check(kick._points[1][4] == -4, "the Riposte cue off: the Kick cue takes its place by the bar")
    ns.platform.SetOption("resources", "riposte", true)
    ns.platform.SetOption("resources", "energy", "hidden")
    check(cast("UNIT_SPELLCAST_START", {}) and kick.parent == w.health, "energy hidden: beside the health")
    ns.platform.SetOption("resources", "health", "hidden")
    check(not cast("UNIT_SPELLCAST_START", {}), "no bar: no cue")
    ns.platform.SetOption("resources", "health", "screen")
    ns.platform.SetOption("resources", "kick", false)
    check(not cast("UNIT_SPELLCAST_START", {}), "off: no cue")
    ns.platform.SetOption("resources", "kick", true)
    check(kick.shown, "on again: shown")
    ns.platform.SetEnabled("resources", false)
    check(not kick.shown and not cast("UNIT_SPELLCAST_START", {}), "the feature off: hidden, casts unheard")
    noErrors("Kick cue")
end)

-- Out of melee range, by Sinister Strike's reach, the energy and the points on the screen dim while the target is attackable and alive;
-- a secret answer reaches the client untouched. A ticker looks again while there is a target, and only then.
scenario("resources_range_dims_the_bars", function()
    local ns = boot(nil)
    local w = widgets()
    local holder, bar, pips = w.holder, w.energy, nil
    for _, f in ipairs(wow.all()) do
        if rawget(f, "pipSize") and f.parent == holder then pips = f end
    end
    local function look(answer)
        wow.inRange = answer
        wow.tick("resources")
        check(holder.alpha == 1 and w.health.alpha == 1, "health never dims")
        return bar.alpha
    end
    wow.known[1752], wow.inRange = true, false
    wow.units.target = { guid = "Creature-1", name = "Defias Pillager" }
    wow.fire("PLAYER_TARGET_CHANGED")
    check(bar.alpha == 0.4 and wow.liveTickers("resources") == 1, "a target out of reach: dimmed, a ticker looks")
    check(look(true) == 1, "in reach: in full")
    check(look(false) == 0.4, "out again: dimmed")
    check(look(nil) == 1, "no answer: in full")
    wow.combat = true
    look("secret")
    check(issecretvalue(bar.alphaFrom[1]) and bar.alphaFrom[2] == 1 and bar.alphaFrom[3] == 0.4,
        "a secret answer reaches the client untouched")
    wow.combat = false
    check(pips.parent == holder and pips.alphaFrom[3] == 0.4, "the points over the bars dim too")
    wow.attackable.target = false
    check(look(false) == 1, "a friendly target: in full")
    wow.attackable.target = nil
    wow.units.target.dead = true
    check(look(false) == 1, "a dead target: in full")
    wow.units.target.dead = nil
    wow.known[1752] = nil
    check(look(false) == 1, "Sinister Strike unknown: in full")
    wow.known[1752] = true
    check(look(false) == 0.4, "learned again: dimmed")
    ns.platform.SetOption("resources", "combo", "separate")
    check(pips.alpha == 0.4, "the points on their own dim too")
    ns.platform.SetOption("resources", "comboPlate", "above")
    local platePips
    for _, f in ipairs(wow.all()) do
        if rawget(f, "pipSize") and f ~= pips then platePips = f end
    end
    check(pips.alpha == 0.4 and platePips.parent ~= holder and platePips.alpha == 1,
        "the points on the plate keep the plate's look")
    ns.platform.SetOption("resources", "energy", "plate")
    check(bar.parent ~= holder and bar.parent.alpha == 1 and bar.alpha == 1, "the energy on the plate keeps the plate's look")
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    ns.platform.SetOption("resources", "energy", "screen")
    check(bar.alpha == 1 and wow.liveTickers("resources") == 0, "no target: in full, no ticker")
    wow.units.target = { guid = "Creature-2", name = "Defias Mystic" }
    wow.fire("PLAYER_TARGET_CHANGED")
    ns.platform.SetOption("resources", "distanceFrom", 0)
    ns.platform.SetOption("resources", "rangeDim", false)
    check(bar.alpha == 1 and wow.liveTickers("resources") == 0, "off: in full, no ticker")
    ns.platform.SetOption("resources", "rangeDim", true)
    check(bar.alpha == 0.4 and wow.liveTickers("resources") == 1, "on again: dimmed")
    ns.platform.SetEnabled("resources", false)
    check(bar.alpha == 1 and wow.liveTickers("resources") == 0, "the feature off: in full, no ticker")
    noErrors("range")
end)

-- The yards to an enemy target past melee stand over the bars as a step, in combat too; nothing in melee, with no
-- answer, on a friend or while the option is off.
scenario("resources_yards_to_the_target", function()
    local ns = boot(nil)
    local function shown()
        for _, f in ipairs(wow.all()) do
            if f.objType == "FontString" and type(f.text) == "string" and f.text:find(" yd$") and f:IsVisible() then
                return f.text
            end
        end
    end
    local function at(yards)
        wow.distance.target = yards
        wow.tick("resources")
        return shown()
    end
    wow.units.target = { guid = "Creature-1", name = "Defias Pillager" }
    wow.distance.target = 12
    wow.fire("PLAYER_TARGET_CHANGED")
    check(shown() == "10-15 yd", "12 yards: " .. tostring(shown()))
    check(at(4) == nil, "melee: nothing")
    check(at(7) == "5-10 yd", "7 yards")
    check(at(60) == "40+ yd", "past the farthest step")
    check(at("secret") == nil and at(nil) == nil, "secret or no answer: nothing")
    wow.combat = true
    check(at(22) == "20-25 yd", "in combat too")
    wow.combat = false
    wow.attackable.target = false
    check(at(22) == nil, "a friend: nothing")
    wow.attackable.target = nil
    check(at(22) == "20-25 yd", "an enemy again")
    ns.platform.SetOption("resources", "distanceFrom", 25)
    check(shown() == nil and at(27) == "25-30 yd", "from 25 yards: nothing nearer")
    ns.platform.SetOption("resources", "distanceFrom", 0)
    check(shown() == nil, "off: nothing")
    noErrors("yards")
end)

-- The yards turn green where a warrior or a druid cannot charge: 5 to 8, which Throw's minimum range tells, and past 25.
-- A class the client hides may be either; another class gets no green.
scenario("resources_yards_green_out_of_charge", function()
    local ns = boot(nil)
    local label
    local function at(yards, class)
        wow.units.target.class = class
        wow.distance.target = yards
        wow.tick("resources")
        for _, f in ipairs(wow.all()) do
            if rawget(f, "tone") and f.text and type(f.text) == "table" and type(f.text.text) == "string"
                and f.text.text:find(" yd$") then label = f end
        end
        return label.text.text .. " " .. label.tone
    end
    wow.units.target = { guid = "Player-1-1", name = "Воин", player = true, class = "WARRIOR" }
    wow.distance.target = 12
    wow.fire("PLAYER_TARGET_CHANGED")
    check(at(7, "WARRIOR") == "5-10 yd normal", "no ranged attack to tell 8 yards: no promise: " .. at(7, "WARRIOR"))
    wow.known[2764], wow.minRange[2764] = true, 8
    check(at(7, "WARRIOR") == "5-8 yd good", "too close to charge: " .. at(7, "WARRIOR"))
    check(at(9, "WARRIOR") == "8-10 yd normal", "he can charge")
    check(at(22, "WARRIOR") == "20-25 yd normal", "he still can")
    check(at(27, "WARRIOR") == "25-30 yd good" and at(60, "DRUID") == "40+ yd good", "too far")
    check(at(27, "MAGE") == "25-30 yd normal", "a mage never charges")
    wow.combat = true
    check(at(27, wow.secret("class")) == "25-30 yd good", "a hidden class may")
    noErrors("charge range")
end)

-- The swing timer: off by default; on, a thin row under the bars that fills from each main-hand swing to the next and
-- is unseen between swings.
scenario("resources_swing_timer", function()
    local ns = boot(nil)
    local w = widgets()
    check(w.holder.height == defaultStack() and not w.duration.shown, "off by default: no row")
    ns.platform.SetOption("resources", "swing", true)
    w = widgets()
    local swing = w.duration
    check(swing and w.holder.height == defaultStack() + 2 + 8 and swing.shown and swing.alpha == 0, "on: a thin row, unseen")
    local _, bottom = wow.rect(w.holder)
    check(select(2, wow.rect(swing)) == bottom and swing.width == w.holder.width, "the last row, as wide as the bars")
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
    check(widgets().holder.height == defaultStack() and not swing.shown, "off: the row goes")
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
    check(w.holder.height == defaultStack() and not (w.duration and w.duration.shown), "no row, nothing shown")
    noErrors("swing timer without the event")
end)

-- The cues beside the bars stand clear of the bars, the points, the timer rows' icons and frames, the Stealth and weapon
-- parts, and of the points on their own at their default place, whatever shows and at any scale.
scenario("resources_cues_clear_of_everything", function()
    local ns = boot(nil)
    local p = ns.platform
    local w = widgets()
    local cues = { [cue()] = "Riposte" }
    for _, f in ipairs(wow.all()) do
        if rawget(f, "icon") and f.icon.texture == C_Spell.GetSpellTexture(KICK) then cues[f] = "Kick" end
    end
    local pips
    for _, f in ipairs(wow.all()) do
        if rawget(f, "pipSize") and f.parent == w.holder then pips = f end
    end
    local function box(f, frame)
        local l, b, wide, tall = wow.rect(f)
        return { l - frame, b - frame, l + wide + frame, b + tall + frame }
    end
    local function look(where, scale, solo)
        local parts = ns.ui.anchors.Column.Parts()
        local list = wow.rect(parts.timers)
        for icon, name in pairs(cues) do
            local c = box(icon, 3 * scale)
            local others = { bar = box(w.energy, 0), stealth = box(parts.stealth, 0), weapons = box(parts.weapons, 0) }
            if w.health.shown then others.health = box(w.health, 0) end
            if pips.shown and (not solo or scale == 1) then others.points = box(pips, 0) end
            -- A timer's icon: 22 wide, 4 left of the rows, its frame 3 round it.
            local rows = box(parts.timers, 0)
            others.timers = { list - 29 * scale, rows[2], rows[3], rows[4] + 3 * scale }
            for other, o in pairs(others) do
                check(c[3] <= o[1] or o[3] <= c[1] or c[4] <= o[2] or o[4] <= c[2],
                    ("%s: %s's cue %.1f..%.1f x %.1f..%.1f on the %s"):format(where, name, c[1], c[3], c[2], c[4], other))
            end
        end
    end
    for _, scale in ipairs({ 0.5, 1, 1.5 }) do
        ns.ui.anchors.SetScale(scale)
        for _, health in ipairs({ "screen", "hidden" }) do
            p.SetOption("resources", "health", health)
            for _, height in ipairs({ 6, 22, 40 }) do
                p.SetOption("resources", "height", height)
                for _, combo in ipairs({ "with-energy", "below-energy", "separate", "hidden" }) do
                    p.SetOption("resources", "combo", combo)
                    look(("scale %s, health %s, energy %d, combo %s"):format(scale, health, height, combo), scale,
                        combo == "separate")
                end
            end
        end
    end
    noErrors("cues beside the bars")
end)
