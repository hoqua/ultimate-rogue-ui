-- Startup: on ADDON_LOADED loads RogueUIDB and enables every feature.
local ADDON, ns = ...
local platform = ns.platform

local loading
loading = platform.Events.Listen({
    ADDON_LOADED = function(name)
        if name ~= ADDON then return end
        loading.Stop()
        platform.Store.Init()
        platform.EnableAll()
        print("|cffffd100RogueUI|r загружен: набери /rui")
    end,
})
