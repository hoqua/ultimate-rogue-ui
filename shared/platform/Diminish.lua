-- Diminishing returns of the rogue's own control, counted from the player's own casts: the client's DR data is off in
-- the open world (C_SpellDiminish.IsSystemSupported() is false), CC auras are secret in combat, and the combat log is
-- gone (DESIGN.md, «Диминишинг»). A control gets the share
-- ns.data.drShares gives it as the first, second or third of its category on one target, and the fourth finds the
-- target immune. The count starts over ns.data.drReset seconds after the last control of the category ends.
-- A feature that needs DR keeps a tracker of its own and feeds it the casts it hears, so features share the rules and
-- never the state: dr shows what your next control will do, sap shortens a repeated Sap.
local _, ns = ...
ns.platform = ns.platform or {}

local data = ns.data
local Secret = ns.platform.Secret

local Diminish = {}
ns.platform.Diminish = Diminish

local categoryOf = {}
for category, ids in pairs(data.drCategories) do
    for _, id in ipairs(ids) do categoryOf[id] = category end
end

-- The DR category of a plain spell ID, or nil for a spell without one.
function Diminish.Category(spellID)
    return categoryOf[spellID]
end

-- The key a unit's DR goes by: its GUID, or for a player whose GUID the client hides, as in battlegrounds, the full
-- name, which stays readable there (Drpulse/Runtime/Tracking.lua:43-47). Mobs have no DR, so a mob has a key only with
-- npcs, and only by GUID: a mob's name is not unique. Nil for a unit that is not counted or cannot be read.
function Diminish.Key(unit, npcs)
    local isPlayer = UnitIsPlayer(unit)
    if Secret.Is(isPlayer) or not (isPlayer or npcs) then return nil end
    -- A token the client refuses in a PvP match, as arenaN, reads as a hidden GUID: the name may still answer.
    local ok, guid = pcall(UnitGUID, unit)
    if ok and not Secret.Is(guid) then return guid end
    if not isPlayer then return nil end
    local name, realm = UnitName(unit)
    if Secret.Is(name) or Secret.Is(realm) or not name then return nil end
    return "name:" .. name .. "-" .. (realm or "")
end

-- How many enemies the player can keep sapped now: 2 with Quick Getaway at either rank, 1 without it. 2 when the client
-- does not tell the talent: a timer too many is better than a running Sap with none.
function Diminish.SapLimit()
    return ns.platform.TalentRank(data.quickGetaway) == 0 and 1 or 2
end

local Tracker = {}
Tracker.__index = Tracker

-- A tracker with no control counted yet. Its states: key -> category -> { count, spellID, appliedAt, endsAt, before },
-- how many controls of the category landed in the open window, the last one, when it landed and when it ends, in
-- GetTime() seconds, and the state before it landed, nil for the first: Revert goes back to it. Its saps: the player's
-- Saps that may still run, oldest first, { id, endsAt, state }, for Sapped.
function Diminish.Tracker()
    return setmetatable({ states = {}, saps = {} }, Tracker)
end

-- The state of key's category while its window is open at now. A window closed by now is dropped.
local function open(self, key, category, now)
    local target = self.states[key]
    local state = target and target[category]
    if state and now >= state.endsAt + data.drReset then
        target[category] = nil
        if next(target) == nil then self.states[key] = nil end
        return nil
    end
    return state
end

-- How many controls of category landed on key in the window open at now: 0 to #ns.data.drShares.
function Tracker:Count(key, category, now)
    local state = open(self, key, category, now)
    return state and state.count or 0
end

-- When the window of key's category open at now closes, in GetTime() seconds: ns.data.drReset after its last control
-- ends. Nil while no window is open.
function Tracker:ResetAt(key, category, now)
    local state = open(self, key, category, now)
    return state and state.endsAt + data.drReset
end

-- The share of its full length the next control of category on key gets at now: 1, 0.5, 0.25, or 0 when immune.
function Tracker:Share(key, category, now)
    return data.drShares[self:Count(key, category, now) + 1] or 0
