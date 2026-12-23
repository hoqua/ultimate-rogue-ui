-- Resources: health, energy and combo points, on the screen or on the target's nameplate; with them, as the player
-- chooses, the real costs of the main abilities on the energy bar, a light once energy covers one of them, health
-- colored by its share with a pulse when low, a Riposte cue after a parry, a Kick cue while the target casts, a
-- swing timer, the global cooldown on the energy bar, and dimmer energy and points while the target is out of melee range;
-- and sounds when the Riposte cue lights, when Kick comes back during a cast and when the combo points fill.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local Nameplates, Column, Secret, Sound = ui.anchors.Nameplates, ui.anchors.Column, platform.Secret, platform.Sound

local ENERGY = Enum.PowerType.Energy
local GAP = 2
-- The abilities whose energy cost the marks show, by their name in data.spells.
local MARKED = { "sliceAndDice", "eviscerate", "sinisterStrike", "backstab" }
-- The abilities the ready light may wait for, by their name in data.spells, with their name in its menu: every rogue
-- ability that may cost energy. The menu lists those the player knows and the client gives an energy cost.
local ABILITIES = {
    { "ambush", "Ambush" }, { "backstab", "Backstab" }, { "blind", "Blind" }, { "cheapShot", "Cheap Shot" },
    { "deathMark", "Death Mark" }, { "distract", "Distract" }, { "eviscerate", "Eviscerate" },
    { "exposeArmor", "Expose Armor" }, { "feint", "Feint" }, { "garrote", "Garrote" },
    { "ghostlyStrike", "Ghostly Strike" }, { "gouge", "Gouge" }, { "hemorrhage", "Hemorrhage" }, { "kick", "Kick" },
    { "kidneyShot", "Kidney Shot" }, { "mutilate", "Mutilate" }, { "riposte", "Riposte" }, { "rupture", "Rupture" },
    { "sap", "Sap" }, { "shank", "Shank" }, { "sinisterStrike", "Sinister Strike" }, { "sliceAndDice", "Slice and Dice" },
}
-- The swing timer: a thin bar, for the main hand only (Enum.PlayerSwingType.MainHand, SwingTimerDocumentation.lua).
local SWING_HEIGHT, MAIN_HAND = 8, 0
-- Riposte is usable for about five seconds after a parry (RogueResources/Extras.lua counts it spent after 5 s); the
-- cue looks again then, in case the client sends no event when the window shuts.
local RIPOSTE, RIPOSTE_WINDOW = data.spells.riposte[1], 5.2
-- The combo points a row holds; at FULL a builder's point is lost. A builder that lands within WASTE_GRACE seconds of
-- the row filling is the one that filled it, its cast and its point heard in either order (ThousandKnives/FX.lua:374).
local FULL, WASTE_GRACE = 5, 0.25
-- The abilities that add a combo point, by their name in data.spells (ThousandKnives/FX.lua:337 and Mutilate).
local BUILDERS = data.Set(data.spells.sinisterStrike, data.spells.backstab, data.spells.hemorrhage,
    data.spells.ghostlyStrike, data.spells.mutilate, data.spells.gouge, data.spells.ambush, data.spells.garrote,
    data.spells.cheapShot)
-- The client's stand-in spell for the global cooldown (ThousandKnives/Cooldowns.lua:434, SwedgeTimer/compat.lua:127).
local GCD = 61304
-- Out of melee range the energy and the combo points on the screen show at DIM alpha. The range is Sinister Strike's, a rogue's from level 1,
-- looked at every RANGE_TICK seconds while there is a target.
local DIM, RANGE_TICK = 0.4, 0.2
-- What the parts on the screen show in test mode, while the player places the frames: health at a share, energy out
-- of 100, combo points, and the swing timer half run.
local SAMPLE_HEALTH, SAMPLE_ENERGY, SAMPLE_POINTS, SAMPLE_SWING = 0.7, 60, 3, 0.5

-- The combo points stand in two places at once, each with its own row of the same size and look. Where the first row
-- sits, by "Combo points": in the energy's frame above or below the bar, or on the screen in a frame of its own.
-- "Combo points on target nameplate" puts the second row above the target's plate or in the stack under its cast bar.
local PIPS = {
    ["with-energy"] = { "energy", "TOP" },
    ["below-energy"] = { "energy", "BOTTOM" },
    hidden = { "hidden" },
    separate = { "screen" },
}
-- Under the target's plate the pips come first, then the energy: health bar, cast bar, combo points, energy bar.
local PIPS_ORDER, ENERGY_ORDER = 1, 2
local NO_OFFSET = { x = 0, y = 0 }

