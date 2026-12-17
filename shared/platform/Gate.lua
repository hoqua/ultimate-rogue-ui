-- The restriction gate: what the client forbids the addon now, and the work that waits until it allows it again.
-- Work names the need it waits for:
--   protected   out of combat: secure frames, their attributes and layout, AddAuraSound;
--   auraFrames  out of combat, with aura buttons open to the addon: auras not secret, or no login yet, since the
--               client locks a button made before login only at PLAYER_ENTERING_WORLD (Blizzard_AuraContainerUtil.lua:403-419);
--   auraRead    out of combat with auras not secret: Lua may read aura data.
-- The gate keeps no copy of the client's state. It asks the client on every call and looks at the queue again on
-- every event after which a restriction may have ended.
local _, ns = ...
ns.platform = ns.platform or {}

local Gate = {}
ns.platform.Gate = Gate

-- Auras are secret in combat and, out of combat, in encounters, keys, PvP matches and restricted maps.
local NEEDS = {
    protected = function()
        return not InCombatLockdown()
    end,
    auraFrames = function()
        return not InCombatLockdown() and (not IsLoggedIn() or not C_Secrets.ShouldAurasBeSecret())
    end,
    auraRead = function()
        return not InCombatLockdown() and not C_Secrets.ShouldAurasBeSecret()
    end,
}

-- Waiting work in the order it came: { need, fn }.
local queue = {}
-- OnChange subscriptions in the order they came; a stopped one has no fn.
local listeners = {}
local draining, again, looking = false, false, false

local function check(need)
    return assert(NEEDS[need], "unknown gate need " .. tostring(need))
end

-- A failing piece of work goes to the error handler and does not stop the work after it.
local function call(fn)
    xpcall(fn, geterrorhandler())
end

-- Runs, in order, the waiting work whose need is met now. Work that waits on and work queued meanwhile keep their order.
local function drain()
    if draining then
        again = true
        return
    end
    draining = true
    repeat
        again = false
        local pending, kept = queue, {}
        queue = {}
        for _, item in ipairs(pending) do
            if NEEDS[item.need]() then call(item.fn) else kept[#kept + 1] = item end
        end
        for _, item in ipairs(queue) do kept[#kept + 1] = item end
        queue = kept
    until not again
    draining = false
end

-- A restriction may have ended: the waiting work goes first, then every subscriber that was there before it.
local function transition()
    local heard, live = {}, {}
    for _, entry in ipairs(listeners) do
        if entry.fn then
            heard[#heard + 1] = entry
            live[#live + 1] = entry
        end
    end
    listeners = live
    drain()
    for _, entry in ipairs(heard) do
        if entry.fn then call(entry.fn) end
    end
end

ns.platform.Events.Listen({
    PLAYER_REGEN_ENABLED = transition,
    -- Buttons made before login lock now, and a new zone can start or end a restriction.
    PLAYER_ENTERING_WORLD = transition,
    -- The event comes before a restriction starts and after it ends, and the client's answers about restrictions are
    -- not final while it dispatches (RestrictedActionsDocumentation.lua): the gate looks on the next frame.
    ADDON_RESTRICTION_STATE_CHANGED = function()
        if looking then return end
        looking = true
        C_Timer.After(0, function()
            looking = false
            transition()
        end)
    end,
})

-- Whether need is met now.
function Gate.Allows(need)
    return check(need)()
end

-- Runs fn now if need is met, otherwise at the first event after which it is. Errors go to the error handler.
function Gate.When(need, fn)
    if check(need)() then
        call(fn)
    else
        queue[#queue + 1] = { need = need, fn = fn }
    end
end

-- fn() runs after every event after which a restriction may have ended, once the waiting work has run.
-- Subscribed while the gate handles an event, it first hears the next one. Stop ends this subscription only.
function Gate.OnChange(fn)
    local entry = { fn = fn }
    listeners[#listeners + 1] = entry
    return {
        Stop = function() entry.fn = nil end,
    }
end
