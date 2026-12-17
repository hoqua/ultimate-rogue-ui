-- The "after combat" queue: changes the client forbids in combat wait here for PLAYER_REGEN_ENABLED.
local _, ns = ...
ns.platform = ns.platform or {}

local Combat = {}
ns.platform.Combat = Combat

local queue = {}

-- A failing change goes to the error handler and does not stop the changes after it.
local function call(fn)
    xpcall(fn, geterrorhandler())
end

ns.platform.Events.Listen({
    PLAYER_REGEN_ENABLED = function()
        local pending = queue
        queue = {}
        for _, fn in ipairs(pending) do call(fn) end
    end,
})

function Combat.Run(fn)
    if InCombatLockdown() then
        queue[#queue + 1] = fn
    else
        call(fn)
    end
end
