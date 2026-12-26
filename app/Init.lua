-- Startup: on ADDON_LOADED loads UltimateRogueUIDB and, on a rogue, enables every feature. On any other class Ultimate Rogue UI starts
-- nothing and stays silent; /uri still opens its settings, which say so.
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
        if rogue then print("|cffffd100Ultimate Rogue UI|r loaded: type /uri") end
    end,
})
