-- Startup: on ADDON_LOADED loads RogueUIDB and, on a rogue, enables every feature. On any other class RogueUI starts
-- nothing and stays silent; /rui still opens its settings, which say so.
local ADDON, ns = ...
local platform = ns.platform

local loading
loading = platform.Events.Listen({
    ADDON_LOADED = function(name)
        if name ~= ADDON then return end
        loading.Stop()
        platform.Store.Init()
        local rogue = select(2, UnitClass("player")) == "ROGUE"
        platform.EnableAll(rogue)
        if rogue then print("|cffffd100RogueUI|r loaded: type /rui") end
    end,
})
