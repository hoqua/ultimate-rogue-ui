-- Who the player's spell went to. UNIT_SPELLCAST_SUCCEEDED does not say, and a /cast [@focus] Blind, [@mouseover] Sap
-- or [@arena2] macro sends it past the target. UNIT_SPELLCAST_SENT names the spell's target as the client shows it
-- (UnitDocumentation.lua: target, ConditionalSecret), with the castGUID SUCCEEDED repeats, so the name finds the unit
-- among the target, the focus, the mouseover, the arena enemies and the nameplates.
-- The target goes first: it stays the answer unless its name plainly differs, so a plain /cast keeps working where
-- the client hides names, and of two mobs that share a name the target wins. A name the client keeps secret or
-- leaves empty, or a cast with no SENT heard, also leaves the target, as before. A plain name that no unit in sight
-- carries leaves no unit: the spell counts on nobody rather than on the wrong enemy.
local _, ns = ...
ns.platform = ns.platform or {}

local Secret, Events = ns.platform.Secret, ns.platform.Events

local CastTarget = {}
ns.platform.CastTarget = CastTarget

-- After the target, the tokens a macro can aim at, then every nameplate the client may give.
local OTHERS = { "focus", "mouseover", "arena1", "arena2", "arena3", "arena4", "arena5" }
for i = 1, 40 do OTHERS[#OTHERS + 1] = "nameplate" .. i end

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
    if Secret.Is(name) or type(name) ~= "string" or name == "" or called("target", name) ~= false then
        return "target"
    end
    for _, unit in ipairs(OTHERS) do
        if called(unit, name) then return unit end
    end
end

-- Watches the player's casts of the plain spell IDs in spells, a set { [spellID] = true }. onCast(spellID, unit) runs
-- on each one that succeeds, unit the token of who it went to now, or nil when no unit in sight is them. Returns
-- { Stop, Pending }: Pending(spellID) is the token of who the spell's last SENT, not yet succeeded, went to, or nil; for
-- a cast the client refused.
function CastTarget.Watch(spells, onCast)
    -- The last SENT of each watched spell, { castGUID, name }: one cast of a spell is in flight at a time, and a SENT
    -- whose cast failed gives way to the next SENT of the spell.
    local sent = {}
    local events = Events.Listen({
        UNIT_SPELLCAST_SENT = function(_, name, castGUID, spellID)
            if Secret.Is(spellID) or not spells[spellID] then return end
            sent[spellID] = { castGUID = castGUID, name = name }
        end,
        UNIT_SPELLCAST_SUCCEEDED = function(_, castGUID, spellID)
            if Secret.Is(spellID) or not spells[spellID] then return end
            local last = sent[spellID]
            sent[spellID] = nil
            -- A castGUID the client keeps secret cannot be compared: the spell's last SENT stands for it.
            if last and not (Secret.Is(castGUID) or Secret.Is(last.castGUID)) and last.castGUID ~= castGUID then
                last = nil
            end
            onCast(spellID, unitCalled(last and last.name))
        end,
    }, "player")
    return {
        Stop = events.Stop,
        Pending = function(spellID)
            local last = sent[spellID]
            return last and unitCalled(last.name)
        end,
    }
end
