-- Who the player's spell went to. UNIT_SPELLCAST_SUCCEEDED does not say, and a /cast [@focus] Blind, [@mouseover] Sap
-- or [@arena2] macro sends it past the target. UNIT_SPELLCAST_SENT names the spell's target as the client shows it
-- (UnitDocumentation.lua: target, ConditionalSecret), with the castGUID SUCCEEDED repeats, so the name finds the unit
-- among the target, the focus, the mouseover, the arena enemies and the nameplates.
-- The target goes first: it stays the answer unless its name plainly differs, so a plain /cast keeps working where
-- the client hides names, and of two mobs that share a name the target wins. A name the client keeps secret or
-- leaves empty, or a cast with no SENT heard, also leaves the target, as before. A plain name that no unit in sight
-- carries leaves no unit: the spell counts on nobody rather than on the wrong enemy.
-- SUCCEEDED comes a quarter of a second after the press, and a macro with /targetenemy, pressed again and again, is on
-- another target by then (2026-12-27). So SENT reads who its unit is, and SUCCEEDED looks for that same unit.
local _, ns = ...
ns.platform = ns.platform or {}

local Secret, Events, Diminish = ns.platform.Secret, ns.platform.Events, ns.platform.Diminish

local CastTarget = {}
ns.platform.CastTarget = CastTarget

-- After the target, the tokens a macro can aim at, then every nameplate the client may give.
local OTHERS = { "focus", "mouseover", "arena1", "arena2", "arena3", "arena4", "arena5" }
for i = 1, 40 do OTHERS[#OTHERS + 1] = "nameplate" .. i end
-- How many SENTs of one spell wait for a SUCCEEDED at most: presses the client refuses never get one.
local MAX_SENT = 10

-- Whether unit is called name: its name alone, or with its realm as the client writes a player of another realm.
-- False with no such unit, nil when the client keeps its name secret.
local function called(unit, name)
    local own, realm = UnitName(unit)
    if Secret.Is(own) or Secret.Is(realm) then return nil end
    if type(own) ~= "string" then return false end
    return own == name or (type(realm) == "string" and realm ~= "" and own .. "-" .. realm == name)
end

-- The unit token the spell sent at name went to now, or nil.
local function unitCalled(name)
    if Secret.Is(name) or type(name) ~= "string" or name == "" then return "target" end
    local target = called("target", name)
    if target then return "target" end
    for _, unit in ipairs(OTHERS) do
        if called(unit, name) then return unit end
    end
    -- The target's own name is secret, and nobody else carries this one.
    if target == nil then return "target" end
end

-- The unit token of who, a Diminish.Key, now, or nil.
local function unitOf(who)
    if Diminish.Key("target", true) == who then return "target" end
    for _, unit in ipairs(OTHERS) do
        if Diminish.Key(unit, true) == who then return unit end
    end
end

-- The unit token a SENT went to now, or nil; with no SENT heard, the target.
local function unitOfSent(cast)
    if not cast then return "target" end
    if cast.who then return unitOf(cast.who) end
    return unitCalled(cast.name)
end

-- Watches the player's casts of the plain spell IDs in spells, a set { [spellID] = true }. onCast(spellID, unit) runs
-- on each one that succeeds, unit the token of who it went to now, or nil when no unit in sight is them. Returns
-- { Stop, Pending }: Pending(spellID) is the token of who the spell's last SENT, not yet succeeded, went to, or nil; for
-- a cast the client refused.
function CastTarget.Watch(spells, onCast)
    -- The SENTs of each watched spell with no SUCCEEDED yet, oldest first: { castGUID, name, who }, who the
    -- Diminish.Key of its unit at the SENT, nil when the client hides it.
    local sent = {}
    local function last(spellID)
        local casts = sent[spellID]
        return casts and casts[#casts]
    end
    -- The SENT that castGUID succeeds. A castGUID the client keeps secret cannot be compared: the last SENT stands for it.
    local function sentAs(spellID, castGUID)
        if Secret.Is(castGUID) then return last(spellID) end
        local hidden
        for _, cast in ipairs(sent[spellID] or {}) do
            if Secret.Is(cast.castGUID) then hidden = cast elseif cast.castGUID == castGUID then return cast end
        end
        return hidden
    end
    local events = Events.Listen({
        UNIT_SPELLCAST_SENT = function(_, name, castGUID, spellID)
            if Secret.Is(spellID) or not spells[spellID] then return end
            local unit = unitCalled(name)
            local casts = sent[spellID] or {}
            sent[spellID] = casts
            casts[#casts + 1] = { castGUID = castGUID, name = name, who = unit and Diminish.Key(unit, true) }
            if #casts > MAX_SENT then table.remove(casts, 1) end
        end,
        UNIT_SPELLCAST_SUCCEEDED = function(_, castGUID, spellID)
            if Secret.Is(spellID) or not spells[spellID] then return end
            local cast = sentAs(spellID, castGUID)
            sent[spellID] = nil
            onCast(spellID, unitOfSent(cast))
        end,
    }, "player")
    return {
        Stop = events.Stop,
        Pending = function(spellID)
            local cast = last(spellID)
            return cast and unitOfSent(cast)
        end,
    }
end
