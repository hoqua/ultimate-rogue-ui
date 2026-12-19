-- Sap on up to two targets, as rows at the top of the shared timer list. The client hides aura timers in combat, so
-- each Sap gets a slot keyed by who its target is and a timer from your own cast, as long as diminishing returns leave
-- it: a Sap or Gouge on the same player within the DR window shortens the next Sap to a half, then a quarter, and then
-- the player is immune (platform.Diminish; mobs have no DR). Whenever auras are readable, the target, the focus or a
-- nameplate of the slot's target tells the Sap's real end, and a slot whose Sap broke early leaves.
-- For the current target and the focus the client's own aura rows stand in for the slot's row: the exact time in combat
-- and in a match too, where Lua reads no aura. The slot's row hides while one of them does, so one Sap never shows
-- twice; with the focus on the target only the target's row stays.
-- Where Lua reads no aura, as in a battleground, damage breaks a Sap unseen. But the target's UNIT_COMBAT says WOUND
-- when it takes damage, and that ends the slot of the target as a break (platform.Strikes). Off the target,
-- Sap lands only on a unit out of combat, and the damage that breaks it puts the unit in combat: while a unit of the
-- slot's target is in sight and its combat flag reads, the flag turning on after it read off ends the slot as a break.
-- A Sap the target's words say missed takes no slot and counts no DR, and a Gouge that missed counts none either.
-- A Sap or Gouge through a focus, mouseover or arena macro counts on the enemy it went to (platform.CastTarget); only
-- the target's words can say it missed.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish

local MAX_SLOTS = 2
-- The aura lands a moment after the cast succeeds, so a younger slot is not checked against it yet.
local SETTLE = 1
local TICK = 0.1
-- The timer list puts every Lua row above its aura rows, so the slots' rows lead it; the client's rows for the target
-- and the focus come next, before the trackers' bars (orders 10 and up).
local ORDER = 1
local CATEGORY = Diminish.Category(data.spells.sap[1])
-- The spells that count towards Sap's DR: every rank of Sap and Gouge.
local SPELLS = {}
for _, id in ipairs(data.drCategories[CATEGORY]) do SPELLS[id] = true end

-- Sap's rows lead the timer list, so its settings stand on the Timers tab with the other timers, first, as a timer of
-- theirs does: its checkbox with its bar color beside it, then its sound.
local function on(db) return db.enabled end

local Sap = platform.Feature("sap", {
    title = "Sap",
    tab = "timers",
    icon = { spell = data.spells.sap[1] },
    description = "Two Saps count down off target too, so you Sap again before the enemy wakes.",
    -- sound and color default to nil: the timer list's sound and the theme's color of Sap.
    defaults = {
        enabled = true,
        exactTarget = true,
    },
    -- Sap's options show while Sap is on: they do nothing while it is off.
    options = {
        { key = "color", kind = "color", label = "Sap bar color", themeKind = "sap", beside = "enabled", shown = on },
        { key = "sound", kind = "timerSound", label = "Sap sound", beside = "enabled", shown = on },
        -- The saved key keeps its name from when the option covered the target alone.
        { key = "exactTarget", kind = "toggle", label = "Exact Sap timer on target and focus", shown = on },
    },
})

-- slots[i] = { id, key, name, spellID, startedAt, expires, duration, calm }: id says who the target is, its GUID or,
-- for a player whose GUID the client hides as in battlegrounds, its full name (Diminish.Key, mobs counted); key is its
-- DR key, nil for a mob; startedAt and expires are GetTime() seconds, duration the length of the row's bar; calm is nil
-- until the target's combat flag first reads after the cast settled, then whether it read out of combat; false from
-- the cast on when the flag read in combat at the cast. All plain.
local slots = {}
-- Units that can show a sapped target: the target, the focus and every nameplate on screen.
local function newUnits() return { target = true, focus = true } end
local units = newUnits()
local settings, rows, targetRow, focusRow, tracker, events, casts, strikes, plates, gate, ticker
-- Whether the focus's row is suppressed now because the focus is the target.
local focusMuted = false
-- Whether this zone already heard that the client hides who a Sap went to.
local toldHidden = false

-- Who a unit is, as slots know it, or nil when the client tells neither its GUID nor, for a player, its name.
local function idOf(unit)
    return Diminish.Key(unit, true)
end

-- A new Sap on a sapped target refreshes its slot; on a third target it takes the oldest slot. Returns the slot it
-- took the place of, or nil.
local function place(slot)
    local at = #slots + 1
    for i, other in ipairs(slots) do
        if other.id == slot.id then at = i end
    end
    if at > MAX_SLOTS then
        at = 1
        for i, other in ipairs(slots) do
            if other.startedAt < slots[at].startedAt then at = i end
        end
    end
    local replaced = slots[at]
    slots[at] = slot
    return replaced
end