-- When the settings window shows a row: a part's settings while the part shows, an offset while its part stands on
-- the target's nameplate. On the screen the player drags the frame instead.
local function healthShown(db) return db.health ~= "hidden" end
local function energyShown(db) return db.energy ~= "hidden" end
local function barShown(db) return healthShown(db) or energyShown(db) end
local function energyOnPlate(db) return db.energy == "plate" end
local function comboOnPlate(db) return db.comboPlate ~= "none" end
local function comboShown(db) return db.combo ~= "hidden" or comboOnPlate(db) end
-- Whether a part the range dims stands on the screen: the points the energy holds stand there unless the
-- energy is on the plate.
local function partOnScreen(db)
    return db.energy == "screen" or db.combo == "separate"
        or db.combo ~= "hidden" and db.energy ~= "plate"
end

-- costs: an ability's name in ABILITIES -> the energy its highest known rank costs, the last plain answer.
local costs = {}

-- The highest rank of the ability the player knows, or nil.
local function knownRank(name) return platform.KnownRank(data.spells[name]) end

-- The energy a spell costs, when the client tells it plainly; nil for a secret answer or no energy cost.
local function energyCost(id)
    local list = C_Spell.GetSpellPowerCost(id)
    if Secret.Is(list) or type(list) ~= "table" then return nil end
    for _, info in ipairs(list) do
        local kind, cost = info.type, info.cost
        if not Secret.Is(kind) and not Secret.Is(cost) and kind == ENERGY and type(cost) == "number" and cost > 0 then
            return cost
        end
    end
end

-- What the ability's highest known rank costs now, or the last plain cost while the client hides it; nil for an
-- ability the player does not know or that costs no energy.
local function costNow(name)
    local known = knownRank(name)
    return known and (energyCost(known) or costs[name]) or nil
end

