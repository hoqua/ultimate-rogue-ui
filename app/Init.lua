-- Startup: on ADDON_LOADED loads RogueUIDB and says the addon is ready.
local ADDON, ns = ...

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    RogueUIDB = RogueUIDB or {}
    print("|cffffd100RogueUI|r загружен: набери /rui")
end)