-- A Sap that did not land: its slot goes, and the slot it took the place of, replaced, comes back.
local function unplace(slot, replaced)
    for i, other in ipairs(slots) do
        if other == slot then
            if replaced then slots[i] = replaced else table.remove(slots, i) end
            return
        end
    end
end

local function unitWith(id)
    for unit in pairs(units) do
        if idOf(unit) == id then return unit end
    end
end

-- What unit, the slot's target, says of the Sap: false when it plainly has none, the aura when it is the player's and
-- its end reads, nil when nothing is known: no such unit in sight, a read the client refuses, a secret answer, or
-- another rogue's Sap.
local function look(slot, unit)
    if not unit then return nil end
    local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, slot.spellID)
    if not ok or Secret.Is(aura) then return nil end
    if aura == nil then return false end
    -- sourceUnit, not isFromPlayerOrPlayerPet: that one is true for every player's aura, another rogue's Sap too.
    local source, expires = aura.sourceUnit, aura.expirationTime
    if Secret.Is(source) or Secret.Is(expires) or source ~= "player" or type(expires) ~= "number" or expires <= 0 then
        return nil
    end
    return aura
end

-- The unit's combat flag when it reads; nil when the client refuses it or keeps it secret.
local function inCombat(unit)
    local ok, flag = pcall(UnitAffectingCombat, unit)
    if not ok or Secret.Is(flag) or type(flag) ~= "boolean" then return nil end
    return flag
end

-- Whether the slot's target, seen as unit, turned to combat after its flag read out of combat: damage broke the Sap.
-- The first flag that reads once the cast settled sets calm, so a client that flags a sapped target in combat as the
-- Sap lands never ends a slot; a flag that reads in combat first never counts for this slot.
local function brokeIntoCombat(slot, unit, now)
    if not unit or slot.calm == false or now - slot.startedAt < SETTLE then return false end
    local flag = inCombat(unit)
    if flag == nil then return false end
    if slot.calm == nil then
        slot.calm = not flag
        return false
    end
    return flag
end

-- Whether the focus is the target: the client's comparison, or the two ids where it keeps that secret.
local function focusIsTarget()
    local ok, same = pcall(UnitIsUnit, "focus", "target")
    if ok and not Secret.Is(same) then return same == true end
    local focus = idOf("focus")
    return focus ~= nil and focus == idOf("target")
end

-- A slot's row hides while the client's row for the target or the focus is live and shows that slot's target; a unit
-- the client will not name hides none. Where the client's button reads, out of combat, it must show an aura too: in
-- the game two Saps once showed one row, the client's row for the sapped target empty and the slot's row hidden
-- behind it. In combat the button does not read, and a live row hides the slot as before. The ticker renders every
-- TICK, so a row the client fills a frame later takes the slot's place then. It runs on every target and focus change, and after every gate event: the
-- client's rows turn live once the gate lets them be built, at the end of a match or an encounter, and a focus row
-- suppressed or let go in combat changes after it, and the slot's row must follow in the same moment.
local function render()
    local hidden = {}
    for unit, row in pairs({ target = targetRow, focus = focusRow }) do
        local id = row:Showing() ~= false and idOf(unit)
        if id then hidden[id] = true end
    end
    for i, row in ipairs(rows) do
        local slot = slots[i]
        if slot and not hidden[slot.id] then row:SetTimer(slot.name, slot.expires, slot.duration) else row:Clear() end
    end
end

-- With the focus on the target the client would show one Sap in both its rows, so the focus's row is suppressed and
-- the target's stays. The client's slot follows now, or after combat.
local function unitsChanged()
    local mute = focusIsTarget()
    if mute ~= focusMuted then
        focusMuted = mute
        focusRow:SetSuppressed(mute)
    end
    render()
end

-- The aura's end corrects the slot, and the DR window with it.
local function correct(slot, aura)
    slot.expires = aura.expirationTime
    local duration = aura.duration
    if not Secret.Is(duration) and type(duration) == "number" and duration > 0 then slot.duration = duration end
    if slot.key then tracker:Ended(slot.key, CATEGORY, slot.startedAt, slot.expires) end
end

-- Ends slot i with its sound. With broke, its Sap broke at now, and the DR window closes drReset after now.
local function finish(i, broke, now)
    local slot = table.remove(slots, i)
    if broke and slot.key then tracker:Ended(slot.key, CATEGORY, slot.startedAt, now) end
    platform.Sound.Play(ui.TimerList("timers"):SoundOf(settings.sound))
end

-- An aura that reads decides; where none does, the combat flag of a unit of the slot's target may tell a break.
local function tick()
    local now = GetTime()
    local verify = platform.Gate.Allows("auraRead")
    for i = #slots, 1, -1 do
        local slot = slots[i]
        local unit = unitWith(slot.id)
        local seen
        if verify and now - slot.startedAt >= SETTLE then seen = look(slot, unit) end
        if seen then correct(slot, seen) end
        local broke = seen == false or (seen == nil and brokeIntoCombat(slot, unit, now))
        if broke or now >= slot.expires then finish(i, broke, now) end
    end
    render()
    if #slots == 0 then
        ticker:Cancel()
        ticker = nil
    end