-- The ready light's menu, asked each time it opens: Nothing, then every ability the player knows with an energy cost,
-- each with that cost now, as "Sinister Strike (40)". The saved choice stays listed, without a cost, while the player
-- does not know it.
local function readyChoices(db)
    local list = { { value = "off", label = "Nothing" } }
    for _, ability in ipairs(ABILITIES) do
        local name, label = ability[1], ability[2]
        local cost = costNow(name)
        if cost then
            list[#list + 1] = { value = name, label = ("%s (%d)"):format(label, cost) }
        elseif db.readyGlow == name then
            list[#list + 1] = { value = name, label = label }
        end
    end
    return list
end

local LOW, HIGH, STEP, WIDTH = Column.Widths()

local Resources = platform.Feature("resources", {
    title = "Resources",
    tab = "resources",
    icon = { atlas = "uf-roguecp-icon-red" },
    description = "Health, energy and combo points where you look, so you never glance at the unit frames.",
    defaults = {
        enabled = true,
        -- The combo points, health and energy on the screen stand at the top of the column under the character, width
        -- pixels wide. Combo points on their own go left of the energy, their row as wide, 96 pixels apart,
        -- the room of the two cues (Column.Cue).
        comboLayout = { point = { "CENTER", "UIParent", "CENTER", -(WIDTH + 96), -88 } },
        width = WIDTH,
        health = "screen",
        healthHeight = 22,
        healthText = true,
        energy = "screen",
        combo = "with-energy",
        comboPlate = "none",
        energyOffset = { x = 0, y = 0 },
        comboOffset = { x = 0, y = 0 },
        costMarks = false,
        gcd = false,
        readyGlow = "off",
        lowHealth = 0,
        riposte = true,
        riposteSound = false,
        kick = true,
        kickSound = false,
        rangeDim = true,
        distanceFrom = 5,
        swing = false,
        text = true,
        height = 22,
        comboSize = 22,
        comboEffect = "theme",
        comboFullGlow = true,
        comboFullSound = false,
    },
    options = {
        { key = "width", kind = "range", label = "Width", min = LOW, max = HIGH, step = STEP,
            shown = function(db) return barShown(db) or comboShown(db) end },
        { key = "health", kind = "select", label = "Health bar", values = {
            { value = "screen", label = "On screen" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "healthText", kind = "toggle", label = "Show health percent", shown = healthShown },
        { key = "healthHeight", kind = "range", label = "Health bar height", min = 8, max = 40, step = 1, beside = "healthText", shortLabel = "Height" },
        { key = "lowHealth", kind = "range", label = "Pulse below this health % (0: never)", min = 0, max = 50, step = 5,
            shown = healthShown },
        { key = "energy", kind = "select", label = "Energy bar", values = {
            { value = "screen", label = "On screen" },
            { value = "plate", label = "Below target nameplate" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "text", kind = "toggle", label = "Show energy value", shown = energyShown },
        { key = "height", kind = "range", label = "Energy bar height", min = 6, max = 40, step = 1, beside = "text", shortLabel = "Height" },
        { key = "costMarks", kind = "toggle", label = "Energy cost marks", shown = energyShown },
        { key = "energyOffset", kind = "offset", label = "Energy bar offset", min = -100, max = 100, beside = "costMarks",
            shown = energyOnPlate },
        { key = "gcd", kind = "toggle", label = "Global cooldown on the energy bar", shown = energyShown },
        { key = "readyGlow", kind = "select", label = "Light the energy at the cost of", shown = energyShown,
            values = readyChoices },
        { key = "riposte", kind = "toggle", label = "Riposte cue after a parry", shown = barShown },
        { key = "riposteSound", kind = "sound", label = "Sound when the Riposte cue lights", beside = "riposte" },
        { key = "kick", kind = "toggle", label = "Kick cue when the target casts", shown = barShown },
        { key = "kickSound", kind = "sound", label = "Sound when Kick is ready again during a cast", beside = "kick" },
        { key = "rangeDim", kind = "toggle", label = "Dim energy and combo points out of melee range",
            shown = partOnScreen },
        { key = "swing", kind = "toggle", label = "Swing timer under the bars" },
        { key = "distanceFrom", kind = "range", label = "Yards to a warrior, from (0: never)", min = 0, max = 40,
            step = 5, beside = "swing", shortLabel = "Yards" },
        { key = "combo", kind = "select", label = "Combo points", values = {
            { value = "with-energy", label = "Above the bars" },
            { value = "below-energy", label = "Below the bars" },
            { value = "separate", label = "Separate on screen" },
            { value = "hidden", label = "Hidden" },
        } },
        { key = "comboPlate", kind = "select", label = "Combo points on target nameplate", values = {
            { value = "none", label = "None" },
            { value = "above", label = "Above" },
            { value = "below", label = "Below" },
        } },
        { key = "comboFullGlow", kind = "toggle", label = "Glow at full combo points", shown = comboShown },
        { key = "comboSize", kind = "range", label = "Combo point size", min = 8, max = 32, step = 1, beside = "comboFullGlow", shortLabel = "Size" },
        { key = "comboFullSound", kind = "sound", label = "Sound at full combo points", shown = comboShown },
        { key = "comboOffset", kind = "offset", label = "Combo points offset", min = -100, max = 100,
            shown = comboOnPlate },
        { key = "comboEffect", kind = "select", label = "Combo animation", shown = comboShown, values = {
            { value = "theme", label = "Theme's own" },
            { value = "pop", label = "Pop" },
            { value = "flash", label = "Flash" },
            { value = "ring", label = "Shockwave ring" },
            { value = "shine", label = "Shine sweep" },
            { value = "sparks", label = "Spark burst" },
            { value = "none", label = "None" },
        } },
    },
})

-- Only the screen stack owns the saved mover. The plate gets its own holder so health never follows the target.
local screen, plate, health, bar, pips, platePips, swing, cue, kick, kickSwipe, distance
-- The settings as last applied, for the sounds and cues that events ring.
local settings
local hpHeight, barHeight
-- platePlace: where the second row of points stands on the target's plate, "none", "above" or "below".
local events, plates, where, side, platePlace, onPlate, plateOffset, comboOffset
-- marksOn and readyAt: the marks and the ready light as last applied.
local marksOn, readyAt = false, "off"
-- The swing timer's own listener, a frame that registers PLAYER_SWING when the swing timer is on, and whether the
-- client took the registration; the swing under way: its length and when it lands, in GetTime seconds.
local swingEvents, swingHeard, swingLength, swingEnd
-- The bar the Riposte cue stands beside, nil while the cue is off; the look again at the end of Riposte's window;
-- whether the cue shows from a plain answer now, so its sound rings once as it lights.
local cueHost, recheck, riposteLit
-- The bar the Kick cue stands beside, nil while the cue is off; the target's cast events. kickTracker: a hidden
-- Cooldown that runs Kick's own cooldown, whose OnCooldownDone is the moment Kick is ready again
-- (Plater/Plater_Interrupts.lua:101-130); kickCooling, whether it runs one now.
local kickHost, castEvents, kickTracker, kickCooling
-- The last combo count that read plain, nil after a secret one; when the row last filled, in GetTime seconds.
local lastPoints, fullSince
-- Whether the energy bar shows the global cooldown, as last applied.
local gcdOn
-- Whether the range dims the parts on the screen, as last applied; the look at the range while there is a target.
local rangeOn, ranging
-- From how many yards the distance to the target shows over the bars, nil for never, as last applied.
local distanceFrom
-- Whether the parts show test mode's samples, in place of the player's values; the subscription to test mode.
local testing, tests

-- The client's value of curve at the player's share of health, secret in combat: the health bar colors itself and
-- writes its percent from it.
local function healthShare(curve) return UnitHealthPercent("player", true, curve) end

local function updateHealth()
    if testing then return end
    health:SetRange(0, UnitHealthMax("player"))
    health:SetValue(UnitHealth("player"))
end

-- Energy, its cap and the combo points may be secret, so they go into the widgets unread.
local function updateEnergy()
    if testing then return end
    bar:SetRange(0, UnitPowerMax("player", ENERGY))
    bar:SetValue(UnitPower("player", ENERGY))
end

-- instant for a count that changed without a point gained or spent, such as on a new target. A plain count that
-- fills the row rings the full sound, unless it came with the target; a secret one is passed on unread and leaves no
-- last count, so neither the sound nor the waste flash can fire on a guess.
local function updateCombo(instant)
    if testing then return end
    local points = GetComboPoints("player", "target")
    pips:SetValue(points, instant)
    platePips:SetValue(points, instant)
    if Secret.Is(points) or type(points) ~= "number" then
        lastPoints = nil
        return
    end
    local filled = points >= FULL and not (lastPoints and lastPoints >= FULL)
    if filled then fullSince = GetTime() end
    if filled and lastPoints and not instant and settings then Sound.Play(settings.comboFullSound) end
    lastPoints = points
end

-- A builder that lands on a full row wastes its point: the rows flash, unless the player wants no combo animation.
-- Only where the count reads plain.
local function castDone(_, _, spellID)
    if not settings or settings.comboEffect == "none" or Secret.Is(spellID) or not BUILDERS[spellID] then return end
    if lastPoints and lastPoints >= FULL and GetTime() - fullSince > WASTE_GRACE then
        pips:Waste()
        platePips:Waste()
    end
end

-- Reads what each ability's highest known rank costs. An ability the player does not know has no cost; one whose cost
-- reads secret keeps the last plain one. True when a cost changed.
local function readCosts()
    local changed = false
    for _, ability in ipairs(ABILITIES) do
        local name = ability[1]
        local before = costs[name]
        costs[name] = costNow(name)
        changed = changed or costs[name] ~= before
    end
    return changed
end

-- One mark per distinct cost, the cheapest first, and the light at the chosen ability's cost while it has one.
local function applyCosts()
    local marks, seen = {}, {}
    for _, name in ipairs(marksOn and MARKED or {}) do
        local cost = costs[name]
        if cost and not seen[cost] then
            seen[cost] = true
            marks[#marks + 1] = cost
        end
    end
    table.sort(marks)
    bar:SetMarks(marks)
    bar:SetReady(costs[readyAt])
end

local function spellsChanged()
    readCosts()
    applyCosts()
end

-- The Riposte cue shows while Riposte is usable, or would be but for energy, and not cooling down: after a parry.
-- isActive and isOnGCD never read secret (SpellSharedDocumentation.lua). IsSpellUsable is not secret by the API docs
-- but unprobed in combat: a secret answer shows the cue and hands the answer to the client for its alpha, as
-- UltimateRogue does (Modules/Alerts.lua:209-234). Lua cannot join two secret answers, so then the cue follows
-- isUsable alone and stays unseen while only energy is short. The sound rings as the cue lights from a plain answer.
local function updateRiposte()
    local shown, gated, gate = false, false, nil
    if cueHost and C_SpellBook.IsSpellKnown(RIPOSTE) then
        local usable, noPower = C_Spell.IsSpellUsable(RIPOSTE)
        local cooldown = C_Spell.GetSpellCooldown(RIPOSTE)
        if not (cooldown and cooldown.isActive and not cooldown.isOnGCD) then
            if Secret.Is(usable) then
                gated, gate = true, usable
            elseif usable then
                shown = true
            elseif Secret.Is(noPower) then
                gated, gate = true, noPower
            else
                shown = noPower == true
            end
        end
    end
    cue:SetShown(shown or gated)
    if gated then cue:SetAlphaFromBoolean(gate, 1, 0) else cue:SetAlpha(1) end
    if shown and not riposteLit then Sound.Play(settings.riposteSound) end
    riposteLit = shown
    if recheck then recheck:Cancel() end
    recheck = (shown or gated) and C_Timer.NewTimer(RIPOSTE_WINDOW, updateRiposte) or nil
end

-- A living target the player can attack. A secret or refused answer counts as attackable, as on the Sap Helper's marks.
local function enemyTarget(unit)
    unit = unit or "target"
    if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then return false end
    local ok, enemy = pcall(UnitCanAttack, "player", unit)
    return not ok or Secret.Is(enemy) or enemy == true
end

-- Whether the target casts or channels now, that cast's notInterruptible and its castBarID, which may be nil.
-- isTradeskill never reads secret (UnitDocumentation.lua), so it tells plainly whether a cast runs; notInterruptible reads secret for every unit but
-- the player and the pet (SecretWhenUnitSpellCastRestricted) and may be nil. The calls run protected: their unit is a
-- UnitTokenPvPRestrictedForAddOns, which the client may refuse in a PvP match.
local function targetCast()
    local ok, _, _, _, _, _, trade, _, locked, _, id = pcall(UnitCastingInfo, "target")
    if ok and (Secret.Is(trade) or trade ~= nil) then return true, locked, id end
    ok, _, _, _, _, _, trade, locked, _, _, _, id = pcall(UnitChannelInfo, "target")
    if ok and (Secret.Is(trade) or trade ~= nil) then return true, locked, id end
    return false
end

-- The Kick cue shows while an attackable target casts or channels and the player knows Kick. notInterruptible goes
-- to its alpha, through the client when it is secret, so a cast Kick cannot stop leaves the cue unseen. Kick's own
-- cooldown runs on it as the client's swipe, since Lua cannot read it in combat. ended: a stop event, after which the
-- target casts nothing, unless endedID, the castBarID it names, plainly differs from the cast's under way
-- (CastingBarFrame.lua compares the two).
local function updateKick(ended, endedID)
    local id = kickHost and knownRank("kick")
    local casting, locked, castID = false, nil, nil
    if id and enemyTarget() then casting, locked, castID = targetCast() end
    if ended and (Secret.Is(endedID) or Secret.Is(castID) or not endedID or not castID or endedID == castID) then
        casting = false
    end
    kick:SetShown(casting)
    if not casting then return end
    if Secret.Is(locked) then kick:SetAlphaFromBoolean(locked, 0, 1) else kick:SetAlpha(locked and 0 or 1) end
    local duration = C_Spell.GetSpellCooldownDuration(id, true)
    if duration then kickSwipe:SetCooldownFromDurationObject(duration) else kickSwipe:Clear() end
end

-- Kick is ready again: the sound rings while the cue is on and an attackable target casts something Kick can stop. A
-- notInterruptible that reads secret cannot be weighed in Lua, so such a cast rings too.
local function kickReady()
    if not (kickHost and settings.kickSound and enemyTarget()) then return end
    local casting, locked = targetCast()
    if casting and (Secret.Is(locked) or not locked) then Sound.Play(settings.kickSound) end
end

-- Runs Kick's own cooldown on the hidden tracker. isActive and isOnGCD never read secret, so Lua knows whether Kick
-- cools; the time goes to the client as a duration object. A cooldown that ends with no OnCooldownDone, cut short or
-- seen ended by this look first, counts as ready here.
local function trackKick()
    local id = knownRank("kick")
    local cooldown = id and C_Spell.GetSpellCooldown(id)
    if cooldown and cooldown.isActive and not cooldown.isOnGCD then
        local duration = C_Spell.GetSpellCooldownDuration(id, true)
        if duration then kickTracker:SetCooldownFromDurationObject(duration) end
        kickCooling = true
    elseif kickCooling then
        kickCooling = false
        kickTracker:Clear()
        kickReady()
    end
end

-- The global cooldown drains along the energy bar while it runs; isActive never reads secret, its time goes to the
-- client.
local function updateGcd()
    local cooldown = gcdOn and C_Spell.GetSpellCooldown(GCD)
    bar:SetSweep(cooldown and cooldown.isActive and C_Spell.GetSpellCooldownDuration(GCD) or nil)
end

-- The energy and the combo points on the screen dim while an attackable, living target stands out of Sinister Strike's
-- reach; health, which matters at any range, does not. IsSpellInRange is not secret by the API docs; a secret answer
-- goes to the alpha through the client, so Lua never reads it. No answer (nil), no dimming. Parts on the target's plate
-- keep the plate's own look: the nameplate addon fades the plate with range itself.
local function updateRange()
    local reach = rangeOn and knownRank("sinisterStrike")
    local inRange = true
    if reach and enemyTarget() then
        local answer = C_Spell.IsSpellInRange(reach, "target")
        if Secret.Is(answer) or answer == false then inRange = answer end
    end
    for frame, dims in pairs({ [bar] = not onPlate, [pips] = where == "screen" or not onPlate }) do
        if dims and Secret.Is(inRange) then
            frame:SetAlphaFromBoolean(inRange, 1, DIM)
        else
            frame:SetAlpha(dims and inRange == false and DIM or 1)
        end
    end
end

-- The enemy player to kite, or nil: the focus, else the target, if he uses rage, so a warrior or a bear. The client hides
-- an enemy's class in a battleground, but UnitPowerType is not secret by its docs.
local function toKite()
    for _, unit in ipairs({ "focus", "target" }) do
        if enemyTarget(unit) and UnitIsPlayer(unit) then
            local ok, _, power = pcall(UnitPowerType, unit)
            if ok and not Secret.Is(power) and power == "RAGE" then return unit end
        end
    end
end

-- The yards to him, over the bars: a step such as "10-15", as the client tells no exact distance, green where he cannot
-- charge, too close for it or too far. Nearer than distanceFrom, and with no answer, nothing.
local function updateDistance()
    if testing then return end
    local unit = distanceFrom and toKite()
    local yards, nearer
    if unit then yards, nearer = platform.Range(unit) end
    local far = yards ~= nil and nearer >= distanceFrom
    if far then
        distance:SetText(yards == math.huge and nearer .. "+" or nearer .. "-" .. yards)
        distance:SetTone((yards <= data.charge.min or nearer >= data.charge.max) and "good" or "normal")
    end
    distance:SetShown(far)
end

-- Looks at the range now, and every RANGE_TICK seconds while there is a target and the range dims or the yards show.
local function watchRange()
    if ranging then ranging:Cancel() end
    local function look()
        updateRange()
        updateDistance()
    end
    ranging = (rangeOn and UnitExists("target") or distanceFrom and (UnitExists("target") or UnitExists("focus")))
        and C_Timer.NewTicker(RANGE_TICK, look) or nil
    look()
end

-- Costs change without SPELLS_CHANGED: on Forever Sinister Strike costs 30 out of combat and 40 in it (/rui probe).
local function usableChanged()
    if readCosts() then applyCosts() end
    updateRiposte()
end

-- A plain, positive number of seconds, or nil.
local function seconds(value)
    if Secret.Is(value) or type(value) ~= "number" or value <= 0 then return nil end
    return value
end

-- Between swings the bar keeps its row, empty and unseen.
local function swingIdle()
    swingEnd = nil
    if swingEvents then swingEvents:SetScript("OnUpdate", nil) end
    swing:SetAlpha(0)
end

local function swingTick()
    local left = swingEnd - GetTime()
    if left <= 0 then
        swingIdle()
        return
    end
    swing:SetValue(swingLength - left)
end

-- A main-hand swing: the bar fills until the next one lands. A length that reads secret falls back to the weapon's
-- speed; with no plain length the swing is not shown.
local function onSwing(duration, kind)
    if Secret.Is(kind) or kind ~= MAIN_HAND then return end
    local length = seconds(duration) or seconds((UnitAttackSpeed("player")))
    if not length then return end
    swingLength, swingEnd = length, GetTime() + length
    swing:SetRange(0, length)
    swing:SetValue(0)
    swing:SetAlpha(1)
    swingEvents:SetScript("OnUpdate", swingTick)
end

-- Listens for swings while the swing timer is on. A client without PLAYER_SWING refuses the registration, and then
-- the swing timer shows nothing and takes no row.
local function listenSwing(on)
    if not swingEvents then
        swingEvents = CreateFrame("Frame")
        swingEvents:SetScript("OnEvent", function(_, _, duration, kind) onSwing(duration, kind) end)
    end
    if on and not swingHeard then
        swingHeard = pcall(swingEvents.RegisterEvent, swingEvents, "PLAYER_SWING")
    elseif not on and swingHeard then
        swingEvents:UnregisterEvent("PLAYER_SWING")
        swingHeard = false
    end
    swingIdle()
end

local function updateAll()
    updateHealth()
    updateEnergy()
    updateCombo(true)
    updateRiposte()
    updateKick()
    trackKick()
end

local function sampleShare(curve) return curve:Evaluate(SAMPLE_HEALTH) end

-- Test mode on: the bars, the points and the swing timer show the samples. Off: the player's values again, in combat
-- too, as the widgets take secret values.
local function showTest(on)
    testing = on
    if on then
        health:SetShare(sampleShare)
        health:SetRange(0, 1)
        health:SetValue(SAMPLE_HEALTH)
        bar:SetRange(0, 100)
        bar:SetValue(SAMPLE_ENERGY)
        pips:SetValue(SAMPLE_POINTS, true)
        swing:SetRange(0, 1)
        swing:SetValue(SAMPLE_SWING)
        swing:SetAlpha(1)
        distance:SetText("5-8")
        distance:SetTone("good")
        distance:SetShown(distanceFrom ~= nil)
    else
        updateDistance()
        health:SetShare(healthShare)
        swingIdle()
        updateAll()
    end
end

local function hide(frame)
    ui.anchors.Unpin(frame)
    frame:Hide()
end

-- Stack from the top down: the points when they stand over the bars, health, the energy, the points when they stand
-- under them, the swing timer. span pixels wide. Sizes come from options, never from a secret plate. The swing timer
-- goes last, so its row, unseen between swings, leaves no gap between the bars. False, and the holder hidden, when
-- nothing stands in it.
local function arrange(holder, span, hasHealth, hasEnergy, held, hasSwing)
    local rows, height = {}, 0
    local function add(frame, size)
        if height > 0 then height = height + GAP end
        rows[#rows + 1] = { frame = frame, y = -height }
        height = height + size
    end
    if held and side == "TOP" then add(pips, pips.side) end
    if hasHealth then add(health, hpHeight) end
    if hasEnergy then add(bar, barHeight) end
    if held and side == "BOTTOM" then add(pips, pips.side) end
    if hasSwing then add(swing, SWING_HEIGHT) end
    if height == 0 then hide(holder); return false end
    holder:SetSize(span, height)
    for _, row in ipairs(rows) do
        local frame = row.frame
        frame:SetParent(holder)
        frame:ClearAllPoints()
        frame:SetPoint("TOP", holder, "TOP", 0, row.y)
        frame:Show()
    end
    return true
end

-- Use only the last applied placements. Saved options can change during combat before the layout is rebuilt.
local function follow()
    if onPlate then Nameplates.Below(plate, "target", ENERGY_ORDER, GAP, plateOffset) end
    if platePlace == "below" then Nameplates.Below(platePips, "target", PIPS_ORDER, GAP, comboOffset) end
    if platePlace == "above" then Nameplates.Attach(platePips, "target", "TOP", GAP, comboOffset) end
end

function Resources:OnEnable(db)
    if not screen then
        screen = CreateFrame("Frame", nil, UIParent)
        plate = CreateFrame("Frame", nil, UIParent)
        health = ui.Bar(screen, { kind = "health", text = true, flow = true })
        health:SetShare(healthShare)
        bar = ui.Bar(screen, { kind = "energy", text = true, flow = true })
        pips = ui.Pips(screen, { count = 5 })
        platePips = ui.Pips(UIParent, { count = 5 })
        swing = ui.Bar(screen, { kind = "duration" })
        distance = ui.Label(screen, { size = "big" })
        distance:SetPoint("BOTTOM", screen, "TOP", 0, 16)
        distance:Hide()
        cue = ui.Icon(screen, { icon = C_Spell.GetSpellTexture(RIPOSTE) })
        cue:Hide()
        kick = ui.Icon(screen, { icon = C_Spell.GetSpellTexture(data.spells.kick[1]) })
        kickSwipe = CreateFrame("Cooldown", nil, kick, "CooldownFrameTemplate")
        kickSwipe:SetAllPoints(kick)
        kickSwipe:SetHideCountdownNumbers(true)
        kick:Hide()
        -- The template spans its parent; the tracker only needs to run, unseen.
        kickTracker = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
        kickTracker:ClearAllPoints()
        kickTracker:SetSize(1, 1)
        kickTracker:SetPoint("TOPLEFT", UIParent, "TOPLEFT")
        kickTracker:SetAlpha(0)
        kickTracker:SetDrawEdge(false)
        kickTracker:SetDrawBling(false)
        kickTracker:SetScript("OnCooldownDone", function()
            if not kickCooling then return end
            kickCooling = false
            kickReady()
        end)
    end
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_HEALTH = updateHealth,
        UNIT_MAXHEALTH = updateHealth,
        UNIT_POWER_FREQUENT = function(_, power)
            if power == "COMBO_POINTS" then updateCombo() else updateEnergy() end
        end,
        UNIT_MAXPOWER = updateEnergy,
        PLAYER_ENTERING_WORLD = function()
            updateAll()
            swingIdle()
        end,
        COMBO_TARGET_CHANGED = function() updateCombo(true) end,
        PLAYER_FOCUS_CHANGED = watchRange,
        PLAYER_TARGET_CHANGED = function()
            follow()
            updateCombo(true)
            updateKick()
            watchRange()
        end,
        SPELLS_CHANGED = function()
            spellsChanged()
            updateRiposte()
            updateKick()
        end,
        CHARACTER_POINTS_CHANGED = spellsChanged,
        SPELL_UPDATE_USABLE = usableChanged,
        SPELL_UPDATE_COOLDOWN = function()
            updateRiposte()
            updateKick()
            trackKick()
            updateGcd()
        end,
        UNIT_SPELLCAST_SUCCEEDED = castDone,
    }, "player")
    local function look() updateKick() end
    local function ended(_, _, _, castBarID) updateKick(true, castBarID) end
    local function broken(_, _, _, _, castBarID) updateKick(true, castBarID) end
    castEvents = platform.Events.Listen({
        UNIT_SPELLCAST_START = look,
        UNIT_SPELLCAST_CHANNEL_START = look,
        UNIT_SPELLCAST_INTERRUPTIBLE = look,
        UNIT_SPELLCAST_NOT_INTERRUPTIBLE = look,
        UNIT_SPELLCAST_STOP = ended,
        UNIT_SPELLCAST_CHANNEL_STOP = broken,
        UNIT_SPELLCAST_FAILED = ended,
        UNIT_SPELLCAST_INTERRUPTED = broken,
    }, "target")
    plates = Nameplates.Watch({ added = follow, removed = follow })
    updateAll()
    tests = ui.anchors.OnTest(showTest)
end

-- An offset moves its part only while the part stands on the target's plate, where its row shows; on the screen the
-- player drags the frame, and the saved offset waits for the part to go back to the plate. The energy's offset moves
-- the points it holds along; the points' offset moves only their row on the plate.
function Resources:OnSettings(db)
    settings = db
    local span = db.width
    where, side = unpack(PIPS[db.combo])
    platePlace = db.comboPlate
    onPlate = energyOnPlate(db)
    comboOffset = comboOnPlate(db) and db.comboOffset or NO_OFFSET
    -- Leave room for the value font even on the thinnest bars.
    hpHeight = db.healthText and math.max(db.healthHeight, 14) or db.healthHeight
    barHeight = db.text and math.max(db.height, 14) or db.height
    health:SetSize(span, hpHeight)
    health:SetTextShown(db.healthText)
    health:SetShown(db.health == "screen")
    health:SetLow(db.lowHealth > 0 and db.lowHealth / 100 or nil)
    marksOn, readyAt = db.costMarks, db.readyGlow
    spellsChanged()
    bar:SetTextShown(db.text)
    bar:SetSize(span, barHeight)
    bar:SetShown(db.energy ~= "hidden")
    for _, row in ipairs({ pips, platePips }) do
        row:SetPipSize(db.comboSize, span)
        row:SetEffect(db.comboEffect)
        row:SetFullGlow(db.comboFullGlow)
    end
    listenSwing(db.swing)
    swing:SetSize(span, SWING_HEIGHT)
    swing:SetShown(swingHeard == true)
    local held = where == "energy"
    if held then ui.anchors.Unpin(pips) end
    if where == "hidden" then hide(pips) end
    if platePlace == "none" then hide(platePips) end
    if arrange(screen, span, db.health == "screen", db.energy == "screen", held and not onPlate, swingHeard) then
        Column.Dock(screen, "resources")
        screen:Show()
    end
    plateOffset = db.energyOffset
    if onPlate then arrange(plate, span, false, true, held) else hide(plate) end
    if where == "screen" then
        ui.anchors.Screen(pips, db.comboLayout, "Combo Points")
        pips:Show()
    end
    -- The cues stand left of the bars, centred on health and energy together (Column.Cue): Riposte's next to them, Kick's
    -- left of Riposte's, or in its place while the Riposte cue is off. The settings alone place them, so a cue never
    -- moves in a fight.
    local host = db.energy ~= "hidden" and bar or db.health == "screen" and health or nil
    cueHost, kickHost = db.riposte and host or nil, db.kick and host or nil
    if host then
        local above = host == bar and not onPlate and db.health == "screen" and hpHeight or 0
        for icon, n in pairs({ [cue] = 1, [kick] = db.riposte and 2 or 1 }) do
            local size, x, y = Column.Cue(n, host == bar and barHeight or hpHeight, above, GAP, onPlate)
            icon:SetParent(host)
            icon:SetSize(size, size)
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT", host, "LEFT", x, y)
        end
    end
    updateRiposte()
    updateKick()
    gcdOn = db.gcd and db.energy ~= "hidden"
    updateGcd()
    rangeOn, distanceFrom = db.rangeDim, db.distanceFrom > 0 and db.distanceFrom or nil
    if testing then distance:SetShown(distanceFrom ~= nil) end
    watchRange()
    follow()
end

function Resources:OnDisable()
    if events then events.Stop() end
    if castEvents then castEvents.Stop() end
    if plates then plates.Stop() end
    if recheck then recheck:Cancel() end
    if ranging then ranging:Cancel() end
    recheck, cueHost, kickHost, ranging, riposteLit, kickCooling, gcdOn = nil, nil, nil, nil, nil, nil, nil
    lastPoints = nil
    if tests then tests.Stop() end
    if testing then showTest(false) end
    if screen then
        kickTracker:Clear()
        bar:SetSweep(nil)
        bar:SetAlpha(1)
        pips:SetAlpha(1)
        listenSwing(false)
        distance:Hide()
        cue:Hide()
        kick:Hide()
        hide(screen)
        hide(plate)
        hide(pips)
        hide(platePips)
    end
end
