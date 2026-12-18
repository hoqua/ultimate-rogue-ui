-- What the target's UNIT_COMBAT words say of the player's casts on it. A word that an attack did nothing (MISS, DODGE,
-- PARRY, IMMUNE, EVADE, DEFLECT, RESIST) in a cast's frame or within WINDOW after it says the cast did not land; WOUND
-- says the target took damage. By the docs only amount is secret (UnitDocumentation.lua, UNIT_COMBAT), but the word is
-- not probed in combat yet: a secret word says nothing, and the cast counts as landed, as it did before.
-- The event does not name the attacker, so an auto attack avoided in the window counts against the cast. An ability's
-- word comes in its cast's frame and an auto attack's 0.18 s or more away (ThousandKnives Timer.lua:471-477, measured
-- in game), so the window stays below that.
local _, ns = ...
ns.platform = ns.platform or {}

local Secret, Events = ns.platform.Secret, ns.platform.Events

local Strikes = {}
ns.platform.Strikes = Strikes

local AVOIDED = { MISS = true, DODGE = true, PARRY = true, IMMUNE = true, EVADE = true, DEFLECT = true, RESIST = true }
local WINDOW = 0.15

-- A watch on the target's words for one feature. onWound(), or nil, runs on every plain WOUND on the target. Returns
-- { Cast, Stop }: Cast(undo) says a cast of the player's landed on the target now, and undo() runs if a word says it
-- did not; Stop() ends the watch.
function Strikes.Watch(onWound)
    -- Casts a word may still undo, { at, undo }, and when the last avoid word that undid none came. A new target drops
    -- both: its words tell of another unit.
    local pending, avoidedAt = {}, nil
    local function avoided()
        local now = GetTime()
        local casts = pending
        pending, avoidedAt = {}, now
        for _, cast in ipairs(casts) do
            if now - cast.at <= WINDOW then
                avoidedAt = nil
                cast.undo()
            end
        end
    end
    local events = Events.Listen({
        UNIT_COMBAT = function(_, word)
            if Secret.Is(word) then return end
            if AVOIDED[word] then
                avoided()
            elseif word == "WOUND" and onWound then
                onWound()
            end
        end,
        PLAYER_TARGET_CHANGED = function() pending, avoidedAt = {}, nil end,
    }, "target")
    return {
        Cast = function(undo)
            local now = GetTime()
            -- The word came first, in the cast's own frame.
            if avoidedAt == now then
                avoidedAt = nil
                return undo()
            end
            for i = #pending, 1, -1 do
                if now - pending[i].at > WINDOW then table.remove(pending, i) end
            end
            pending[#pending + 1] = { at = now, undo = undo }
        end,
        Stop = events.Stop,
    }
end