end

-- The target, id, took damage at: its Sap broke then, and its DR window closes drReset after, with a slot or without.
local function onWound(id, at)
    tracker:Wounded(id, at)
    for i = #slots, 1, -1 do
        if slots[i].id == id and slots[i].startedAt <= at then finish(i, true, at) end
    end
    render()
end

-- A slot for the Sap spellID just cast on unit, with its DR key and share, and the slot it took the place of; nil
-- when the Sap takes none. A unit the client names neither way takes none, said once a zone.
local function start(spellID, unit, key, share, now)
    if not data.sapDurations[spellID] then return end
    local id = idOf(unit)
    if not id then
        local ok, guid = pcall(UnitGUID, unit)
        if not toldHidden and (not ok or Secret.Is(guid)) then
            toldHidden = true
            print("|cffffd100RogueUI|r Sap: the client hides the target's GUID, so no timer started")
        end
        return
    end
    -- Immune: the Sap lands nothing, and a Sap still on the target keeps its slot.
    if share == 0 then return end
    local name = UnitName(unit)
    if Secret.Is(name) or not name then name = "Target" end
    local duration = data.sapDurations[spellID] * share
    -- Sap lands only on a target out of combat: one whose flag reads in combat now never ends by the flag.
    local calm
    if inCombat(unit) == true then calm = false end
    local slot = { id = id, key = key, name = name, spellID = spellID, startedAt = now, expires = now + duration,
        duration = duration, calm = calm }
    local replaced = place(slot)
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    render()
    return slot, replaced
end

-- Every Sap and Gouge on unit counts towards DR; a Sap also takes a slot for as long as DR leaves it. A cast on the
-- target its words say missed undoes both. A cast that went to no unit in sight counts nothing.
local function onCast(spellID, unit)
    if not unit then return end
    local now = GetTime()
    local key = Diminish.Key(unit, false)
    local share = 1
    if key then share = tracker:Apply(key, spellID, now) end
    local slot, replaced = start(spellID, unit, key, share, now)
    if unit ~= "target" then return end
    strikes.Cast(function()
        if key then tracker:Revert(key, CATEGORY, now) end
        if slot then
            unplace(slot, replaced)
            render()
        end
    end)
end

-- Two rows of the timer list, one per slot, with Sap's icon; the name on a row is its target's.
local function newRows()
    local list = ui.TimerList("timers")
    local icon = C_Spell.GetSpellTexture(data.spells.sap[1])
    local made = {}
    for i = 1, MAX_SLOTS do
        made[i] = list:Row("sap" .. i, { order = ORDER + i, kind = "sap", icon = icon })
    end
    return made
end

-- The client's row for your Sap on unit: the target, or the focus below it.
local function newClientRow(key, unit, order)
    return ui.TimerList("timers"):AuraRow(key, {
        order = order, unit = unit, filter = "HARMFUL|PLAYER", spellIDs = data.spells.sap, kind = "sap",
    })
end

function Sap:OnEnable(db)
    rows = rows or newRows()
    targetRow = targetRow or newClientRow("sapTarget", "target", ORDER)
    focusRow = focusRow or newClientRow("sapFocus", "focus", ORDER + 1)
    tracker = Diminish.Tracker()
    for _, row in ipairs(rows) do row:SetEnabled(true) end
    self:OnSettings(db)
    events = platform.Events.Listen({
        PLAYER_TARGET_CHANGED = unitsChanged,
        PLAYER_FOCUS_CHANGED = unitsChanged,
        PLAYER_ENTERING_WORLD = function() toldHidden = false end,
    })
    casts = platform.CastTarget.Watch(SPELLS, onCast)
    strikes = platform.Strikes.Watch(onWound)
    plates = ui.anchors.Nameplates.Watch({
        added = function(unit) units[unit] = true end,
        removed = function(unit) units[unit] = nil end,
    })
    gate = platform.Gate.OnChange(render)
end

function Sap:OnSettings(db)
    settings = db
    targetRow:SetEnabled(db.exactTarget)
    focusRow:SetEnabled(db.exactTarget)
    for _, row in ipairs(rows) do row:SetColor(db.color) end
    targetRow:SetColor(db.color)
    focusRow:SetColor(db.color)
    unitsChanged()
end

function Sap:OnDisable()
    if events then events.Stop() end
    if casts then casts.Stop() end
    if strikes then strikes.Stop() end
    if plates then plates.Stop() end
    if gate then gate.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    slots, units = {}, newUnits()
    if targetRow then targetRow:SetEnabled(false) end
    if focusRow then focusRow:SetEnabled(false) end
    if rows then
        render()
        for _, row in ipairs(rows) do row:SetEnabled(false) end
    end
end
