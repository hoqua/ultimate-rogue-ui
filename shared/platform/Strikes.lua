-- What the target's UNIT_COMBAT words say of the player's casts on it. A word that an attack did nothing (MISS, DODGE,
-- PARRY, IMMUNE, EVADE, DEFLECT, RESIST) in a cast's frame or within WINDOW after it says the cast did not land; WOUND
-- says the target took damage. By the docs only amount is secret (UnitDocumentation.lua, UNIT_COMBAT), but the word is
-- not probed in combat yet: a secret word says nothing, and the cast counts as landed, as it did before.
-- The event does not name the attacker, so an auto attack avoided in the window counts against the cast. An ability's
-- word comes in its cast's frame and an auto attack's 0.18 s or more away (ThousandKnives Timer.lua:471-477, measured
-- in game), so the window stays below that.
-- A cast is provisional until its window closes, a miss undoes it or the target changes. A wound in that time waits
-- for the cast to settle: damage breaks a control that landed, and a cast a later miss undoes broke nothing.
local _, ns = ...
ns.platform = ns.platform or {}

local Secret, Events, Diminish = ns.platform.Secret, ns.platform.Events, ns.platform.Diminish

local Strikes = {}
ns.platform.Strikes = Strikes

local AVOIDED = { MISS = true, DODGE = true, PARRY = true, IMMUNE = true, EVADE = true, DEFLECT = true, RESIST = true }
local WINDOW = 0.15
-- GetTime() is a float: a word that comes at the deadline must not miss it by rounding.
local SLACK = 0.001

-- A watch on the target's words for one feature. onWound(id, at), or nil, runs for every plain WOUND on the target
-- once no cast is provisional: id says who took the damage (Diminish.Key, mobs counted), at is when, in GetTime()
-- seconds. A target the client names neither way takes no wound. Returns { Cast, Stop }: Cast(undo) says a cast of
-- the player's landed on the target now, and undo(word) runs if a word says it did not, word the one it said, such as
-- IMMUNE; Stop() ends the watch.
function Strikes.Watch(onWound)
    -- Casts a word may still undo, { deadline, undo }; when the last avoid word that undid none came; wounds that wait for
    -- those casts to settle, { id, at }, and the timer that settles them.
    local pending, avoidedAt, avoidedWord, wounds, timer = {}, nil, nil, {}, nil
    local function live(now)
        for i = #pending, 1, -1 do
            if now > pending[i].deadline + SLACK then table.remove(pending, i) end
        end
    end
    local function settle()
        if timer then timer:Cancel() end
        timer = nil
        local now = GetTime()
        live(now)
        if #pending > 0 then
            -- A miss still counts at the deadline. A zero delay checks again next frame.
            timer = C_Timer.NewTimer(math.max(0, pending[#pending].deadline + SLACK - now), settle)
            return
        end
        local held = wounds
        wounds = {}
        for _, wound in ipairs(held) do onWound(wound.id, wound.at) end
    end
    local function avoided(word)
        local now = GetTime()
        live(now)
        local casts = pending
        pending = {}
        avoidedAt, avoidedWord = #casts == 0 and now or nil, word
        for _, cast in ipairs(casts) do cast.undo(word) end
        settle()
    end
    local function wounded()
        local id = Diminish.Key("target", true)
        if not id then return end
        wounds[#wounds + 1] = { id = id, at = GetTime() }
        settle()
    end
    local events = Events.Listen({
        UNIT_COMBAT = function(_, word)
            if Secret.Is(word) then return end
            if AVOIDED[word] then
                avoided(word)
            elseif word == "WOUND" and onWound then
                wounded()
            end
        end,
        -- A new target's words tell of another unit: the casts on the last one stand.
        PLAYER_TARGET_CHANGED = function()
            pending = {}
            settle()
            avoidedAt = nil
        end,
    }, "target")
    return {
        Cast = function(undo)
            local now = GetTime()
            -- The word came first, in the cast's own frame.
            if avoidedAt == now then
                avoidedAt = nil
                return undo(avoidedWord)
            end
            live(now)
            pending[#pending + 1] = { deadline = now + WINDOW, undo = undo }
        end,
        Stop = function()
            if timer then timer:Cancel() end
            events.Stop()
        end,
    }
end