end

-- A control, spellID, lands on key at now. Returns its share and its length in seconds: the full length from
-- ns.data.controlDurations times the share. On an immune target it lands nothing, returns 0, 0 and leaves the window.
function Tracker:Apply(key, spellID, now)
    local category = assert(categoryOf[spellID], "Diminish: a spell with no DR category")
    local share = self:Share(key, category, now)
    if share == 0 then return 0, 0 end
    local seconds = data.controlDurations[spellID] * share
    local target = self.states[key] or {}
    local before = target[category]
    target[category] = { count = (before and before.count or 0) + 1, spellID = spellID, appliedAt = now,
        endsAt = now + seconds, before = before }
    self.states[key] = target
    return share, seconds
end

-- The Sap spellID landed on id, a Diminish.Key with mobs counted, at now; key is its DR key, nil for a mob, and Apply has
-- counted it. Past the limit it wakes the enemy sapped longest ago, whose DR window then closes ns.data.drReset after
-- now. Returns a function that undoes this, for a Sap that missed.
function Tracker:Sapped(id, key, spellID, now)
    local before, woken, wokenEnd = self.saps, nil, nil
    local saps = {}
    for _, sap in ipairs(before) do
        if sap.id ~= id and now < (sap.state and sap.state.endsAt or sap.endsAt) then saps[#saps + 1] = sap end
    end
    if #saps >= Diminish.SapLimit() then
        woken = table.remove(saps, 1).state
        if woken then wokenEnd, woken.endsAt = woken.endsAt, now end
    end
    saps[#saps + 1] = { id = id, endsAt = now + data.controlDurations[spellID],
        state = key and self.states[key][categoryOf[spellID]] }
    self.saps = saps
    return function()
        self.saps = before
        if woken then woken.endsAt = wokenEnd end
    end
end

-- The control of category that landed on key at appliedAt did not land after all: a word of the target's said it missed.
-- The window goes back to what it was before it. A later control keeps its own.
function Tracker:Revert(key, category, appliedAt)
    local target = self.states[key]
    local state = target and target[category]
    if not state or state.appliedAt ~= appliedAt then return end
    target[category] = state.before
    if next(target) == nil then self.states[key] = nil end
end

-- The target, key, answered a control of category IMMUNE at now. With one control short of immunity in the window, a
-- control the tracker never saw, a teammate's, filled it: key is immune until the window closes. With fewer it is a
-- shield such as Divine Shield, not DR, and nothing changes (Drpulse/Runtime/Tracker.lua:133-141 does the same).
function Tracker:Immune(key, category, now)
    local state = open(self, key, category, now)
    if state and state.count >= #data.drShares - 1 then state.count = #data.drShares end
end

-- The control of category that landed on key at appliedAt ends at endsAt instead: it broke early, or its aura told
-- the real end. The window then closes ns.data.drReset seconds after endsAt. A later control keeps its own end.
function Tracker:Ended(key, category, appliedAt, endsAt)
    local target = self.states[key]
    local state = target and target[category]
    if state and state.appliedAt == appliedAt then state.endsAt = endsAt end
end

-- Key took damage at now: every control on it that damage breaks (ns.data.brokenByDamage) and that still runs ends
-- then, as Ended says. A control that lands later keeps its own end.
function Tracker:Wounded(key, now)
    for i = #self.saps, 1, -1 do
        if self.saps[i].id == key then table.remove(self.saps, i) end
    end
    for _, state in pairs(self.states[key] or {}) do
        if data.brokenByDamage[state.spellID] and state.appliedAt <= now and now < state.endsAt then
            state.endsAt = now
        end
    end
end

-- Drops every window closed at now. True while a window is still open.
function Tracker:Expire(now)
    for key, target in pairs(self.states) do
        for category in pairs(target) do open(self, key, category, now) end
    end
    return next(self.states) ~= nil
end
